# crux_single_instance

Single-instance delivery for the EDACrux desktop apps on Windows and Linux.
Pure Dart (`dart:io`, plus `chmod` through `dart:ffi`), no Flutter.

macOS delivers a URL or a document to the running application. Windows and
Linux start a new process with it as an argument, so every link and every
double-clicked file opened another window. With this package the new process
hands its link or files to the one already running, or asks it to come
forward, and exits.

```dart
import 'package:crux_single_instance/crux_single_instance.dart';

// Early in startup, before a window is shown; Windows and Linux only.
final claim = await SingleInstance(
  appId: 'com.example.viewer',
  policy: SingleInstanceLinkPolicy(schemes: const ['viewer']),
).claim(link: linkFromCommandLine); // null for an ordinary launch

switch (claim) {
  case SingleInstanceDelivered():
    exit(0); // the running instance has it
  case SingleInstancePrimary(:final links):
    links.listen(openLink); // later launches' links
    if (linkFromCommandLine != null) openLink(linkFromCommandLine);
  case SingleInstanceStandalone():
    // Run as before, opening this launch's own link if it has one.
    if (linkFromCommandLine != null) openLink(linkFromCommandLine);
}
```

An application that also opens files, and comes forward when launched again
with nothing to open:

```dart
final claim = await SingleInstance(
  appId: 'com.example.viewer',
  policy: SingleInstanceLinkPolicy(schemes: const ['viewer']),
  filePolicy: SingleInstanceFilePolicy(extensions: const ['txt', 'log']),
).claim(link: link, files: paths, activateIfRunning: true);

switch (claim) {
  case SingleInstanceDelivered():
    exit(0);
  case SingleInstancePrimary(:final deliveries):
    deliveries.listen((delivery) => switch (delivery) {
      SingleInstanceLink(:final link) => openLink(link),
      SingleInstanceFiles(:final paths) => openFiles(paths),
      SingleInstanceActivate() => bringWindowForward(),
    });
    // ...then open this launch's own link or files, if any.
  case SingleInstanceStandalone():
    // Run as before, opening this launch's own link or files, if any.
}
```

`claim` never throws. A launch with nothing to hand over never waits: it
becomes the running instance when there is none and opens an ordinary second
window when there is. With `activateIfRunning` it asks the running instance
to come forward instead, and a launch that becomes the running instance with
it agrees to such requests; pass it only from an application that brings its
window forward when asked. `acceptActivation` (default `activateIfRunning`)
sets the agreeing half on its own: a launch that carries options passes
`activateIfRunning: false, acceptActivation: true`, so it asks for nothing but,
once it is the running instance, still comes forward for a later bare launch.

## Design

**Rendezvous directory.** Everything happens in one directory only this user
can enter:

| Host | Directory | Listener |
|---|---|---|
| Linux, other POSIX | `$XDG_RUNTIME_DIR/crux-single-instance`, else `${XDG_CACHE_HOME:-~/.cache}/crux-single-instance` | Unix domain socket `<appId>.sock` |
| Windows | `%LOCALAPPDATA%\crux-single-instance` | TCP on `127.0.0.1`, ephemeral port |

On POSIX the directory is set to `0700` and checked afterwards; a runtime
directory with any group or other bit is passed over, and a directory that
still has one after `chmod` is refused (`SingleInstanceStandalone`,
`unavailable`). On Windows the user's profile grants access to the user,
`SYSTEM` and administrators only, and the directory inherits that. `dart:io`
has no Unix domain sockets on Windows, which is why it listens on loopback
there.

**Election.** The running instance holds an exclusive lock on `<appId>.lock`
for its lifetime. A launch that gets the lock is the running instance; one
that does not knows another is running. The operating system releases the
lock when a process ends, however it ends, so **stale-socket recovery** is
mechanical: the lock was free, so the socket and advert in the directory
belong to a dead instance, and the new one deletes them before it binds.
Two launches at once cannot both win, which is what makes **concurrent
launches** safe: one is elected and the others deliver to it, retrying until
it is listening or `timeout` (three seconds by default) runs out.

**Advert.** `<appId>.json` (mode `0600` on POSIX) carries the protocol name, a
fresh 128-bit token, and on Windows the port. Its `protocol` is always
`crux-single-instance/1`, which every running instance accepts, so a launcher
that knows only the first version still reads it. A running instance that
also speaks the second version adds `protocols` (both names) and `accepts`,
the kinds it takes: always `link`, `files` when it has a file policy,
`activate` when it claimed with `acceptActivation` (default
`activateIfRunning`). It is written beside its
final name and renamed over it, so a reader sees a whole file or none.

**Deliveries.** One connection carries one delivery, of one kind:

