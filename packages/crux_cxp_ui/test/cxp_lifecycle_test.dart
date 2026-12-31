// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// The shared CXP lifecycle, end to end over real loopback sockets and a real
// discovery directory: two products in one process, each in its own root
// container, as two apps on one machine.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crux_cxp/crux_cxp.dart';
import 'package:crux_cxp_ui/crux_cxp_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Handler extends CruxCxpRequestHandler {
  _Handler({this.hang = false});

  final bool hang;
  final List<ElementId> highlighted = <ElementId>[];
  final List<RequestHighlight> requests = <RequestHighlight>[];
  final List<String> opened = <String>[];
  final List<NotifySelection> selections = <NotifySelection>[];

  final Completer<void> _firstSelection = Completer<void>();
  final Completer<void> _firstRequest = Completer<void>();

  /// Whether a selection has reached the handler yet.
  bool get firstSelectionSeen => _firstSelection.isCompleted;

  /// Completes when the first honoured highlight reaches the handler.
  Future<void> get firstRequest => _firstRequest.future;

  @override
  Future<CruxCxpHandlerResult> openSource(
    RequestOpenSource request,
    PeerIdentity from,
  ) async {
    opened.add('${request.filePath}:${request.line}');
    return CruxCxpHandlerResult.ok;
  }

  @override
  Future<CruxCxpHandlerResult> openArtifact(
    RequestOpenArtifact request,
    PeerIdentity from,
  ) async {
    throw StateError('no such design');
  }

  @override
  void selection(NotifySelection message, PeerIdentity from) {
    selections.add(message);
    if (!_firstSelection.isCompleted) _firstSelection.complete();
  }

  /// How a `request_signal_values` is answered; null keeps the default.
  Future<CruxCxpSignalValuesResult> Function(RequestSignalValues request)?
  answer;

  final List<NotifyCursor> cursors = <NotifyCursor>[];

  @override
  Future<CruxCxpSignalValuesResult> signalValues(
    RequestSignalValues request,
    PeerIdentity from,
  ) {
    final answer = this.answer;
    return answer == null ? super.signalValues(request, from) : answer(request);
  }

  @override
  void cursor(NotifyCursor message, PeerIdentity from) => cursors.add(message);

  @override
  Future<CruxCxpHandlerResult> highlight(
    RequestHighlight request,
    PeerIdentity from,
  ) async {
    if (hang) await Completer<void>().future;
    if (request.element.kind == ElementKind.port) {
      throw const FileSystemException('cannot open', '/home/user/secret/a.v');
    }
    if (request.element.kind != ElementKind.net) {
      return const CruxCxpHandlerResult(
        honored: false,
        reason: 'nothing named that',
      );
    }
    highlighted.add(request.element);
    requests.add(request);
    if (!_firstRequest.isCompleted) _firstRequest.complete();
    return CruxCxpHandlerResult.ok;
  }
}

/// The platform layer of the foreground hand-off, faked: records every
/// yield and every take, and answers what the test sets.
class _FakeForeground {
  /// What a yield answers: a token, empty, or null for "no hand-off".
  String? token = 'activation-1';

  /// What a take answers.
  bool raises = true;

  final List<int> yielded = <int>[];
  final List<String> taken = <String>[];

  CruxCxpForegroundHandoff get handoff => CruxCxpForegroundHandoff(
    yieldTo: (processId) async {
      yielded.add(processId);
      return token;
    },
    take: (activationToken) async {
      taken.add(activationToken);
      return raises;
    },
  );
}

