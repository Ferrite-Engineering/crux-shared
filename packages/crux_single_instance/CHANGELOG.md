# Changelog

## Unreleased

- `SingleInstance.claim` takes `acceptActivation` (default
  `activateIfRunning`): whether a launch that becomes the running instance
  agrees to activation requests, apart from whether it asks for one itself.
  A launch carrying options asks for nothing but, once running, can still
  come forward for a later bare launch. Additive for callers; omitting it
  behaves as before. A subclass of `SingleInstance` that overrides `claim`
  must add the `bool? acceptActivation` named parameter (and pass it to
  `super.claim`), or it no longer compiles.

## 0.2.0

- **Protocol 2: a second launch hands over files, or brings the running
  instance forward, not only a link.** On Windows and Linux a double-clicked
  document, or a file named on the command line, starts a new process, and a
  launch with nothing to open started a second window. A delivery now has a
  kind:
  - `link`, under `SingleInstanceLinkPolicy` as before;
  - `files`: one to `maxFiles` paths under the new
    `SingleInstanceFilePolicy` (declared extensions, a count bound, a bound
    per path in UTF-8 bytes). Each path is absolute, names an existing
    regular file, and has no control character, line separator or
    bidirectional formatting character. Both sides check; the running
    instance's answer decides;
  - `activate`, with no payload.

  `SingleInstance` takes an optional `filePolicy`; `claim` takes `files` and
  `activateIfRunning` (default false). `SingleInstancePrimary.deliveries`
  carries every delivery as a sealed `SingleInstanceDelivery`
  (`SingleInstanceLink`, `SingleInstanceFiles`, `SingleInstanceActivate`);
  `links` keeps working and carries the links among them. A running instance
  takes files only with a file policy and activation requests only when it
  claimed with `activateIfRunning`, and says so in its advert, so an
  application that adopts this version without using either behaves as
  before.
  - The client proof binds the kind and every item through a length-prefixed
    canonical encoding (`crux-single-instance/2`, `client`, the nonces, the
    kind, the count, each item), so no two deliveries share a proof. The
    running instance checks the proof before it looks at the file system.
  - Older launchers keep working: the advert's `protocol` still names
    `crux-single-instance/1` and the running instance still accepts that
    exchange, so their link arrives. A launch that meets an older running
    instance speaks the first exchange for a link and runs on its own for
    files or an activation request (reason `notAccepted`).
  - New standalone reasons: `filesRejected` (the launch's own file policy
    refused, or there is none), `notAccepted`, and `refused` (the running
    instance proved it holds the token and refused). A refusal from a
    running instance that has proved itself now ends the launch's attempt at
    once instead of retrying until `timeout`; the launch still opens what it
    was given.

## 0.1.0

- **The running instance keeps its lock in an ahead-of-time build that never
  calls `SingleInstancePrimary.close`.** The open file holding the lock was
  read only by `close`, so a compiled application that left the claim to the
  process ending had the field removed as unused; the file became
  unreachable, its finalizer closed it within moments of startup, the lock
  went with it, and every later launch became a second running instance
  instead of handing its link over. The JIT keeps every field, so tests run
  with `dart test` never saw it. The held file is now also kept in the
  package's table of locks held in this process until the lock is released.
  `test/multi_process_test.dart` gains `aot` groups that run a helper built
  with `dart compile exe` which never closes its claim.

- **Initial package: a second launch hands its link to the running
  instance.** On Windows and Linux the operating system opens a URL by
  starting the application with the URL as its argument, so every link
  started another process and another window; macOS delivers the URL to the
  running application instead. `SingleInstance.claim` closes the gap: the
  first launch becomes the running instance and receives later launches'
  links on `SingleInstancePrimary.links`; a later launch that carries a link
  hands it over and is told to exit (`SingleInstanceDelivered`); anything
  else runs on its own, as before (`SingleInstanceStandalone`, with the
  reason).
  - The running instance holds an exclusive lock for its lifetime, so the
    operating system releases it when the process ends however it ends, and
    the next launch replaces the socket and the token a dead instance left.
  - Linux and other POSIX hosts listen on a Unix domain socket in
    `$XDG_RUNTIME_DIR/crux-single-instance`, or a `0700` directory under the
    user's cache when the session has no private runtime directory. Windows
    listens on `127.0.0.1` at an ephemeral port named in the user's
    `%LOCALAPPDATA%`. Never on another interface.
  - Both sides prove they hold a per-launch token read from that directory,
    with HMAC-SHA256 over fresh nonces; the token never crosses the socket,
    and a launch sends its link only after the listener has proved itself.
  - `SingleInstanceLinkPolicy` admits exactly one URL of a declared scheme,
    bounded in UTF-8 bytes, on both sides of the socket. Handshake lines are
    bounded too, connections are capped and time out.
