// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crux_single_instance/src/delivery.dart';
import 'package:crux_single_instance/src/file_mode.dart';
import 'package:crux_single_instance/src/file_policy.dart';
import 'package:crux_single_instance/src/link_policy.dart';
import 'package:crux_single_instance/src/protocol.dart';
import 'package:crux_single_instance/src/rendezvous.dart';

/// The outcome of [SingleInstance.claim].
sealed class SingleInstanceClaim {
  const SingleInstanceClaim();
}

/// This process is the running instance: what later launches hand over
/// arrives on [deliveries], or, for an application that takes only links, on
/// [links]. What this process was itself launched with is not among them; the
/// caller opens that.
final class SingleInstancePrimary extends SingleInstanceClaim {
  SingleInstancePrimary._(this._host);

  final _PrimaryHost _host;

  /// Everything later launches hand over, each delivery accepted by the
  /// policy for its kind: [SingleInstanceLink]s; [SingleInstanceFiles] when
  /// the [SingleInstance] has a `filePolicy`; and [SingleInstanceActivate]
  /// when this process claimed with `acceptActivation` (default
  /// `activateIfRunning`). Single-subscription, and buffered until listened
  /// to, so a delivery that arrives during startup waits rather than being
  /// lost.
  ///
  /// Listen to this or to [links], not both.
  Stream<SingleInstanceDelivery> get deliveries => _host.deliveries.stream;

  /// The links among [deliveries], for an application that takes nothing
  /// else: one that gives no `filePolicy` and does not accept activation
  /// (`acceptActivation`, default `activateIfRunning`) is handed nothing but
  /// links. Single-subscription and buffered, as [deliveries] is.
  ///
  /// Listen to this or to [deliveries], not both.
  Stream<String> get links => deliveries.expand(
    (delivery) => [if (delivery case SingleInstanceLink(:final link)) link],
  );

  /// The address the running instance listens on: a Unix domain socket path
  /// or `127.0.0.1`, never anything wider.
  InternetAddress get address => _host.server.address;

  /// Stops listening, removes the socket and the advert, and releases the
  /// lock, so the next launch becomes the running instance. The process
  /// ending does the same, less tidily; calling this is optional.
  Future<void> close() => _host.close();
}

/// The link, the files or the activation request was handed to the running
/// instance, which took it. The caller exits.
final class SingleInstanceDelivered extends SingleInstanceClaim {
  const SingleInstanceDelivered._();
}

/// Why a launch runs on its own.
enum SingleInstanceStandaloneReason {
  /// Another instance is running and this launch carried no link and no
  /// files and did not ask it to come forward, so there was nothing to hand
  /// over: an ordinary second window.
  anotherInstanceRuns,

  /// This launch's link failed the policy. The caller opens it, so the
  /// application's own parser reports it to the user.
  linkRejected,

  /// This launch's files failed the file policy, or the [SingleInstance] has
  /// no file policy. The caller opens them, so the application reports what
  /// is wrong with them to the user.
  filesRejected,

  /// The running instance does not take this kind of delivery: it is an
  /// older version that takes only links, it has no file policy, or it did
  /// not claim with `acceptActivation` (default `activateIfRunning`). Nothing
  /// was sent. The caller opens what it was launched with, or a second window.
  notAccepted,

  /// The running instance proved it holds the token and then refused the
  /// delivery: its policy, which decides, did not accept it. The caller opens
  /// what it was launched with.
  refused,

  /// Another instance holds the lock but did not take the delivery in time:
  /// it is busy, still starting, or not one this version can talk to.
  timedOut,

  /// No directory private to this user could be found or made, an
  /// application id that cannot name a file was given, or the socket path is
  /// too long for the platform.
  unavailable,

  /// Something failed unexpectedly while claiming.
  failed,
}

