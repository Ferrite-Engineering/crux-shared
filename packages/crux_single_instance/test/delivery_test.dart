// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// The second exchange: files, activation, and a link, end to end, plus the
// two directions of version skew. Both transports run on every POSIX host,
// so the loopback path Windows uses is exercised on Linux CI too.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crux_single_instance/crux_single_instance.dart';
import 'package:crux_single_instance/src/protocol.dart';
import 'package:crux_single_instance/src/rendezvous.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _appId = 'com.example.viewer';

void main() {
  final transports = [
    if (!Platform.isWindows) SingleInstanceTransport.unixSocket,
    SingleInstanceTransport.loopbackTcp,
  ];

  for (final transport in transports) {
    group(transport.name, () {
      late Directory tmp;
      late String dir;
      late String files;
      final opened = <SingleInstancePrimary>[];
      final fakes = <_FirstVersionServer>[];

      setUp(() {
        // Short: a Unix socket path has to fit in about a hundred bytes.
        tmp = Directory.systemTemp.createTempSync('csd');
        dir = p.join(tmp.path, 'r');
        files = p.join(tmp.resolveSymbolicLinksSync(), 'f');
        Directory(files).createSync();
        for (final name in ['a.vcd', 'b.vcd', 'c.fst', 'd.txt', 'e.vcd']) {
          File(p.join(files, name)).writeAsStringSync('x');
        }
        Directory(p.join(files, 'dir.vcd')).createSync();
      });

      tearDown(() async {
        for (final fake in fakes) {
          await fake.close();
        }
        fakes.clear();
        for (final primary in opened) {
          await primary.close();
        }
        opened.clear();
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });

      String file(String name) => p.join(files, name);

      SingleInstance instance({
        bool withFiles = true,
        List<String> extensions = const ['vcd'],
        Duration timeout = const Duration(seconds: 3),
      }) => SingleInstance(
        appId: _appId,
        policy: SingleInstanceLinkPolicy(schemes: const ['viewer']),
        filePolicy: withFiles
            ? SingleInstanceFilePolicy(
                extensions: extensions,
                maxFiles: 3,
                maxPathBytes: 200,
              )
            : null,
        directory: dir,
        transport: transport,
        timeout: timeout,
      );

      SingleInstanceRendezvous rendezvous() => SingleInstanceRendezvous(
        directory: dir,
        appId: _appId,
        transport: transport,
      );

      Future<SingleInstancePrimary> primary({
        bool activation = false,
        bool withFiles = true,
        List<String> extensions = const ['vcd'],
      }) async {
        final claim = await instance(
          withFiles: withFiles,
          extensions: extensions,
        ).claim(activateIfRunning: activation);
        expect(claim, isA<SingleInstancePrimary>());
        final primary = claim as SingleInstancePrimary;
        opened.add(primary);
        return primary;
      }

      Matcher standalone(SingleInstanceStandaloneReason reason) =>
          isA<SingleInstanceStandalone>().having(
            (s) => s.reason,
            'reason',
            reason,
          );

      group('round trip', () {
        test('files are delivered in order', () async {
          final running = await primary();
          final received = running.deliveries.first;

          final second = await instance().claim(
            files: [file('b.vcd'), file('a.vcd')],
          );

          expect(second, isA<SingleInstanceDelivered>());
          expect(
            await received,
            SingleInstanceFiles([file('b.vcd'), file('a.vcd')]),
          );
        });

        test('a launch with nothing to open brings the instance '
            'forward', () async {
          final running = await primary(activation: true);
          final received = running.deliveries.first;

          final second = await instance().claim(activateIfRunning: true);

          expect(second, isA<SingleInstanceDelivered>());
          expect(await received, const SingleInstanceActivate());
        });

        test('acceptActivation agrees to a request the claim did not make '
            'itself', () async {
          final claim = await instance().claim(acceptActivation: true);
          expect(claim, isA<SingleInstancePrimary>());
          final running = claim as SingleInstancePrimary;
          opened.add(running);
          final received = running.deliveries.first;
          final advert =
              jsonDecode(File(rendezvous().advertPath).readAsStringSync())
                  as Map<String, Object?>;
          expect(advert['accepts'], contains('activate'));

          final second = await instance().claim(activateIfRunning: true);

          expect(second, isA<SingleInstanceDelivered>());
          expect(await received, const SingleInstanceActivate());
        });

        test('acceptActivation: false refuses although the claim asks '
            'to activate', () async {
          final claim = await instance().claim(
            activateIfRunning: true,
            acceptActivation: false,
          );
          opened.add(claim as SingleInstancePrimary);
          final advert =
              jsonDecode(File(rendezvous().advertPath).readAsStringSync())
                  as Map<String, Object?>;
          expect(advert['accepts'], isNot(contains('activate')));

          final second = await instance().claim(activateIfRunning: true);

          expect(
            second,
            standalone(SingleInstanceStandaloneReason.notAccepted),
          );
        });

        test('a link travels on the second exchange', () async {
          final running = await primary();
          final received = running.deliveries.first;
          final advert =
              jsonDecode(File(rendezvous().advertPath).readAsStringSync())
                  as Map<String, Object?>;
          expect(advert['protocol'], kSingleInstanceProtocolV1);
          expect(advert['protocols'], contains(kSingleInstanceProtocolV2));
          expect(advert['accepts'], ['link', 'files']);

          final second = await instance().claim(link: 'viewer://open?x=1');

          expect(second, isA<SingleInstanceDelivered>());
          expect(await received, const SingleInstanceLink('viewer://open?x=1'));
        });

        test('links still carries the links, and only those', () async {
          final running = await primary(activation: true);
          final links = running.links.take(1).toList();

          expect(
            await instance().claim(files: [file('a.vcd')]),
            isA<SingleInstanceDelivered>(),
          );
          expect(
            await instance().claim(activateIfRunning: true),
            isA<SingleInstanceDelivered>(),
          );
          expect(
            await instance().claim(link: 'viewer://open?x=2'),
            isA<SingleInstanceDelivered>(),
          );

          expect(await links, ['viewer://open?x=2']);
        });
      });

      group('what the running instance does not take', () {
        test('an activation request it did not agree to', () async {
          final running = await primary();
          final seen = <SingleInstanceDelivery>[];
          running.deliveries.listen(seen.add);

          final second = await instance().claim(activateIfRunning: true);

          expect(
            second,
            standalone(SingleInstanceStandaloneReason.notAccepted),
          );
          await pumpEventQueue();
          expect(seen, isEmpty);
        });

        test('files, when it has no file policy', () async {
          await primary(withFiles: false);

          final second = await instance().claim(files: [file('a.vcd')]);

          expect(
            second,
            standalone(SingleInstanceStandaloneReason.notAccepted),
          );
        });

        test('without activateIfRunning a bare launch still runs on its '
            'own', () async {
          await primary(activation: true);

          final second = await instance().claim(files: const []);

          expect(
            second,
            standalone(SingleInstanceStandaloneReason.anotherInstanceRuns),
          );
        });
      });

      group('the launch refuses its own files', () {
        final cases = <String, List<String> Function(String Function(String))>{
          'a relative path': (f) => ['a.vcd'],
          'a missing file': (f) => [f('missing.vcd')],
          'a directory': (f) => [f('dir.vcd')],
          'a wrong extension': (f) => [f('d.txt')],
          'too many paths': (f) => [
            f('a.vcd'),
            f('b.vcd'),
            f('e.vcd'),
            f('a.vcd'),
          ],
          'an oversize path': (f) => [f('${'x' * 250}.vcd')],
        };
        for (final MapEntry(key: name, value: paths) in cases.entries) {
          test(name, () async {
            final running = await primary();
            final seen = <SingleInstanceDelivery>[];
            running.deliveries.listen(seen.add);

            final second = await instance().claim(files: paths(file));

            expect(
              second,
              standalone(SingleInstanceStandaloneReason.filesRejected),
            );
            await pumpEventQueue();
            expect(seen, isEmpty);
          });
        }

        test('files without a file policy', () async {
          await primary();

          final second = await instance(
            withFiles: false,
          ).claim(files: [file('a.vcd')]);

          expect(
            second,
            standalone(SingleInstanceStandaloneReason.filesRejected),
          );
        });

        test('a link and files at once', () async {
          final second = await instance().claim(
            link: 'viewer://open',
            files: [file('a.vcd')],
          );

          expect(second, standalone(SingleInstanceStandaloneReason.failed));
        });
      });

      test('the running instance decides: a file its policy refuses comes '
          'back refused', () async {
        final running = await primary();
        final seen = <SingleInstanceDelivery>[];
        running.deliveries.listen(seen.add);

        final second = await instance(
          extensions: const ['vcd', 'fst'],
        ).claim(files: [file('c.fst')]);

        expect(second, standalone(SingleInstanceStandaloneReason.refused));
        await pumpEventQueue();
        expect(seen, isEmpty);
      });

      // A peer holding the token that skips the launch's own checks: the
      // running instance refuses on its own account.
      group('the running instance refuses', () {
        late SingleInstancePrimary running;
        late String token;
        final seen = <SingleInstanceDelivery>[];

        setUp(() async {
          seen.clear();
          running = await primary(activation: true);
          running.deliveries.listen(seen.add);
          token = SingleInstanceAdvert.read(rendezvous().advertPath)!.token;
        });

        Future<void> refused({
          required String kind,
          required List<String> items,
          SingleInstanceDelivery? signed,
          bool tamper = false,
        }) async {
          final answer = await _exchangeV2(
            rendezvous(),
            token: token,
            kind: kind,
            items: items,
            signed:
                signed ??
                switch (kind) {
                  'files' => SingleInstanceFiles(items),
                  'link' => SingleInstanceLink(items.single),
                  _ => const SingleInstanceActivate(),
                },
            tamper: tamper,
          );
          expect(answer, anyOf(kSingleInstanceRefused, isNull));
          await pumpEventQueue();
          expect(seen, isEmpty);
        }

        test('a relative path', () async {
          await refused(kind: 'files', items: ['a.vcd']);
        });

        test('a missing file', () async {
          await refused(kind: 'files', items: [file('missing.vcd')]);
        });

        test('a directory', () async {
          await refused(kind: 'files', items: [file('dir.vcd')]);
        });

        test('a wrong extension', () async {
          await refused(kind: 'files', items: [file('d.txt')]);
        });

        test('too many paths', () async {
          await refused(
            kind: 'files',
            items: [file('a.vcd'), file('b.vcd'), file('e.vcd'), file('a.vcd')],
          );
        });

        test('an oversize path', () async {
          await refused(kind: 'files', items: [file('${'x' * 250}.vcd')]);
        });

        test('a tampered proof', () async {
          await refused(kind: 'files', items: [file('a.vcd')], tamper: true);
        });

        test('files under the proof of an activation request', () async {
          await refused(
            kind: 'files',
            items: [file('a.vcd')],
            signed: const SingleInstanceActivate(),
          );
        });

        test('an activation request under a files proof', () async {
          await refused(
            kind: 'activate',
            items: const [],
            signed: SingleInstanceFiles([file('a.vcd')]),
          );
        });

        test('a link under a files proof', () async {
          await refused(
            kind: 'link',
            items: const ['viewer://open'],
            signed: SingleInstanceFiles(const ['viewer://open']),
          );
        });

        test('paths reordered under the proof', () async {
          await refused(
            kind: 'files',
            items: [file('b.vcd'), file('a.vcd')],
            signed: SingleInstanceFiles([file('a.vcd'), file('b.vcd')]),
          );
        });

        test('a kind it does not know', () async {
          await refused(
            kind: 'run',
            items: const [],
            signed: const SingleInstanceActivate(),
          );
        });

        test('the same proof accepted as itself, for contrast', () async {
          final answer = await _exchangeV2(
            rendezvous(),
            token: token,
            kind: 'files',
            items: [file('a.vcd')],
            signed: SingleInstanceFiles([file('a.vcd')]),
          );
          expect(answer, kSingleInstanceAccepted);
          await pumpEventQueue();
          expect(seen, [
            SingleInstanceFiles([file('a.vcd')]),
          ]);
        });
      });

      group('version skew', () {
        test('the link of a first-version launcher still arrives', () async {
          final running = await primary();
          final received = running.deliveries.first;
          final token = SingleInstanceAdvert.read(
            rendezvous().advertPath,
          )!.token;

          final answer = await _exchangeV1(
            rendezvous(),
            token: token,
            link: 'viewer://open?v=1',
          );

          expect(answer, kSingleInstanceAccepted);
          expect(await received, const SingleInstanceLink('viewer://open?v=1'));
        });

        test('meeting a first-version instance, a launch speaks the first '
            'version for a link and keeps files and activation', () async {
          final running = await primary(activation: true);
          final seen = <SingleInstanceDelivery>[];
          running.deliveries.listen(seen.add);
          final fake = await _FirstVersionServer.start(rendezvous());
          fakes.add(fake);

          final link = await instance().claim(link: 'viewer://open?old=1');
          final withFiles = await instance().claim(files: [file('a.vcd')]);
          final activate = await instance().claim(activateIfRunning: true);

          expect(link, isA<SingleInstanceDelivered>());
          expect(fake.links, ['viewer://open?old=1']);
          expect(fake.greetings, hasLength(1));
          expect(
            fake.greetings.single,
            startsWith('$kSingleInstanceProtocolV1 '),
          );
          expect(
            withFiles,
            standalone(SingleInstanceStandaloneReason.notAccepted),
          );
          expect(
            activate,
            standalone(SingleInstanceStandaloneReason.notAccepted),
          );
          await pumpEventQueue();
          expect(seen, isEmpty);
        });
      });

      group('concurrent launches', () {
        test('with files elect one instance and deliver the rest', () async {
          final claims = await Future.wait([
            for (var i = 0; i < 6; i++)
              instance().claim(
                files: [file(i.isEven ? 'a.vcd' : 'b.vcd')],
              ),
          ]);

          final primaries = claims.whereType<SingleInstancePrimary>().toList();
          expect(primaries, hasLength(1));
          opened.addAll(primaries);
          expect(claims.whereType<SingleInstanceDelivered>(), hasLength(5));
          final received = await primaries.single.deliveries.take(5).toList();
          expect(received.whereType<SingleInstanceFiles>(), hasLength(5));
        });

        test('of every kind elect one instance and deliver the rest', () async {
          final claims = await Future.wait([
            for (var i = 0; i < 6; i++)
              switch (i % 3) {
                0 => instance().claim(
                  link: 'viewer://open?n=$i',
                  activateIfRunning: true,
                ),
                1 => instance().claim(
                  files: [file('a.vcd')],
                  activateIfRunning: true,
                ),
                _ => instance().claim(activateIfRunning: true),
              },
          ]);

          final primaries = claims.whereType<SingleInstancePrimary>().toList();
          expect(primaries, hasLength(1));
          opened.addAll(primaries);
          expect(claims.whereType<SingleInstanceDelivered>(), hasLength(5));
          final received = await primaries.single.deliveries.take(5).toList();
          expect(received, hasLength(5));
        });
      });
    });
  }
}

