// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_ide_layout/crux_ide_layout.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Calls {
  int reload = 0;
  int ignore = 0;
}

Widget _host(void Function(BuildContext) onPressed, {bool messenger = true}) {
  final body = Builder(
    builder: (context) => Center(
      child: ElevatedButton(
        onPressed: () => onPressed(context),
        child: const Text('go'),
      ),
    ),
  );
  if (!messenger) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(),
        child: Material(child: body),
      ),
    );
  }
  return MaterialApp(home: Scaffold(body: body));
}

void Function(BuildContext) _show(_Calls calls, {String message = 'changed'}) =>
    (context) => showCruxReloadPrompt(
      context,
      message: message,
      reloadLabel: 'Reload',
      ignoreLabel: 'Ignore',
      onReload: () => calls.reload++,
      onIgnore: () => calls.ignore++,
    );

/// Hides the prompt from its own dispose, the way a host widget does.
class _HidesOnDispose extends StatefulWidget {
  const _HidesOnDispose();

  @override
  State<_HidesOnDispose> createState() => _HidesOnDisposeState();
}

class _HidesOnDisposeState extends State<_HidesOnDispose> {
  ScaffoldMessengerState? _messenger;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    hideCruxReloadPromptOn(_messenger!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  group('showCruxReloadPrompt', () {
    testWidgets('shows a banner with Ignore before the reload action', (
      tester,
    ) async {
      await tester.pumpWidget(_host(_show(_Calls())));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      expect(find.byKey(kCruxReloadPromptKey), findsOneWidget);
      expect(find.text('changed'), findsOneWidget);
      final ignore = tester.getTopLeft(find.byKey(kCruxReloadPromptIgnoreKey));
      final reload = tester.getTopLeft(find.byKey(kCruxReloadPromptReloadKey));
      expect(ignore.dx, lessThan(reload.dx));
    });

    testWidgets('stays up: it has no timeout', (tester) async {
      await tester.pumpWidget(_host(_show(_Calls())));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.byKey(kCruxReloadPromptKey), findsOneWidget);
    });

    testWidgets('Ignore hides it and runs onIgnore only', (tester) async {
      final calls = _Calls();
      await tester.pumpWidget(_host(_show(calls)));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(kCruxReloadPromptIgnoreKey));
      await tester.pumpAndSettle();
      expect(find.byKey(kCruxReloadPromptKey), findsNothing);
      expect(calls.ignore, 1);
      expect(calls.reload, 0);
    });

    testWidgets('the reload action hides it and runs onReload only', (
      tester,
    ) async {
      final calls = _Calls();
      await tester.pumpWidget(_host(_show(calls)));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(kCruxReloadPromptReloadKey));
      await tester.pumpAndSettle();
      expect(find.byKey(kCruxReloadPromptKey), findsNothing);
      expect(calls.reload, 1);
      expect(calls.ignore, 0);
    });