/// This launch runs on its own, as it would without this package. If it was
/// launched with a link or files, the caller opens them.
final class SingleInstanceStandalone extends SingleInstanceClaim {
  const SingleInstanceStandalone._(this.reason, [this.detail]);

  /// Why.
  final SingleInstanceStandaloneReason reason;

  /// The error behind [SingleInstanceStandaloneReason.failed], for a log.
  final String? detail;

  @override
  String toString() =>
      'SingleInstanceStandalone(${reason.name}'
      '${detail == null ? '' : ': $detail'})';
}

final RegExp _appIdPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._\-]{0,127}$');

/// Unix domain socket paths are limited to the `sun_path` field: 104 bytes on
/// Darwin and the BSDs, 108 on Linux, each including the terminating NUL.
const int _maxSocketPathBytes = 103;

/// Lock files this process holds, each with the open file that holds its
/// lock (null while the lock is being taken). POSIX record locks do not
/// conflict within one process, and closing any descriptor for a file drops
/// every lock the process holds on it, so a second claim in the same process
/// must be answered from here and must never open the file.
///
/// The open file is kept here, not only on the running instance, so it stays
/// reachable for as long as the lock is held whatever the application does
/// with its claim. An ahead-of-time compiler drops a field nothing reads, and
/// in an application that never calls [SingleInstancePrimary.close] nothing
/// else reads the running instance's file; once unreachable, the file is
/// closed by its finalizer and the lock goes with it.
final Map<String, RandomAccessFile?> _locksHeldHere =
    <String, RandomAccessFile?>{};

/// One instance per desktop session: a launch that carries a link or files
/// hands them to the instance already running and exits, instead of opening a
/// second window, and a launch with nothing to open can ask the running
/// instance to come forward.
///
/// Call [claim] early in startup, before any window is shown:
///
/// ```dart
/// final claim = await SingleInstance(
///   appId: 'com.example.viewer',
///   policy: SingleInstanceLinkPolicy(schemes: const ['example']),
/// ).claim(link: linkFromCommandLine);
/// switch (claim) {
///   case SingleInstanceDelivered():
///     exit(0);
///   case SingleInstancePrimary(:final links):
///     links.listen(openLink);
///   case SingleInstanceStandalone():
///     break;
/// }
/// ```
///
/// The design, and what it trusts, is in this package's README.
class SingleInstance {
  /// Coordinates the instances of [appId], accepting links under [policy]
  /// and, when [filePolicy] is given, files under it.
  ///
  /// [timeout] bounds how long a launch waits for a running instance to take
  /// its delivery. [directory], [transport] and [environment] replace what is
  /// otherwise read from the platform; they exist for tests.
  SingleInstance({
    required this.appId,
    required this.policy,
    this.filePolicy,
    this.timeout = const Duration(seconds: 3),
    this.directory,
    this.transport,
    this.environment,
  });

  /// The application id the rendezvous files are named for: letters, digits,
  /// `.`, `_` and `-`, as a reverse-DNS id is.
  final String appId;

  /// What a running instance accepts as a link.
  final SingleInstanceLinkPolicy policy;

  /// What a running instance accepts as files, or null when it takes none:
  /// a launch with files then runs on its own and opens them itself.
  final SingleInstanceFilePolicy? filePolicy;

  /// How long a launch waits for a running instance to take its delivery.
  final Duration timeout;

  /// The rendezvous directory, in place of the platform's. Still made and
  /// checked private.
  final String? directory;

  /// The transport, in place of the platform's.
  final SingleInstanceTransport? transport;

  /// The environment the directory is resolved from, in place of the
  /// process's.
  final Map<String, String>? environment;

  /// The overhead a link line carries beyond the link: a proof and a space.
  static const int _linkLineOverhead = 65;