String _hmac(String token, String message) =>
    Hmac(sha256, utf8.encode(token)).convert(utf8.encode(message)).toString();

Future<Socket> _connect(SingleInstanceRendezvous rendezvous) {
  if (rendezvous.transport == SingleInstanceTransport.unixSocket) {
    return Socket.connect(
      InternetAddress(rendezvous.socketPath, type: InternetAddressType.unix),
      0,
    );
  }
  final advert = SingleInstanceAdvert.read(rendezvous.advertPath)!;
  return Socket.connect(InternetAddress.loopbackIPv4, advert.port!);
}

/// Speaks the second exchange holding [token]: declares [kind] and sends
/// [items], under a proof for [signed] (altered when [tamper]). Returns the
/// running instance's answer, or null when it closed without one.
Future<String?> _exchangeV2(
  SingleInstanceRendezvous rendezvous, {
  required String token,
  required String kind,
  required List<String> items,
  required SingleInstanceDelivery signed,
  bool tamper = false,
}) async {
  final socket = await _connect(rendezvous);
  final lines = StreamIterator(
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter()),
  );
  try {
    final clientNonce = generateSingleInstanceSecret();
    socket.write('$kSingleInstanceProtocolV2 $clientNonce\n');
    if (!await lines.moveNext()) return null;
    final [serverNonce, serverProof] = lines.current.split(' ');
    expect(serverProof, _hmac(token, 'server:$clientNonce:$serverNonce'));
    var proof = singleInstanceClientProof(
      token: token,
      clientNonce: clientNonce,
      serverNonce: serverNonce,
      delivery: signed,
    );
    if (tamper) {
      proof = '${proof[0] == '0' ? '1' : '0'}${proof.substring(1)}';
    }
    final out = StringBuffer('$proof $kind ${items.length}\n');
    for (final item in items) {
      out.write('$item\n');
    }
    try {
      socket.add(Uint8List.fromList(utf8.encode('$out')));
      await socket.flush();
    } on SocketException {
      // The running instance may close before everything is written.
    }
    final answered = await lines.moveNext().catchError((Object _) => false);
    return answered ? lines.current : null;
  } finally {
    await lines.cancel();
    socket.destroy();
  }
}