    testWidgets('a second change while it is up does not stack a banner', (
      tester,
    ) async {
      final calls = _Calls();
      await tester.pumpWidget(_host(_show(calls)));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.byKey(kCruxReloadPromptKey), findsOneWidget);

      // One choice clears it; nothing was queued behind it.
      await tester.tap(find.byKey(kCruxReloadPromptIgnoreKey));
      await tester.pumpAndSettle();
      expect(find.byKey(kCruxReloadPromptKey), findsNothing);
      expect(calls.ignore, 1);
    });

    testWidgets('after a choice, the next change asks again', (tester) async {
      await tester.pumpWidget(_host(_show(_Calls())));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(kCruxReloadPromptIgnoreKey));
      await tester.pumpAndSettle();

      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.byKey(kCruxReloadPromptKey), findsOneWidget);
    });

    testWidgets('speaks the message through the screen reader', (
      tester,
    ) async {
      final spoken = <String>[];
      tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (
            message,
          ) async {
            final data = (message as Map<Object?, Object?>)['data'];
            if (data is Map<Object?, Object?>) {
              spoken.add('${data['message']}');
            }
            return null;
          });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockDecodedMessageHandler<dynamic>(
              SystemChannels.accessibility,
              null,
            ),
      );
      await tester.pumpWidget(_host(_show(_Calls(), message: 'alu.v changed')));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(spoken, contains('alu.v changed'));
    });

    testWidgets('is a no-op without a ScaffoldMessenger', (tester) async {
      await tester.pumpWidget(_host(_show(_Calls()), messenger: false));
      await tester.tap(find.text('go'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(kCruxReloadPromptKey), findsNothing);
    });
  });

  group('hideCruxReloadPrompt', () {
    testWidgets('hides the prompt without running either callback', (
      tester,
    ) async {
      final calls = _Calls();
      late BuildContext captured;
      await tester.pumpWidget(
        _host((context) {
          captured = context;
          _show(calls)(context);
        }),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      hideCruxReloadPrompt(captured);
      await tester.pumpAndSettle();
      expect(find.byKey(kCruxReloadPromptKey), findsNothing);
      expect(calls.reload + calls.ignore, 0);
    });

    testWidgets(
      'hides a prompt raised while the previous one was still closing',
      (tester) async {
        final calls = _Calls();
        late BuildContext captured;
        await tester.pumpWidget(
          _host((context) {
            captured = context;
            _show(calls, message: 'first')(context);
          }),
        );
        await tester.tap(find.text('go'));
        await tester.pumpAndSettle();
        expect(find.text('first'), findsOneWidget);

        // The first prompt is closed and a second raised before the first
        // has finished sliding out: the second waits in the messenger's
        // queue and takes the first one's place in the scaffold.
        hideCruxReloadPrompt(captured);
        _show(calls, message: 'second')(captured);
        await tester.pumpAndSettle();
        expect(find.text('second'), findsOneWidget);

        hideCruxReloadPrompt(captured);
        await tester.pumpAndSettle();
        expect(find.byKey(kCruxReloadPromptKey), findsNothing);
        expect(calls.reload + calls.ignore, 0);

        // And the next change asks again.
        _show(calls, message: 'third')(captured);
        await tester.pumpAndSettle();
        expect(find.text('third'), findsOneWidget);
      },
    );

    testWidgets('leaves a banner it did not show alone', (tester) async {
      late BuildContext captured;
      await tester.pumpWidget(
        _host((context) {
          captured = context;
          ScaffoldMessenger.of(context).showMaterialBanner(
            const MaterialBanner(
              content: Text('someone else'),
              actions: <Widget>[SizedBox.shrink()],
            ),
          );
        }),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      hideCruxReloadPrompt(captured);
      await tester.pumpAndSettle();
      expect(find.text('someone else'), findsOneWidget);
    });

    testWidgets(
      'while another banner is current, drops the queued prompt without '
      'touching it, and the prompt never shows afterwards',
      (tester) async {
        final calls = _Calls();
        late BuildContext captured;
        late ScaffoldFeatureController<
          MaterialBanner,
          MaterialBannerClosedReason
        >
        other;
        await tester.pumpWidget(
          _host((context) {
            captured = context;
            other = ScaffoldMessenger.of(context).showMaterialBanner(
              const MaterialBanner(
                content: Text('someone else'),
                actions: <Widget>[SizedBox.shrink()],
              ),
            );
            _show(calls)(context);
          }),
        );
        await tester.tap(find.text('go'));
        await tester.pumpAndSettle();
        expect(find.text('someone else'), findsOneWidget);
        expect(find.byKey(kCruxReloadPromptKey), findsNothing);

        hideCruxReloadPrompt(captured);
        await tester.pumpAndSettle();
        expect(find.text('someone else'), findsOneWidget);

        other.close();
        await tester.pumpAndSettle();
        expect(find.text('someone else'), findsNothing);
        expect(find.byKey(kCruxReloadPromptKey), findsNothing);
        expect(calls.reload + calls.ignore, 0);

        // The next change may ask again.
        _show(calls)(captured);
        await tester.pumpAndSettle();
        expect(find.byKey(kCruxReloadPromptKey), findsOneWidget);
      },
    );

    testWidgets(
      'with two root scaffolds, removes the dropped prompt once and leaves '
      'the banner queued behind it',
      (tester) async {
        final calls = _Calls();
        late BuildContext captured;
        late ScaffoldFeatureController<
          MaterialBanner,
          MaterialBannerClosedReason
        >
        first;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      captured = context;
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const Scaffold(body: Text('pushed')),
                        ),
                      );
                    },
                    child: const Text('go'),
                  ),
                ),
              ),
            ),
          ),
        );
        // The pushed route keeps the home route mounted offstage, so the
        // messenger has two root scaffolds registered.
        await tester.tap(find.text('go'));
        await tester.pumpAndSettle();

        final messenger = ScaffoldMessenger.of(captured);
        first = messenger.showMaterialBanner(
          const MaterialBanner(
            content: Text('first'),
            actions: <Widget>[SizedBox.shrink()],
          ),
        );
        _show(calls)(captured);
        messenger.showMaterialBanner(
          const MaterialBanner(
            content: Text('third'),
            actions: <Widget>[SizedBox.shrink()],
          ),
        );
        await tester.pumpAndSettle();

        hideCruxReloadPrompt(captured);
        await tester.pumpAndSettle();
        first.close();
        await tester.pumpAndSettle();

        expect(find.byKey(kCruxReloadPromptKey), findsNothing);
        expect(find.text('third'), findsOneWidget);
      },
    );
  });

  group('ownership', () {
    testWidgets('showCruxReloadPrompt says whether it raised the prompt', (
      tester,
    ) async {
      final calls = _Calls();
      final results = <bool>[];
      await tester.pumpWidget(
        _host(
          (context) => results.add(
            showCruxReloadPrompt(
              context,
              message: 'changed',
              reloadLabel: 'Reload',
              ignoreLabel: 'Ignore',
              onReload: () => calls.reload++,
              onIgnore: () => calls.ignore++,
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(results, <bool>[true, false]);
    });

    testWidgets('without a messenger it raises nothing', (tester) async {
      var result = true;
      await tester.pumpWidget(
        _host(
          (context) => result = showCruxReloadPrompt(
            context,
            message: 'changed',
            reloadLabel: 'Reload',
            ignoreLabel: 'Ignore',
            onReload: () {},
            onIgnore: () {},
          ),
          messenger: false,
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets('hideCruxReloadPromptOn hides from a held messenger', (
      tester,
    ) async {
      final calls = _Calls();
      late ScaffoldMessengerState messenger;
      await tester.pumpWidget(
        _host((context) {
          messenger = ScaffoldMessenger.of(context);
          _show(calls)(context);
        }),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.byKey(kCruxReloadPromptKey), findsOneWidget);

      hideCruxReloadPromptOn(messenger);
      await tester.pumpAndSettle();
      expect(find.byKey(kCruxReloadPromptKey), findsNothing);
      expect(calls.reload + calls.ignore, 0);
    });

    for (final screenReader in <bool>[false, true]) {
      testWidgets('hideCruxReloadPromptOn from a dispose is safe '
          '(screen reader: $screenReader)', (tester) async {
        // With accessible navigation the banner closes without animating,
        // which rebuilds the scaffolds at once: inside a dispose the tree is
        // locked and that threw.
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(accessibleNavigation: screenReader);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final calls = _Calls();
        final showHost = ValueNotifier<bool>(true);
        addTearDown(showHost.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  Builder(
                    builder: (context) => ElevatedButton(
                      onPressed: () => _show(calls)(context),
                      child: const Text('go'),
                    ),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: showHost,
                    builder: (_, shown, _) =>
                        shown ? const _HidesOnDispose() : const SizedBox(),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.tap(find.text('go'));
        await tester.pumpAndSettle();
        expect(find.byKey(kCruxReloadPromptKey), findsOneWidget);

        showHost.value = false;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(kCruxReloadPromptKey), findsNothing);
        expect(calls.reload + calls.ignore, 0);
      });
    }
  });
}