  /// Becomes the running instance, hands [link], [files] or an activation
  /// request to the one already running, or says why this launch runs on its
  /// own. Never throws.
  ///
  /// A launch carries a [link] or [files], not both; an empty [files] is
  /// none. With [activateIfRunning], a launch with neither asks the running
  /// instance to come forward and exits once it has agreed; and a launch that
  /// becomes the running instance agrees to such requests from later
  /// launches, which arrive on [SingleInstancePrimary.deliveries] as
  /// [SingleInstanceActivate]. Pass it only from an application that brings
  /// its window forward when asked.
  ///
  /// [acceptActivation] decides on its own whether a launch that becomes the
  /// running instance agrees to such requests; it defaults to
  /// [activateIfRunning]. Pass `true` with `activateIfRunning: false` from a
  /// launch that must not ask (it carries options the running instance would
  /// not honour) but, once it is the running instance, should still come
  /// forward for a later bare launch.
  ///
  /// A launch with nothing to hand over never waits: it becomes the running
  /// instance when there is none, and runs on its own when there is.
  Future<SingleInstanceClaim> claim({
    String? link,
    List<String>? files,
    bool activateIfRunning = false,
    bool? acceptActivation,
  }) async {
    try {
      final paths = files == null || files.isEmpty
          ? null
          : List<String>.unmodifiable(files);
      if (link != null && paths != null) {
        return const SingleInstanceStandalone._(
          SingleInstanceStandaloneReason.failed,
          'a launch hands over a link or files, not both',
        );
      }
      final SingleInstanceDelivery? delivery;
      if (link != null) {
        if (!policy.accepts(link)) {
          return const SingleInstanceStandalone._(
            SingleInstanceStandaloneReason.linkRejected,
          );
        }
        delivery = SingleInstanceLink(link);
      } else if (paths != null) {
        final allowed = filePolicy;
        if (allowed == null || !allowed.accepts(paths)) {
          return const SingleInstanceStandalone._(
            SingleInstanceStandaloneReason.filesRejected,
          );
        }
        delivery = SingleInstanceFiles(paths);
      } else if (activateIfRunning) {
        delivery = const SingleInstanceActivate();
      } else {
        delivery = null;
      }
      final rendezvous = _resolve();
      if (rendezvous == null) {
        return const SingleInstanceStandalone._(
          SingleInstanceStandaloneReason.unavailable,
        );
      }
      final deadline = DateTime.now().add(timeout);
      var pause = const Duration(milliseconds: 10);
      while (true) {
        final lock = await _tryLock(rendezvous.lockPath);
        if (lock != null) {
          return await _becomePrimary(
            rendezvous,
            lock,
            acceptsActivation: acceptActivation ?? activateIfRunning,
          );
        }
        if (delivery == null) {
          return const SingleInstanceStandalone._(
            SingleInstanceStandaloneReason.anotherInstanceRuns,
          );
        }
        final remaining = deadline.difference(DateTime.now());
        if (remaining <= Duration.zero) break;
        switch (await _deliver(rendezvous, delivery, remaining)) {
          case _Outcome.delivered:
            return const SingleInstanceDelivered._();
          case _Outcome.refused:
            return const SingleInstanceStandalone._(
              SingleInstanceStandaloneReason.refused,
            );
          case _Outcome.notAccepted:
            return const SingleInstanceStandalone._(
              SingleInstanceStandaloneReason.notAccepted,
            );
          case _Outcome.unreached:
            break;
        }
        if (!DateTime.now().isBefore(deadline)) break;
        await Future<void>.delayed(pause);
        if (pause < const Duration(milliseconds: 100)) pause *= 2;
      }
      return const SingleInstanceStandalone._(
        SingleInstanceStandaloneReason.timedOut,
      );
    } on Object catch (e) {
      return SingleInstanceStandalone._(
        SingleInstanceStandaloneReason.failed,
        '$e',
      );
    }
  }