/// Speaks the first exchange as a launcher built before the second existed:
/// the proofs as the README's "Exchange" gives them, computed here.
Future<String?> _exchangeV1(
  SingleInstanceRendezvous rendezvous, {
  required String token,
  required String link,
}) async {
  final socket = await _connect(rendezvous);
  final lines = StreamIterator(
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter()),
  );
  try {
    final clientNonce = generateSingleInstanceSecret();
    socket.write('crux-single-instance/1 $clientNonce\n');
    if (!await lines.moveNext()) return null;
    final [serverNonce, serverProof] = lines.current.split(' ');
    expect(serverProof, _hmac(token, 'server:$clientNonce:$serverNonce'));
    socket.write(
      '${_hmac(token, 'client:$clientNonce:$serverNonce:$link')} $link\n',
    );
    final answered = await lines.moveNext().catchError((Object _) => false);
    return answered ? lines.current : null;
  } finally {
    await lines.cancel();
    socket.destroy();
  }
}

/// A running instance as the first version was: its advert names only
/// `crux-single-instance/1`, and it speaks only that exchange, written here
/// from the README rather than taken from the package.
///
/// It takes over the rendezvous address of a running instance that holds the
/// lock, since one process cannot hold a lock against itself.
class _FirstVersionServer {
  _FirstVersionServer._(this._server, this._token) {
    _server.listen((socket) => unawaited(_serve(socket)));
  }