Future<void> _until(
  bool Function() done, {
  String? reason,
}) async {
  for (var i = 0; i < 200; i++) {
    if (done()) return;
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
  fail('timed out waiting${reason == null ? '' : ' for $reason'}');
}

Future<int> _freePort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    dir = await Directory.systemTemp.createTemp('crux_cxp_lifecycle_');
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  List<String> manifests() => dir.existsSync()
      ? dir.listSync().map((e) => e.path).toList()
      : const <String>[];

  ProviderContainer product(
    String name, {
    CruxCxpSettings? launch = const CruxCxpSettings(enabled: true, port: 0),
    CruxCxpRequestHandler handler = const CruxCxpRequestHandler(),
    void Function()? attention,
    CruxCxpForegroundHandoff? handoff,
    bool transport = true,
    void Function(CrossProbeSendRecord record)? observer,
    bool Function({required bool userEnabled})? policy,
  }) {
    final container =
        ProviderContainer(
            overrides: [
              cruxCxpProductBindingProvider.overrideWithValue(
                CruxCxpProductBinding(
                  productName: name,
                  defaultPort: 54329,
                  prefsPrefix: '$name.',
                ),
              ),
              cruxCxpManifestDirectoryProvider.overrideWith(
                (_) async => dir.path,
              ),
              cruxCxpTransportAvailableProvider.overrideWithValue(transport),
              cruxCxpRequestHandlerProvider.overrideWithValue(handler),
              cruxCxpAttentionRequesterProvider.overrideWithValue(attention),
              cruxCxpForegroundHandoffProvider.overrideWithValue(handoff),
              crossProbeSendObserverProvider.overrideWithValue(observer),
              if (policy != null)
                cruxCxpServerPolicyProvider.overrideWithValue(policy),
              if (launch != null)
                cruxCxpLaunchSettingsProvider.overrideWithValue(launch),
            ],
          )
          // Keep the peer and unreachable streams subscribed, as the panel and
          // the toolbar badge do.
          ..listen(cruxCxpPeersProvider, (_, _) {})
          ..listen(cruxCxpUnreachablePeersProvider, (_, _) {})
          ..listen(cruxCxpEventLogProvider, (_, _) {});
    addTearDown(container.dispose);
    return container;
  }

  Future<CruxCxpRuntime?> runtimeOf(ProviderContainer c) =>
      c.read(cruxCxpRuntimeProvider.future);

  test('settings survive a relaunch, under the product keys', () async {
    final first = product('netcrux', launch: null, transport: false);
    final settings = first.read(cruxCxpSettingsProvider.notifier);
    await settings.loaded;
    await settings.setEnabled(enabled: false);
    await settings.setPort(50123);
    await settings.setBroadcastSelection(broadcastSelection: false);
    first.dispose();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('netcrux.cxpServerEnabled'), isFalse);
    expect(prefs.getInt('netcrux.cxpServerPort'), 50123);

    final again = product('netcrux', launch: null, transport: false);
    await again.read(cruxCxpSettingsProvider.notifier).loaded;
    expect(
      again.read(cruxCxpSettingsProvider),
      const CruxCxpSettings(
        enabled: false,
        port: 50123,
        broadcastSelection: false,
      ),
    );
    // The launch loader reads the same thing for main() to hand in.
    expect(
      await loadCruxCxpLaunchSettings(
        again.read(cruxCxpProductBindingProvider),
      ),
      again.read(cruxCxpSettingsProvider),
    );
  });

  test(
    'a launch with CXP off never starts the server or writes a manifest',
    () async {
      final off = product(
        'wavecrux',
        launch: const CruxCxpSettings(enabled: false, port: 0),
      );
      expect(await runtimeOf(off), isNull);
      expect(off.read(cruxCxpServerStatusProvider).running, isFalse);
      expect(manifests(), isEmpty);
    },
  );

  test("the organization's policy can hold the server off whatever the user "
      'set', () async {
    final c = product(
      'wavecrux',
      policy: ({required userEnabled}) => false,
    );
    expect(c.read(cruxCxpSettingsProvider).enabled, isTrue);
    expect(await runtimeOf(c), isNull);
    expect(manifests(), isEmpty);
  });

  test('CXP runs on the desktop only', () {
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      final desktop = <TargetPlatform>{
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      }.contains(platform);
      expect(cruxCxpDesktopHost(), desktop, reason: '$platform');
    }
    debugDefaultTargetPlatformOverride = null;
  });

  test('saved settings that say off keep the server off while they load, and '
      'after', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'lintcrux.cxpServerEnabled': false,
    });
    final c = product('lintcrux', launch: null);
    expect(c.read(cruxCxpSettingsProvider).enabled, isFalse);
    expect(await runtimeOf(c), isNull);
    await c.read(cruxCxpSettingsProvider.notifier).loaded;
    expect(await runtimeOf(c), isNull);
    expect(manifests(), isEmpty);
  });

  test('two products find each other; turning CXP off empties the peer list '
      'and the badge', () async {
    final wave = product('wavecrux');
    expect((await runtimeOf(wave))!.isAvailable, isTrue);
    expect(manifests(), hasLength(1));
    final net = product('netcrux');
    await runtimeOf(net);
    await _until(
      () => wave.read(cruxCxpPeersProvider).isNotEmpty,
      reason: 'WaveCrux to see NetCrux',
    );
    await _until(
      () => net.read(cruxCxpPeersProvider).isNotEmpty,
      reason: 'NetCrux to see WaveCrux',
    );
    expect(wave.read(cruxCxpConnectedPeerCountProvider), 1);
    expect(wave.read(crossProbeTargetsProvider).single.label, 'NetCrux');

    await wave
        .read(cruxCxpSettingsProvider.notifier)
        .setEnabled(enabled: false);
    expect(await runtimeOf(wave), isNull);
    await _until(() => wave.read(cruxCxpPeersProvider).isEmpty);
    expect(wave.read(cruxCxpConnectedPeerCountProvider), 0);
    expect(wave.read(crossProbeTargetsProvider), isEmpty);
    // The manifest went with the server.
    await _until(() => manifests().length == 1, reason: 'manifest removal');
  });

  test('a new port restarts a running server on it at once', () async {
    final c = product('simcrux');
    final before = await runtimeOf(c);
    expect(before!.isAvailable, isTrue);
    final port = await _freePort();
    await c.read(cruxCxpSettingsProvider.notifier).setPort(port);
    final after = await runtimeOf(c);
    expect(after, isNot(same(before)));
    expect(after!.boundPort, port);
    expect(before.isAvailable, isFalse, reason: 'the old server stopped');
  });

  test('a second window of a product, whose port the first holds, listens '
      'on a port the system assigns and is still a peer', () async {
    final port = await _freePort();
    final launch = CruxCxpSettings(enabled: true, port: port);
    final first = product('wavecrux', launch: launch);
    final held = await runtimeOf(first);
    expect(held!.boundPort, port);
    expect(held.takenPort, isNull);
    expect(first.read(cruxCxpTakenPortProvider), isNull);
    // Peer ids carry the process id and the start time in milliseconds; two
    // windows in one process must not start in the same millisecond.
    await Future<void>.delayed(const Duration(milliseconds: 5));

    final second = product('wavecrux', launch: launch);
    final runtime = await runtimeOf(second);
    expect(runtime!.isAvailable, isTrue, reason: runtime.unavailableReason);
    expect(runtime.unavailableReason, isNull);
    final assigned = runtime.boundPort;
    expect(assigned, isNotNull);
    expect(assigned, isNot(port));
    expect(runtime.takenPort, port);
    expect(second.read(cruxCxpServerStatusProvider), (
      running: true,
      port: assigned,
      problem: null,
    ));
    expect(second.read(cruxCxpTakenPortProvider), port);

    // Its manifest names the port it holds (CXP §10.2 `port`), so peers dial
    // it there.
    final written = File(
      '${dir.path}${Platform.pathSeparator}'
      '${runtime.selfIdentity.peerId}.json',
    );
    final manifest =
        jsonDecode(await written.readAsString()) as Map<String, Object?>;
    expect(manifest['port'], assigned);
    expect(manifests(), hasLength(2));

    await _until(
      () => first
          .read(cruxCxpPeersProvider)
          .any((p) => p.peerId == runtime.selfIdentity.peerId),
      reason: 'the first window to see the second',
    );
    await _until(
      () => second
          .read(cruxCxpPeersProvider)
          .any((p) => p.peerId == held.selfIdentity.peerId),
      reason: 'the second window to see the first',
    );
  });

  test('an exit request, as a window close or a termination signal sends '
      'it, removes the manifest and lets the exit go ahead', () async {
    final c = product('netcrux');
    final runtime = await runtimeOf(c);
    expect(runtime!.isAvailable, isTrue);
    expect(manifests(), hasLength(1));
    // What the engine sends Dart when it is asked to quit.
    final reply = Completer<Object?>();
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          SystemChannels.platform.name,
          SystemChannels.platform.codec.encodeMethodCall(
            const MethodCall('System.requestAppExit'),
          ),
          (data) => reply.complete(
            data == null
                ? null
                : SystemChannels.platform.codec.decodeEnvelope(data),
          ),
        );
    expect(await reply.future, {'response': 'exit'});
    expect(manifests(), isEmpty, reason: 'the port and token left with it');
    expect(runtime.isAvailable, isFalse);
  });

  test(
    'a port change with the server off is kept for the next start',
    () async {
      final c = product(
        'simcrux',
        launch: const CruxCxpSettings(enabled: false, port: 0),
      );
      final port = await _freePort();
      await c.read(cruxCxpSettingsProvider.notifier).setPort(port);
      expect(await runtimeOf(c), isNull);
      await c.read(cruxCxpSettingsProvider.notifier).setEnabled(enabled: true);
      expect((await runtimeOf(c))!.boundPort, port);
    },
  );

  group('sending', () {
    late ProviderContainer wave;
    late ProviderContainer net;
    late _Handler handler;
    late int attention;
    late PeerIdentity netPeer;
    late List<CrossProbeSendRecord> observed;

    setUp(() async {
      handler = _Handler();
      attention = 0;
      observed = <CrossProbeSendRecord>[];
      wave = product('wavecrux', observer: observed.add);
      await runtimeOf(wave);
      net = product('netcrux', handler: handler, attention: () => attention++);
      await runtimeOf(net);
      await _until(() => wave.read(cruxCxpPeersProvider).isNotEmpty);
      await _until(() => net.read(cruxCxpPeersProvider).isNotEmpty);
      netPeer = wave.read(cruxCxpPeersProvider).single;
    });

    CrossProbeSelection selection(ElementKind kind) => CrossProbeSelection(
      candidates: <ElementId>[ElementId(kind: kind, path: 'top.clk')],
    );

    test('an acknowledged send lands, asks for attention, and is logged on '
        'both sides', () async {
      final outcome = await wave
          .read(crossProbeDispatcherProvider)
          .send(netPeer, selection(ElementKind.net));
      expect(outcome.kind, CrossProbeOutcomeKind.sent);
      expect(outcome.target, 'NetCrux');
      expect(handler.highlighted.single.path, 'top.clk');
      expect(attention, 1);
      expect(
        wave.read(cruxCxpEventLogProvider).map((e) => e.kind),
        contains(CrossProbeEventKind.highlightSent),
      );
      await _until(
        () => net
            .read(cruxCxpEventLogProvider)
            .any((e) => e.kind == CrossProbeEventKind.highlightReceived),
      );
    });

    test(
      'a selection time travels in the request unchanged; none sends none',
      () async {
        final dispatcher = wave.read(crossProbeDispatcherProvider);
        const element = ElementId(kind: ElementKind.net, path: 'top.clk');
        await dispatcher.send(
          netPeer,
          CrossProbeSelection(
            candidates: const <ElementId>[element],
            time: CxpTime.parse('41250ps'),
          ),
        );
        await dispatcher.send(
          netPeer,
          CrossProbeSelection(
            candidates: const <ElementId>[element],
            time: CxpTime.ticks(42),
          ),
        );
        await dispatcher.send(
          netPeer,
          const CrossProbeSelection(candidates: <ElementId>[element]),
        );
        expect(handler.requests.map((r) => r.time?.toJson()), <String?>[
          '41250ps',
          '42',
          null,
        ]);
      },
    );

    test('open-source and open-artifact requests reach the handler and are '
        'acknowledged; a selection broadcast follows its setting', () async {
      final runtime = (await runtimeOf(wave))!;
      expect(
        runtime.sendTo(
          netPeer.peerId,
          const RequestOpenSource(filePath: '/rtl/top.sv', line: 12),
        ),
        isTrue,
      );
      expect(
        runtime.sendTo(
          netPeer.peerId,
          const RequestOpenArtifact(designId: 'abc', artifactKind: 'netlist'),
        ),
        isTrue,
      );
      await _until(() => handler.opened.isNotEmpty);
      expect(handler.opened.single, '/rtl/top.sv:12');
      expect(attention, 1, reason: 'an honoured open asks for attention');
      await _until(
        () => net
            .read(cruxCxpEventLogProvider)
            .any((e) => e.kind == CrossProbeEventKind.openArtifact),
      );

      broadcastCruxCxpSelection(
        wave.read,
        const NotifySelection(
          elements: <ElementId>[ElementId(kind: ElementKind.net, path: 'a')],
        ),
      );
      await _until(() => handler.selections.isNotEmpty);
      await wave
          .read(cruxCxpSettingsProvider.notifier)
          .setBroadcastSelection(broadcastSelection: false);
      broadcastCruxCxpSelection(
        wave.read,
        const NotifySelection(
          elements: <ElementId>[ElementId(kind: ElementKind.net, path: 'b')],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(handler.selections, hasLength(1));
      expect(
        wave.read(cruxCxpEventLogProvider).map((e) => e.kind),
        contains(CrossProbeEventKind.selectionSent),
      );
    });

    // CXP §9.12 to §9.14 (rev. 13): cursor following and signal values.
    group('cursor and signal values', () {
      final at = CxpTime.parse('41250ps');
      RequestSignalValues request(List<String> paths) => RequestSignalValues(
        time: at,
        elements: <ElementId>[
          for (final p in paths) ElementId(kind: ElementKind.net, path: p),
        ],
      );
      bool logsContinuous(ProviderContainer c) => c
          .read(cruxCxpEventLogProvider)
          .any(
            (e) =>
                e.messageKind == CxpMessageKind.notifyCursor ||
                e.messageKind == CxpMessageKind.requestSignalValues ||
                e.messageKind == CxpMessageKind.requestSignalValuesAck,
          );

      test('a product that reads no trace still acknowledges, declining, '
          'and neither side logs it', () async {
        final runtime = (await runtimeOf(wave))!;
        final delivery = await runtime.requestSignalValues(
          netPeer.peerId,
          request(['top.a']),
        );
        expect(delivery.delivered, isTrue);
        expect(delivery.ack, isNotNull, reason: 'never silence');
        expect(delivery.ack!.honored, isFalse);
        expect(delivery.ack!.reason, 'unsupported');
        expect(logsContinuous(wave), isFalse);
        expect(logsContinuous(net), isFalse);
      });

      test("a product's values come back as it answered them", () async {
        handler.answer = (r) async => CruxCxpSignalValuesResult.read(
          time: at,
          root: 'testbench.uut',
          traceId: 'tab-1',
          values: <CxpSignalValue>[
            CxpSignalValue.fromBits(
              path: r.elements[0].path,
              bits: '00001111',
              radix: CxpSignalRadix.hex,
            ),
            CxpSignalValue.unread(
              path: r.elements[1].path,
              state: CxpSignalState.unknownPath,
            ),
          ],
        );
        final runtime = (await runtimeOf(wave))!;
        final asked = request(['top.a', 'top.b']);
        final ack = (await runtime.requestSignalValues(
          netPeer.peerId,
          asked,
        )).ack!;
        expect(ack.honored, isTrue);
        expect(ack.answers(asked), isTrue);
        expect(ack.time, at);
        expect(ack.root, 'testbench.uut');
        expect(ack.traceId, 'tab-1');
        expect(ack.values.first.value, '0f');
        expect(ack.values.last.state, CxpSignalState.unknownPath);
      });

      test('an answer that does not answer the request, or a handler that '
          'throws, is declined with the fixed reason', () async {
        final runtime = (await runtimeOf(wave))!;
        handler.answer = (r) async => CruxCxpSignalValuesResult.read(
          time: at,
          values: <CxpSignalValue>[
            CxpSignalValue.unread(path: 'top.other', state: 'unknown_path'),
          ],
        );
        var ack = (await runtime.requestSignalValues(
          netPeer.peerId,
          request(['top.a']),
        )).ack!;
        expect(ack.honored, isFalse);
        expect(ack.reason, CruxCxpRuntime.handlerFailedReason);

        handler.answer = (r) async => CruxCxpSignalValuesResult.read(
          time: at,
          values: <CxpSignalValue>[
            CxpSignalValue.fromBits(
              path: 'top.a',
              bits: '1',
              radix: CxpSignalRadix.binary,
            ),
          ],
        );
        ack = (await runtime.requestSignalValues(
          netPeer.peerId,
          request(['top.a']),
        )).ack!;
        expect(ack.honored, isFalse, reason: 'a read value needs its root');
        expect(ack.reason, CruxCxpRuntime.handlerFailedReason);

        handler.answer = (r) async =>
            throw const FileSystemException('x', '/home/user/secret.vcd');
        ack = (await runtime.requestSignalValues(
          netPeer.peerId,
          request(['top.a']),
        )).ack!;
        expect(ack.honored, isFalse);
        expect(ack.reason, CruxCxpRuntime.handlerFailedReason);
      });

      test('one request to a peer is outstanding at a time, and only the '
          'latest waiting one is sent after it', () async {
        final release = Completer<void>();
        final asked = <String>[];
        var inFlight = 0;
        var most = 0;
        handler.answer = (r) async {
          asked.add(r.elements.single.path);
          inFlight++;
          if (inFlight > most) most = inFlight;
          if (r.elements.single.path == 'top.first') await release.future;
          inFlight--;
          return CruxCxpSignalValuesResult.read(
            time: at,
            values: <CxpSignalValue>[
              CxpSignalValue.unread(
                path: r.elements.single.path,
                state: CxpSignalState.unavailable,
              ),
            ],
          );
        };
        final runtime = (await runtimeOf(wave))!;
        final first = runtime.requestSignalValues(
          netPeer.peerId,
          request(['top.first']),
        );
        await _until(() => asked.isNotEmpty, reason: 'the first request');
        final second = runtime.requestSignalValues(
          netPeer.peerId,
          request(['top.second']),
        );
        final third = runtime.requestSignalValues(
          netPeer.peerId,
          request(['top.third']),
        );
        final replaced = await second;
        expect(replaced.superseded, isTrue);
        expect(replaced.delivered, isFalse);
        expect(replaced.ack, isNull);
        release.complete();
        final answers = await Future.wait([first, third]);
        expect(most, 1, reason: 'never two outstanding to one peer');
        expect(asked, ['top.first', 'top.third'], reason: 'never a stale one');
        expect(answers[0].ack!.values.single.path, 'top.first');
        expect(answers[0].superseded, isFalse);
        expect(answers[1].ack!.values.single.path, 'top.third');
        expect(answers[1].superseded, isFalse);
      });

      test('values too long for one frame are declined, never sent to '
          'drop the connection', () async {
        // Each path is short in characters and long on the wire: a control
        // character is six units once JSON escapes it. The request fits the
        // 1 MiB frame bound; 256 values of 1,024 bits echoing those paths
        // would not.
        final paths = [
          for (var i = 0; i < 256; i++)
            'top.${'\u0001' * 590}.w${i.toString().padLeft(3, '0')}',
        ];
        handler.answer = (r) async => CruxCxpSignalValuesResult.read(
          time: at,
          root: '',
          values: <CxpSignalValue>[
            for (final e in r.elements)
              CxpSignalValue.fromBits(
                path: e.path,
                bits: '1' * 1024,
                radix: CxpSignalRadix.binary,
              ),
          ],
        );
        final runtime = (await runtimeOf(wave))!;
        final delivery = await runtime.requestSignalValues(
          netPeer.peerId,
          request(paths),
        );
        expect(delivery.ack, isNotNull, reason: 'the connection survives');
        expect(delivery.ack!.honored, isFalse);
        expect(delivery.ack!.reason, CruxCxpRuntime.valuesTooLargeReason);
      });

      group('from a peer answered by hand', () {
        // This process's pid: discovery reaps a manifest whose pid is dead.
        final rawId = PeerIdentity(
          peerId: 'rawpeer-$pid-1',
          productName: 'rawpeer',
          productVersion: '1',
        );
        late LocalCxpServer raw;
        late List<InboundCxpMessage> received;
        late CruxCxpRuntime runtime;

        setUp(() async {
          // A bare server with a manifest: the runtime dials it and sends
          // over its link, and the test writes every answer itself.
          raw = LocalCxpServer(selfIdentity: rawId);
          await raw.start();
          addTearDown(raw.stop);
          received = <InboundCxpMessage>[];
          raw.inbound.listen((m) {
            if (m.message is RequestSignalValues) received.add(m);
          });
          final writer = CxpManifestWriter(manifestDirectory: dir.path);
          await writer.write(
            identity: rawId,
            host: '127.0.0.1',
            port: raw.boundPort!,
          );
          addTearDown(() async {
            await writer.remove();
            await writer.dispose();
          });
          runtime = (await runtimeOf(wave))!;
          await _until(
            () => runtime.peers.any((p) => p.peerId == rawId.peerId),
            reason: 'the runtime to reach the raw peer',
          );
        });

        RequestSignalValuesAck readAck(
          String inReplyTo,
          List<String> paths,
          String bit,
        ) => RequestSignalValuesAck(
          inReplyTo: inReplyTo,
          honored: true,
          time: at,
          root: '',
          values: <CxpSignalValue>[
            for (final p in paths)
              CxpSignalValue.fromBits(
                path: p,
                bits: bit,
                radix: CxpSignalRadix.binary,
              ),
          ],
        );

        void answer(InboundCxpMessage to, CxpMessage message) =>
            raw.sendTo(to.from.peerId, message);

        test('a late acknowledgement of a request that timed out is not '
            "taken for the next request's answer", () async {
          final timedOut = await runtime.requestSignalValues(
            rawId.peerId,
            request(['top.a']),
            timeout: const Duration(milliseconds: 200),
          );
          expect(timedOut.delivered, isTrue);
          expect(timedOut.ack, isNull);

          final next = runtime.requestSignalValues(
            rawId.peerId,
            request(['top.a']),
          );
          await _until(() => received.length == 2, reason: 'the second ask');
          final first = received[0];
          final second = received[1];
          // The first request's answers arrive first, same paths and all.
          answer(first, readAck(first.envelope.messageId, ['top.a'], '0'));
          answer(
            first,
            RequestSignalValuesAck.declined(
              inReplyTo: first.envelope.messageId,
              reason: 'late',
            ),
          );
          answer(second, readAck(second.envelope.messageId, ['top.a'], '1'));
          final got = await next;
          expect(got.ack!.inReplyTo, second.envelope.messageId);
          expect(got.ack!.honored, isTrue);
          expect(got.ack!.values.single.value, '1');
        });

        test('only the acknowledgement that names the request and answers '
            'its elements is taken', () async {
          final pending = runtime.requestSignalValues(
            rawId.peerId,
            request(['top.a']),
          );
          await _until(() => received.isNotEmpty, reason: 'the request');
          final asked = received.single;
          final id = asked.envelope.messageId;
          // Names the request, answers another element: discarded.
          answer(asked, readAck(id, ['top.other'], '0'));
          // Answers the element, names another request: not this answer.
          answer(asked, readAck('$id-not', ['top.a'], '0'));
          answer(asked, readAck(id, ['top.a'], '1'));
          final got = (await pending).ack!;
          expect(got.inReplyTo, id);
          expect(got.values.single.path, 'top.a');
          expect(got.values.single.value, '1');
        });

        test('an unknown_kind answer returns at once with its code, and the '
            'peer is not asked again on that connection', () async {
          raw.inbound.listen((m) {
            if (m.message is! RequestSignalValues) return;
            answer(
              m,
              ErrorResponse(
                code: CxpErrorCode.unknownKind,
                message: 'Unknown message kind "request_signal_values".',
                inReplyTo: m.envelope.messageId,
              ),
            );
          });
          final clock = Stopwatch()..start();
          final refused = await runtime.requestSignalValues(
            rawId.peerId,
            request(['top.a']),
          );
          expect(clock.elapsed, lessThan(const Duration(seconds: 4)));
          expect(refused.delivered, isTrue);
          expect(refused.ack, isNull);
          expect(refused.error, CxpErrorCode.unknownKind);

          final again = await runtime.requestSignalValues(
            rawId.peerId,
            request(['top.b']),
          );
          expect(again.delivered, isFalse);
          expect(again.error, CxpErrorCode.unknownKind);
          await Future<void>.delayed(const Duration(milliseconds: 200));
          expect(received, hasLength(1), reason: 'nothing sent after it');
        });
      });

      test("a cursor broadcast reaches the subscribed peer's handler and "
          'stays out of both logs', () async {
        // A broadcast goes only to a peer whose subscription the sender has
        // already read, and the peer list shows a peer before that. A cursor
        // is continuous traffic, sent again at the next move, so the test
        // sends it again each poll until the subscribed peer's handler has
        // it, instead of sending once into a window that a loaded machine
        // can leave open past any wait.
        // Each send carries its own design id, so a frame delivered twice
        // shows up as a repeated id however the sends are timed.
        final runtime = (await runtimeOf(wave))!;
        var sent = 0;
        await _until(
          () {
            runtime.broadcast(
              NotifyCursor(
                time: at,
                traceId: 'tab-1',
                designId: 'probe-${sent++}',
              ),
            );
            return handler.cursors.isNotEmpty;
          },
          reason: 'the cursor',
        );
        for (final cursor in handler.cursors) {
          expect(cursor.time, at);
          expect(cursor.traceId, 'tab-1');
        }
        final ids = handler.cursors.map((c) => c.designId).toList();
        expect(ids.toSet(), hasLength(ids.length), reason: 'once per send');
        expect(handler.selections, isEmpty, reason: 'never a selection');
        expect(logsContinuous(wave), isFalse);
        expect(logsContinuous(net), isFalse);
      });
    });

    test('the attention request follows its setting', () async {
      await net
          .read(cruxCxpSettingsProvider.notifier)
          .setRequestAttention(requestAttention: false);
      await wave
          .read(crossProbeDispatcherProvider)
          .send(netPeer, selection(ElementKind.net));
      expect(attention, 0);
    });

    test('the send observer hears every outcome with what was sent', () async {
      final dispatcher = wave.read(crossProbeDispatcherProvider);
      await dispatcher.send(netPeer, selection(ElementKind.net));
      await dispatcher.send(netPeer, selection(ElementKind.rule));
      expect(observed.map((r) => r.outcome.kind), [
        CrossProbeOutcomeKind.sent,
        CrossProbeOutcomeKind.notShowable,
      ]);
      expect(observed.first.element?.kind, ElementKind.net);
      expect(observed.first.peer, netPeer);
      expect(observed.last.element, isNull);
    });

    test('a refusal carries the peer reason', () async {
      final outcome = await wave
          .read(crossProbeDispatcherProvider)
          .send(netPeer, selection(ElementKind.scope));
      expect(outcome.kind, CrossProbeOutcomeKind.refused);
      expect(outcome.reason, 'nothing named that');
      expect(attention, 0);
    });

    test('a handler that throws is acknowledged with a fixed reason that '
        'never carries the error, or its path', () async {
      final outcome = await wave
          .read(crossProbeDispatcherProvider)
          .send(netPeer, selection(ElementKind.port));
      expect(outcome.kind, CrossProbeOutcomeKind.refused);
      expect(outcome.reason, CruxCxpRuntime.handlerFailedReason);
      expect(outcome.reason, isNot(contains('/home/user')));
      expect(attention, 0);
    });

    test('the active document reaches the other product through the '
        'manifest, reduced to its file name', () async {
      final runtime = (await runtimeOf(wave))!;
      await runtime.setActiveDocument('/home/user/secret/alu.vcd');
      expect(runtime.activeDocument, 'alu.vcd');
      await _until(
        () => net.read(cruxCxpPeersProvider).single.activeDocument == 'alu.vcd',
        reason: 'NetCrux to read the new manifest',
      );
      await runtime.setActiveDocument(null);
      await _until(
        () => net.read(cruxCxpPeersProvider).single.activeDocument == null,
        reason: 'NetCrux to read the cleared manifest',
      );
    });

    test('a kind the target cannot show is not sent', () async {
      final outcome = await wave
          .read(crossProbeDispatcherProvider)
          .send(netPeer, selection(ElementKind.rule));
      expect(outcome.kind, CrossProbeOutcomeKind.notShowable);
      expect(handler.highlighted, isEmpty);
    });

    test(
      'nothing selected, a peer gone, and the server off each say so',
      () async {
        final dispatcher = wave.read(crossProbeDispatcherProvider);
        expect(
          (await dispatcher.send(netPeer, null)).kind,
          CrossProbeOutcomeKind.nothingSelected,
        );
        expect(
          (await dispatcher.send(
            const PeerIdentity(
              peerId: 'netcrux-1-1',
              productName: 'netcrux',
              productVersion: '1',
            ),
            selection(ElementKind.net),
          )).kind,
          CrossProbeOutcomeKind.peerGone,
        );
        await wave
            .read(cruxCxpSettingsProvider.notifier)
            .setEnabled(enabled: false);
        await runtimeOf(wave);
        expect(
          (await dispatcher.send(netPeer, selection(ElementKind.net))).kind,
          CrossProbeOutcomeKind.serverOff,
        );
      },
    );
  });

  // crux-shared#73: a send to one named peer hands the foreground to it; a
  // broadcast never does. Both products run in this one process, so the
  // target's pid is this process's.
  group('bringing the target forward', () {
    late ProviderContainer wave;
    late ProviderContainer net;
    late _Handler handler;
    late int attention;
    late _FakeForeground sender;
    late _FakeForeground target;
    late PeerIdentity netPeer;

    setUp(() async {
      handler = _Handler();
      attention = 0;
      sender = _FakeForeground();
      target = _FakeForeground();
      wave = product('wavecrux', handoff: sender.handoff);
      await runtimeOf(wave);
      net = product(
        'netcrux',
        handler: handler,
        attention: () => attention++,
        handoff: target.handoff,
      );
      await runtimeOf(net);
      await _until(() => wave.read(cruxCxpPeersProvider).isNotEmpty);
      await _until(() => net.read(cruxCxpPeersProvider).isNotEmpty);
      netPeer = wave.read(cruxCxpPeersProvider).single;
    });

    Future<CrossProbeOutcome> send(ElementKind kind) => wave
        .read(crossProbeDispatcherProvider)
        .send(
          netPeer,
          CrossProbeSelection(
            candidates: <ElementId>[ElementId(kind: kind, path: 'top.clk')],
          ),
        );

    test('a directed send yields to the target process, and the target '
        'takes the foreground with the token instead of asking for '
        'attention', () async {
      expect((await send(ElementKind.net)).kind, CrossProbeOutcomeKind.sent);
      expect(sender.yielded, <int>[pid]);
      await _until(() => target.taken.isNotEmpty);
      expect(target.taken, <String>['activation-1']);
      expect(attention, 0);
      // The token is the runtime's: the product's handler never sees it.
      expect(
        handler.requests.single.metadata.containsKey(
          cxpBringForwardMetadataKey,
        ),
        isFalse,
      );
      expect(sender.taken, isEmpty, reason: 'the sender never raises itself');
      expect(target.yielded, isEmpty);
    });

    test('an empty token is still a hand-off', () async {
      sender.token = '';
      await send(ElementKind.net);
      await _until(() => target.taken.isNotEmpty);
      expect(target.taken, <String>['']);
      expect(attention, 0);
    });

    test('when the platform makes no hand-off, the target asks for '
        'attention and never raises', () async {
      sender.token = null;
      await send(ElementKind.net);
      expect(sender.yielded, <int>[pid]);
      expect(attention, 1);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(target.taken, isEmpty);
    });

    test(
      'a target whose window did not come forward asks for attention',
      () async {
        target.raises = false;
        await send(ElementKind.net);
        await _until(() => attention == 1);
        expect(target.taken, <String>['activation-1']);
      },
    );

    test('a refused request raises nothing and asks for nothing', () async {
      expect(
        (await send(ElementKind.scope)).kind,
        CrossProbeOutcomeKind.refused,
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(target.taken, isEmpty);
      expect(attention, 0);
    });

    test("the sender's setting off hands nothing over", () async {
      await wave
          .read(cruxCxpSettingsProvider.notifier)
          .setBringTargetForward(bringTargetForward: false);
      await send(ElementKind.net);
      expect(sender.yielded, isEmpty);
      expect(attention, 1);
      expect(target.taken, isEmpty);
    });

    test(
      "the target's setting off keeps it behind; it asks for attention",
      () async {
        await net
            .read(cruxCxpSettingsProvider.notifier)
            .setBringTargetForward(bringTargetForward: false);
        await send(ElementKind.net);
        expect(attention, 1);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(target.taken, isEmpty);
      },
    );

    test('a broadcast never yields and never raises, even carrying the key '
        'by hand', () async {
      final runtime = (await runtimeOf(wave))!;
      // A broadcast reaches only a peer whose subscription the server has
      // already read, and that frame follows the hello a moment after both
      // sides list each other as connected; a broadcast sent in that gap is
      // dropped and the handler would never hear it. Repeat the idempotent
      // selection until it lands (the subscription is then live), within
      // _until's bound, instead of waiting on a frame that may never come.
      await _until(() {
        if (handler.firstSelectionSeen) return true;
        runtime.broadcast(
          const NotifySelection(
            elements: <ElementId>[ElementId(kind: ElementKind.net, path: 'a')],
            metadata: <String, Object?>{cxpBringForwardMetadataKey: 'forged'},
          ),
        );
        return false;
      }, reason: 'the broadcast subscription to go live');
      runtime.broadcast(
        const RequestHighlight(
          element: ElementId(kind: ElementKind.net, path: 'b'),
          metadata: <String, Object?>{cxpBringForwardMetadataKey: 'forged'},
        ),
      );
      await handler.firstRequest.timeout(const Duration(seconds: 10));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(sender.yielded, isEmpty);
      expect(target.taken, isEmpty);
      expect(attention, 1, reason: 'the honoured request asks for attention');
    });

    test('a fire-and-forget send hands nothing over, even carrying the key '
        'by hand', () async {
      final runtime = (await runtimeOf(wave))!;
      expect(
        runtime.sendTo(
          netPeer.peerId,
          const RequestHighlight(
            element: ElementId(kind: ElementKind.net, path: 'c'),
            metadata: <String, Object?>{cxpBringForwardMetadataKey: 'forged'},
          ),
        ),
        isTrue,
      );
      await _until(() => attention == 1);
      expect(sender.yielded, isEmpty);
      expect(target.taken, isEmpty);
    });

    test(
      'a request to a peer that is not connected yields to nobody',
      () async {
        final outcome = await wave
            .read(crossProbeDispatcherProvider)
            .send(
              PeerIdentity(
                peerId: 'netcrux-$pid-1',
                productName: 'netcrux',
                productVersion: '1',
              ),
              const CrossProbeSelection(
                candidates: <ElementId>[
                  ElementId(kind: ElementKind.net, path: 'top.clk'),
                ],
              ),
            );
        expect(outcome.kind, CrossProbeOutcomeKind.peerGone);
        expect(sender.yielded, isEmpty);
      },
    );
  });

  group('the bring-forward key, read and written', () {
    const element = ElementId(kind: ElementKind.net, path: 'top.clk');

    test('only a request_highlight carrying a string hands a token over', () {
      expect(
        cruxCxpBringForwardToken(
          const RequestHighlight(
            element: element,
            metadata: <String, Object?>{cxpBringForwardMetadataKey: 'tok'},
          ),
        ),
        'tok',
      );
      expect(
        cruxCxpBringForwardToken(
          const RequestHighlight(
            element: element,
            metadata: <String, Object?>{cxpBringForwardMetadataKey: ''},
          ),
        ),
        '',
      );
      expect(
        cruxCxpBringForwardToken(const RequestHighlight(element: element)),
        isNull,
      );
      expect(
        cruxCxpBringForwardToken(
          const RequestHighlight(
            element: element,
            metadata: <String, Object?>{cxpBringForwardMetadataKey: true},
          ),
        ),
        isNull,
        reason: 'a value that is not a string is no hand-off',
      );
      expect(
        cruxCxpBringForwardToken(
          const NotifySelection(
            elements: <ElementId>[element],
            metadata: <String, Object?>{cxpBringForwardMetadataKey: 'tok'},
          ),
        ),
        isNull,
        reason: 'a selection is the broadcast kind',
      );
    });

    test('adding and removing the key keeps everything else', () {
      final request = RequestHighlight(
        element: element,
        time: CxpTime.parse('5ns'),
        metadata: const <String, Object?>{cxpDesignIdMetadataKey: 'd1'},
      );
      final marked = cruxCxpWithBringForward(request, 'tok');
      expect(marked.metadata, <String, Object?>{
        cxpDesignIdMetadataKey: 'd1',
        cxpBringForwardMetadataKey: 'tok',
      });
      expect(marked.time?.toJson(), '5ns');
      expect(marked.element, element);
      expect(cruxCxpWithoutBringForward(marked), request);
      expect(identical(cruxCxpWithoutBringForward(request), request), isTrue);
    });
  });

  test('a peer that never acknowledges is reported as no response', () async {
    final wave = product('wavecrux');
    await runtimeOf(wave);
    final net = product('netcrux', handler: _Handler(hang: true));
    await runtimeOf(net);
    await _until(() => wave.read(cruxCxpPeersProvider).isNotEmpty);
    final outcome =
        await CrossProbeDispatcher(
          wave.read,
          timeout: const Duration(milliseconds: 300),
        ).send(
          wave.read(cruxCxpPeersProvider).single,
          const CrossProbeSelection(
            candidates: <ElementId>[
              ElementId(kind: ElementKind.net, path: 'n'),
            ],
          ),
        );
    expect(outcome.kind, CrossProbeOutcomeKind.noResponse);
  });

  test('an unreachable peer is listed, and leaves when its manifest goes; a '
      'stop clears the list', () async {
    final dead = await _freePort();
    final ghost = CxpManifestWriter(manifestDirectory: dir.path);
    await ghost.write(
      identity: const PeerIdentity(
        peerId: 'ghost-1-1',
        productName: 'ghost',
        productVersion: '1',
      ),
      host: '127.0.0.1',
      port: dead,
    );
    final runtime = CruxCxpRuntime(
      binding: const CruxCxpProductBinding(
        productName: 'wavecrux',
        defaultPort: 54322,
        prefsPrefix: 'settings.',
      ),
      productVersion: 'test',
      manifestDirectory: dir.path,
      port: 0,
      handler: () => const CruxCxpRequestHandler(),
      discoveryFactory: (directory, self) => CxpDiscovery(
        manifestDirectory: directory,
        selfPeerId: self,
        scanInterval: const Duration(milliseconds: 100),
      ),
    );
    addTearDown(runtime.dispose);
    await runtime.start();
    await _until(
      () => runtime.unreachablePeers.isNotEmpty,
      reason: 'the dial to fail',
    );
    expect(runtime.unreachablePeers.single.peerId, 'ghost-1-1');

    await ghost.remove();
    await ghost.dispose();
    await _until(
      () => runtime.unreachablePeers.isEmpty,
      reason: 'the ghost to be forgotten',
    );

    await runtime.stop();
    expect(runtime.unreachablePeers, isEmpty);
    expect(runtime.peers, isEmpty);
  });

  test('a discovery scan that outlasts its stop is reported by stop() after '
      'the manifest is removed and the server is down', () async {
    final runtime = CruxCxpRuntime(
      binding: const CruxCxpProductBinding(
        productName: 'wavecrux',
        defaultPort: 54322,
        prefsPrefix: 'settings.',
      ),
      productVersion: 'test',
      manifestDirectory: dir.path,
      port: 0,
      handler: () => const CruxCxpRequestHandler(),
      discoveryFactory: (directory, self) =>
          _StuckDiscovery(manifestDirectory: directory, selfPeerId: self),
    );
    await runtime.start();
    expect(runtime.isAvailable, isTrue);
    expect(
      dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')),
      isNotEmpty,
    );

    await expectLater(runtime.dispose(), throwsA(isA<TimeoutException>()));

    expect(
      dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')),
      isEmpty,
      reason: 'the manifest must go even when discovery reports a timeout',
    );
    expect(runtime.isAvailable, isFalse);
    expect(runtime.peers, isEmpty);
  });

  test("a test factory's server that cannot bind is not replaced: the bind "
      'failure is the reason and no manifest is written', () async {
    var built = 0;
    final runtime = CruxCxpRuntime(
      binding: const CruxCxpProductBinding(
        productName: 'wavecrux',
        defaultPort: 54322,
        prefsPrefix: 'settings.',
      ),
      productVersion: 'test',
      manifestDirectory: dir.path,
      port: 54322,
      handler: () => const CruxCxpRequestHandler(),
      serverFactory: (self) {
        built++;
        return _UnbindableServer(selfIdentity: self, port: 54322);
      },
    );
    addTearDown(runtime.dispose);
    await runtime.start();
    expect(built, 1);
    expect(runtime.isAvailable, isFalse);
    expect(runtime.takenPort, isNull);
    expect(runtime.unavailableReason, contains('bind failed'));
    expect(runtime.unavailableReason, contains('port 54322'));
    expect(manifests(), isEmpty);
  });
}

/// A server whose every bind fails, naming the port it was asked for.
class _UnbindableServer extends LocalCxpServer {
  _UnbindableServer({required super.selfIdentity, super.port});

  @override
  Future<void> start() async =>
      throw SocketException('address in use, port $port');
}

/// A discovery whose stop reports a scan that would not finish.
class _StuckDiscovery extends CxpDiscovery {
  _StuckDiscovery({required super.manifestDirectory, super.selfPeerId});

  @override
  Future<void> stop() async {
    await super.stop();
    throw TimeoutException('scan still running', const Duration(seconds: 5));
  }
}