  SingleInstanceRendezvous? _resolve() {
    if (!_appIdPattern.hasMatch(appId)) return null;
    final isWindows = Platform.isWindows;
    final chosen =
        transport ??
        (isWindows
            ? SingleInstanceTransport.loopbackTcp
            : SingleInstanceTransport.unixSocket);
    if (chosen == SingleInstanceTransport.unixSocket && isWindows) {
      return null;
    }
    final resolved = resolveSingleInstanceDirectory(
      environment: environment ?? Platform.environment,
      isWindows: isWindows,
      override: directory,
    );
    if (resolved == null) return null;
    final rendezvous = SingleInstanceRendezvous(
      directory: resolved,
      appId: appId,
      transport: chosen,
    );
    if (chosen == SingleInstanceTransport.unixSocket &&
        utf8.encode(rendezvous.socketPath).length > _maxSocketPathBytes) {
      return null;
    }
    return rendezvous;
  }

  Future<RandomAccessFile?> _tryLock(String path) async {
    // Claimed before the first await, so two claims in one process cannot
    // both reach the file: the second would be granted the same lock.
    if (_locksHeldHere.containsKey(path)) return null;
    _locksHeldHere[path] = null;
    RandomAccessFile? file;
    try {
      file = await File(path).open(mode: FileMode.append);
      // Exclusive and non-blocking: a lock another process holds throws.
      await file.lock();
    } on Object {
      await file?.close();
      _locksHeldHere.remove(path);
      return null;
    }
    setPosixFileMode(path, 0x180); // 0o600
    return _locksHeldHere[path] = file;
  }

  Future<SingleInstanceClaim> _becomePrimary(
    SingleInstanceRendezvous rendezvous,
    RandomAccessFile lock, {
    required bool acceptsActivation,
  }) async {
    ServerSocket? server;
    try {
      // The lock was free, so whatever socket and advert are here belong to
      // an instance that has ended. Remove them before anything can read them.
      _deleteQuietly(rendezvous.advertPath);
      final InternetAddress address;
      if (rendezvous.transport == SingleInstanceTransport.unixSocket) {
        _deleteQuietly(rendezvous.socketPath);
        address = InternetAddress(
          rendezvous.socketPath,
          type: InternetAddressType.unix,
        );
      } else {
        address = InternetAddress.loopbackIPv4;
      }
      server = await ServerSocket.bind(address, 0);
      if (rendezvous.transport == SingleInstanceTransport.unixSocket) {
        setPosixFileMode(rendezvous.socketPath, 0x180); // 0o600
      }
      final token = generateSingleInstanceSecret();
      final host = _PrimaryHost(
        rendezvous: rendezvous,
        lock: lock,
        server: server,
        token: token,
        policy: policy,
        filePolicy: filePolicy,
        acceptsActivation: acceptsActivation,
      );
      SingleInstanceAdvert(
        token: token,
        port: rendezvous.transport == SingleInstanceTransport.loopbackTcp
            ? server.port
            : null,
        accepts: host.acceptedKinds,
      ).write(rendezvous.advertPath);
      host.start();
      return SingleInstancePrimary._(host);
    } on Object catch (e) {
      await server?.close();
      await _releaseLock(rendezvous.lockPath, lock);
      return SingleInstanceStandalone._(
        SingleInstanceStandaloneReason.failed,
        '$e',
      );
    }
  }