  final ServerSocket _server;
  final String _token;

  /// Each greeting line received.
  final List<String> greetings = [];

  /// Each link accepted.
  final List<String> links = [];

  static Future<_FirstVersionServer> start(
    SingleInstanceRendezvous rendezvous,
  ) async {
    final token = generateSingleInstanceSecret();
    final ServerSocket server;
    int? port;
    if (rendezvous.transport == SingleInstanceTransport.unixSocket) {
      File(rendezvous.socketPath).deleteSync();
      server = await ServerSocket.bind(
        InternetAddress(rendezvous.socketPath, type: InternetAddressType.unix),
        0,
      );
    } else {
      server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      port = server.port;
    }
    File(rendezvous.advertPath).writeAsStringSync(
      jsonEncode({
        'protocol': 'crux-single-instance/1',
        'token': token,
        'port': ?port,
      }),
    );
    return _FirstVersionServer._(server, token);
  }

  Future<void> _serve(Socket socket) async {
    final lines = StreamIterator(
      socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter()),
    );
    try {
      if (!await lines.moveNext()) return;
      greetings.add(lines.current);
      final greeting = lines.current.split(' ');
      if (greeting.length != 2 || greeting[0] != 'crux-single-instance/1') {
        socket.write('refused\n');
        return;
      }
      final clientNonce = greeting[1];
      final serverNonce = generateSingleInstanceSecret();
      socket.write(
        '$serverNonce ${_hmac(_token, 'server:$clientNonce:$serverNonce')}\n',
      );
      if (!await lines.moveNext()) return;
      final line = lines.current;
      final space = line.indexOf(' ');
      final link = line.substring(space + 1);
      final ok =
          space > 0 &&
          line.substring(0, space) ==
              _hmac(_token, 'client:$clientNonce:$serverNonce:$link');
      if (ok) links.add(link);
      socket.write(ok ? 'ok\n' : 'refused\n');
    } on Object {
      // A launch that went away; nothing to answer.
    } finally {
      try {
        await socket.flush();
      } on Object {
        // Already gone.
      }
      await lines.cancel();
      socket.destroy();
    }
  }

  Future<void> close() => _server.close();
}