| Kind | Payload | Checked by | Running instance takes it when |
|---|---|---|---|
| `link` | one URL | `SingleInstanceLinkPolicy` | always |
| `files` | 1 to `maxFiles` absolute paths | `SingleInstanceFilePolicy` | it has a `filePolicy` |
| `activate` | none | nothing more | it claimed with `acceptActivation` |

The launch reads the advert first. When the running instance lists the second
version and the kind, it speaks the second exchange; when it lists only the
first version, a link goes over the first exchange and files or an activation
request are not sent (`SingleInstanceStandalone`, `notAccepted`), so the
launch opens them, or a second window, itself.

**First exchange** (`crux-single-instance/1`, a link only), four
newline-terminated lines:

1. launch → `crux-single-instance/1 <client nonce>`
2. running → `<server nonce> HMAC(token, "server:" + cn + ":" + sn)`
3. launch → `HMAC(token, "client:" + cn + ":" + sn + ":" + link) <link>`
4. running → `ok` or `refused`

**Second exchange** (`crux-single-instance/2`), the same opening, then the
delivery:

1. launch → `crux-single-instance/2 <client nonce>`
2. running → `<server nonce> HMAC(token, "server:" + cn + ":" + sn)`
3. launch → `<client proof> <kind> <count>`
4. launch → each of the `count` items on its own line (one for `link`, one or
   more for `files`, none for `activate`)
5. running → `ok` or `refused`

The client proof is `HMAC-SHA256(token, m)`, where `m` is the fields
`crux-single-instance/2`, `client`, cn, sn, the kind, the count in decimal,
and each item, every field written as its UTF-8 length in four bytes, most
significant first, then its bytes. Each field carries its length, so no two
deliveries (a path with a space and two paths, a link and one file, files
and an activation request) encode alike, and none shares a proof. Neither
policy admits a newline, so an item is always one line.

The token never crosses the socket. The launch checks line 2 before it sends
anything, so a process that took a dead instance's port, and does not hold the
token, never sees a link or a path; the running instance checks the client
proof, before it looks at the file system, so a process that cannot read the
directory cannot deliver one. Nonces keep either proof from being replayed,
and the delivery is bound into the client proof. A `refused` from a running
instance that has proved itself ends the launch's attempt
(`SingleInstanceStandalone`, `refused`); anything else is retried until
`timeout`.

**What is accepted.** `SingleInstanceLinkPolicy` runs on both sides: exactly
one URL of a declared scheme, no white space or control characters, at most
`maxLinkBytes` (8192 by default) in UTF-8. `SingleInstanceFilePolicy` runs on
both sides too: one to `maxFiles` (64 by default) paths, each at most
`maxPathBytes` (4096 by default) in UTF-8, with no control character, line or
paragraph separator, or bidirectional formatting character, absolute (on
Windows a drive path or a UNC path, never `\dir`, `C:dir` or the `\\.\`
device namespace), named with a declared extension, and naming an existing
regular file (links are followed; a directory, socket, pipe or device is
refused). A launch whose link or files fail runs on its own without
connecting, so the application reports them to the user. The running
instance checks again, because what arrives on a socket is never trusted, and
its answer decides: a file that went away, or an extension it does not
declare, comes back `refused` and the launch opens it itself. The running
instance refuses anything else, as it does a greeting it does not recognise, a
kind it does not take, a count outside the kind's bounds, a line over its
bound, a peer that takes more than five seconds, and a ninth simultaneous
connection. Passing a policy says nothing about what the link asks for or
what the files hold; the application still parses them strictly.

**Trust boundary.** The same as the user's shell: any process running as this
user can read the directory and deliver a link or files, exactly as it could
start the application with them. No other account can, and nothing listens
beyond the local machine.

**Limits.** A running instance whose main isolate is blocked answers late; a
launch that times out runs on its own and opens its link or files itself, so
nothing is lost, only opened in a second window. The same holds on Windows when
another local account fills the eight connection slots on the loopback port:
it can make a link open in a second window, never read or inject one. A Unix socket path must fit the
platform's `sun_path` (about 100 bytes); one that does not makes the launch
run on its own. macOS needs none of this, since the system delivers URLs to
the running application.

## Testing

`directory`, `transport` and `environment` are injectable, so every path runs
in one test process on any host (both transports on POSIX, so the loopback
path Windows uses runs on Linux too). `test/delivery_test.dart` also plays a
first-version running instance, written from this README, to show a newer
launch falls back. The
multi-process tests compile `test/support/instance_main.dart` and run it as
real processes, because a lock held by another process, and the operating
system releasing it when that process is killed, cannot be shown inside one.