  /// Hands [delivery] to the running instance.
  ///
  /// The advert says which exchange to speak: the second version when the
  /// running instance lists it and takes this kind; the first version for a
  /// link when it lists only that; otherwise nothing is sent and the answer
  /// is [_Outcome.notAccepted]. [_Outcome.delivered] and [_Outcome.refused]
  /// are the running instance's answer, and count only after it has proved it
  /// holds the token; anything else, including a listener that cannot prove
  /// that, is [_Outcome.unreached], and the delivery is not sent to it.
  Future<_Outcome> _deliver(
    SingleInstanceRendezvous rendezvous,
    SingleInstanceDelivery delivery,
    Duration remaining,
  ) async {
    final advert = SingleInstanceAdvert.read(rendezvous.advertPath);
    if (advert == null) return _Outcome.unreached;
    final kinds = advert.accepts;
    final bool second;
    if (kinds != null) {
      if (!kinds.contains(singleInstanceKindName(delivery))) {
        return _Outcome.notAccepted;
      }
      second = true;
    } else if (delivery is SingleInstanceLink) {
      second = false;
    } else {
      return _Outcome.notAccepted;
    }
    final InternetAddress address;
    final int port;
    if (rendezvous.transport == SingleInstanceTransport.unixSocket) {
      address = InternetAddress(
        rendezvous.socketPath,
        type: InternetAddressType.unix,
      );
      port = 0;
    } else {
      final advertised = advert.port;
      if (advertised == null) return _Outcome.unreached;
      address = InternetAddress.loopbackIPv4;
      port = advertised;
    }
    Socket? socket;
    BoundedLineReader? reader;
    try {
      socket = await Socket.connect(address, port, timeout: remaining);
      reader = BoundedLineReader(
        socket,
        maxBuffered: kSingleInstanceMaxHandshakeLine,
      );
      final clientNonce = generateSingleInstanceSecret();
      final greeting = second
          ? kSingleInstanceProtocolV2
          : kSingleInstanceProtocolV1;
      socket.write('$greeting $clientNonce\n');
      final challenge = await reader
          .next(kSingleInstanceMaxHandshakeLine)
          .timeout(remaining);
      final parts = challenge.split(' ');
      if (parts.length != 2) return _Outcome.unreached;
      final [serverNonce, serverProof] = parts;
      if (!isSingleInstanceSecret(serverNonce)) return _Outcome.unreached;
      final expected = singleInstanceServerProof(
        token: advert.token,
        clientNonce: clientNonce,
        serverNonce: serverNonce,
      );
      if (!singleInstanceConstantTimeEquals(serverProof, expected)) {
        // Whatever answered does not hold the token: not ours, so nothing
        // is sent to it.
        return _Outcome.unreached;
      }
      if (second) {
        final items = singleInstanceDeliveryItems(delivery);
        final proof = singleInstanceClientProof(
          token: advert.token,
          clientNonce: clientNonce,
          serverNonce: serverNonce,
          delivery: delivery,
        );
        final out = StringBuffer(
          '$proof ${singleInstanceKindName(delivery)} ${items.length}\n',
        );
        for (final item in items) {
          out.write('$item\n');
        }
        socket.write(out);
      } else {
        final link = (delivery as SingleInstanceLink).link;
        final proof = singleInstanceClientProofV1(
          token: advert.token,
          clientNonce: clientNonce,
          serverNonce: serverNonce,
          link: link,
        );
        socket.write('$proof $link\n');
      }
      final answer = await reader
          .next(kSingleInstanceMaxHandshakeLine)
          .timeout(remaining);
      return switch (answer) {
        kSingleInstanceAccepted => _Outcome.delivered,
        kSingleInstanceRefused => _Outcome.refused,
        _ => _Outcome.unreached,
      };
    } on Object {
      return _Outcome.unreached;
    } finally {
      await reader?.cancel();
      socket?.destroy();
    }
  }

  static int _maxLinkLine(SingleInstanceLinkPolicy policy) =>
      policy.maxLinkBytes + _linkLineOverhead;
}

Future<void> _releaseLock(String path, RandomAccessFile lock) async {
  try {
    await lock.unlock();
  } on Object {
    // Closing releases it as well.
  }
  try {
    await lock.close();
  } on Object {
    // Nothing more to release.
  }
  _locksHeldHere.remove(path);
}

void _deleteQuietly(String path) {
  try {
    final file = File(path);
    if (file.existsSync() ||
        FileSystemEntity.typeSync(path, followLinks: false) !=
            FileSystemEntityType.notFound) {
      file.deleteSync();
    }
  } on FileSystemException {
    // Absent already, or not ours to remove; binding reports the latter.
  }
}

/// What one attempt to hand over a delivery came to.
enum _Outcome {
  /// The running instance took it.
  delivered,

  /// The running instance, having proved it holds the token, refused it.
  refused,

  /// The advert shows the running instance does not take this kind; nothing
  /// was sent.
  notAccepted,

  /// No answer from a listener that proved it holds the token: try again
  /// until the deadline.
  unreached,
}

final RegExp _countPattern = RegExp(r'^(0|[1-9][0-9]{0,5})$');

/// The running instance's listener.
class _PrimaryHost {
  _PrimaryHost({
    required this.rendezvous,
    required this.lock,
    required this.server,
    required this.token,
    required this.policy,
    required this.filePolicy,
    required this.acceptsActivation,
  });

  /// Connections served at once; more are closed on arrival.
  static const int maxConnections = 8;

  /// How long one connection may take from accept to answer.
  static const Duration connectionTimeout = Duration(seconds: 5);

  final SingleInstanceRendezvous rendezvous;
  final RandomAccessFile lock;
  final ServerSocket server;
  final String token;
  final SingleInstanceLinkPolicy policy;
  final SingleInstanceFilePolicy? filePolicy;
  final bool acceptsActivation;
  final StreamController<SingleInstanceDelivery> deliveries =
      StreamController<SingleInstanceDelivery>();
  final Set<Socket> _open = <Socket>{};

  /// The kinds the second exchange may carry here, as the advert lists them.
  Set<String> get acceptedKinds => {
    'link',
    if (filePolicy != null) 'files',
    if (acceptsActivation) 'activate',
  };

  /// The most a peer may have sent that has not been read yet: every line a
  /// legitimate launch sends after the server's challenge, at their bounds.
  int get _maxBuffered {
    final files = filePolicy;
    final itemLines = max(
      policy.maxLinkBytes + 1,
      files == null ? 0 : files.maxFiles * (files.maxPathBytes + 1),
    );
    return max(
      SingleInstance._maxLinkLine(policy) + 1,
      kSingleInstanceMaxHandshakeLine + 1 + itemLines,
    );
  }

  StreamSubscription<Socket>? _accepting;
  bool _closed = false;

  void start() {
    _accepting = server.listen(
      (socket) {
        if (_closed || _open.length >= maxConnections) {
          socket.destroy();
          return;
        }
        _open.add(socket);
        unawaited(_serve(socket));
      },
      onError: (Object _) {
        // An accept that failed delivers nothing; keep listening.
      },
    );
  }

  Future<void> _serve(Socket socket) async {
    final reader = BoundedLineReader(socket, maxBuffered: _maxBuffered);
    var accepted = false;
    try {
      await () async {
        final hello = await reader.next(kSingleInstanceMaxHandshakeLine);
        final greeting = hello.split(' ');
        if (greeting.length != 2 || !isSingleInstanceSecret(greeting[1])) {
          return;
        }
        final second = switch (greeting[0]) {
          kSingleInstanceProtocolV1 => false,
          kSingleInstanceProtocolV2 => true,
          _ => null,
        };
        if (second == null) return;
        final clientNonce = greeting[1];
        final serverNonce = generateSingleInstanceSecret();
        final reply = reader.next(
          second
              ? kSingleInstanceMaxHandshakeLine
              : SingleInstance._maxLinkLine(policy),
        );
        socket.write(
          '$serverNonce ${singleInstanceServerProof(
            token: token,
            clientNonce: clientNonce,
            serverNonce: serverNonce,
          )}\n',
        );
        final line = await reply;
        final delivery = second
            ? await _readSecond(reader, line, clientNonce, serverNonce)
            : _readFirst(line, clientNonce, serverNonce);
        if (delivery == null) return;
        accepted = true;
        if (!_closed) deliveries.add(delivery);
      }().timeout(connectionTimeout);
    } on Object {
      // A malformed, oversized, slow or unauthenticated peer is refused.
    }
    try {
      socket.write(
        '${accepted ? kSingleInstanceAccepted : kSingleInstanceRefused}\n',
      );
      await socket.flush().timeout(const Duration(seconds: 1));
    } on Object {
      // The peer may already be gone.
    }
    await reader.cancel();
    socket.destroy();
    _open.remove(socket);
  }

  /// The first exchange's third line, `<proof> <link>`: the link, when the
  /// proof binds it and the link policy accepts it; otherwise null.
  SingleInstanceLink? _readFirst(
    String line,
    String clientNonce,
    String serverNonce,
  ) {
    final space = line.indexOf(' ');
    if (space < 0) return null;
    final proof = line.substring(0, space);
    final link = line.substring(space + 1);
    if (!isSingleInstanceProof(proof)) return null;
    final expected = singleInstanceClientProofV1(
      token: token,
      clientNonce: clientNonce,
      serverNonce: serverNonce,
      link: link,
    );
    if (!singleInstanceConstantTimeEquals(proof, expected)) return null;
    if (!policy.accepts(link)) return null;
    return SingleInstanceLink(link);
  }

  /// The second exchange from its third line, `<proof> <kind> <count>`, and
  /// the count lines after it: the delivery, when this instance takes the
  /// kind, the count fits it, the proof binds the kind and every item, and
  /// the kind's policy accepts the items; otherwise null.
  ///
  /// The proof is checked before the policy, so nothing about the file system
  /// is looked at for a peer that cannot prove it holds the token.
  Future<SingleInstanceDelivery?> _readSecond(
    BoundedLineReader reader,
    String header,
    String clientNonce,
    String serverNonce,
  ) async {
    final parts = header.split(' ');
    if (parts.length != 3) return null;
    final [proof, kind, countText] = parts;
    if (!isSingleInstanceProof(proof)) return null;
    if (!acceptedKinds.contains(kind)) return null;
    if (!_countPattern.hasMatch(countText)) return null;
    final count = int.parse(countText);
    final files = filePolicy;
    final int itemBound;
    switch (kind) {
      case 'link' when count == 1:
        itemBound = policy.maxLinkBytes;
      case 'files' when files != null && count >= 1 && count <= files.maxFiles:
        itemBound = files.maxPathBytes;
      case 'activate' when count == 0:
        itemBound = 0;
      default:
        return null;
    }
    final items = <String>[
      for (var i = 0; i < count; i++) await reader.next(itemBound),
    ];
    final delivery = switch (kind) {
      'link' => SingleInstanceLink(items.single),
      'files' => SingleInstanceFiles(items),
      _ => const SingleInstanceActivate(),
    };
    final expected = singleInstanceClientProof(
      token: token,
      clientNonce: clientNonce,
      serverNonce: serverNonce,
      delivery: delivery,
    );
    if (!singleInstanceConstantTimeEquals(proof, expected)) return null;
    final allowed = switch (delivery) {
      SingleInstanceLink(:final link) => policy.accepts(link),
      SingleInstanceFiles(:final paths) => files?.accepts(paths) ?? false,
      SingleInstanceActivate() => acceptsActivation,
    };
    return allowed ? delivery : null;
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _accepting?.cancel();
    await server.close();
    for (final socket in _open.toList()) {
      socket.destroy();
    }
    _open.clear();
    if (rendezvous.transport == SingleInstanceTransport.unixSocket) {
      _deleteQuietly(rendezvous.socketPath);
    }
    _deleteQuietly(rendezvous.advertPath);
    await _releaseLock(rendezvous.lockPath, lock);
    // Not awaited: the returned future completes only once a listener has
    // seen the stream end, and nobody may be listening.
    unawaited(deliveries.close());
  }
}
