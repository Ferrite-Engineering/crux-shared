// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:crux_a11y/crux_a11y.dart';
import 'package:crux_dock/crux_dock.dart';
import 'package:crux_dock/src/crux_dock_restore_bar.dart';
import 'package:crux_ide_layout/crux_ide_layout.dart' show CruxIconButton;
import 'package:crux_material/crux_material.dart';
import 'package:flutter_test/flutter_test.dart';

CruxDockEntry _entry(
  String id, {
  int badgeCount = 0,
  VoidCallback? onClose,
}) => CruxDockEntry(
  id: id,
  icon: Icons.table_chart_outlined,
  label: 'label-$id',
  badgeCount: badgeCount,
  onClose: onClose,
  builder: (_) => Text('content-$id'),
);

// WCAG 2.1 relative luminance: each sRGB channel C (0..1) linearised as
// C / 12.92 when C <= 0.03928, else ((C + 0.055) / 1.055)^2.4, weighted
// 0.2126 R + 0.7152 G + 0.0722 B; contrast ratio (L1 + 0.05) / (L2 + 0.05),
// L1 the lighter.
double _channel(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

Widget _host(Widget dock) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 800, height: 400, child: dock)),
);

void main() {
  group('CruxDock', () {
    testWidgets('renders the strip and only the active tab content', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          CruxDock(
            entries: [_entry('a'), _entry('b')],
            activeId: 'a',
            onSelect: (_) {},
          ),
        ),
      );
      expect(find.text('label-a'), findsOneWidget);
      expect(find.text('label-b'), findsOneWidget);
      expect(find.text('content-a'), findsOneWidget);
      // Inactive tabs are not kept alive — panel state lives in providers.
      expect(find.text('content-b'), findsNothing);
    });

    testWidgets('tapping a tab fires onSelect with its id', (tester) async {
      String? selected;
      await tester.pumpWidget(
        _host(
          CruxDock(
            entries: [_entry('a'), _entry('b')],
            activeId: 'a',
            onSelect: (id) => selected = id,
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('cruxDockTab-b')));
      expect(selected, 'b');
    });

    testWidgets('an unknown activeId falls back to the first entry without '
        'writing back', (tester) async {
      // A closed on-demand tab can leave a stale persisted id; the dock must
      // render the fallback and not demand host-side cleanup.
      var selectCalls = 0;
      await tester.pumpWidget(
        _host(
          CruxDock(
            entries: [_entry('a'), _entry('b')],
            activeId: 'gone',
            onSelect: (_) => selectCalls++,
          ),
        ),
      );
      expect(find.text('content-a'), findsOneWidget);
      expect(selectCalls, 0);
    });

    group('auto-hiding strip', () {
      testWidgets('one pinned entry renders as a titled header, not a tab', (
        tester,
      ) async {
        await tester.pumpWidget(
          _host(
            CruxDock(entries: [_entry('solo')], onSelect: (_) {}),
          ),
        );
        expect(find.text('label-solo'), findsOneWidget);
        expect(find.byKey(const ValueKey('cruxDockTab-solo')), findsNothing);
      });

      testWidgets('a second entry turns the header into a tab strip', (
        tester,
      ) async {
        await tester.pumpWidget(
          _host(
            CruxDock(
              entries: [
                _entry('solo'),
                _entry('diff', onClose: () {}),
              ],
              activeId: 'solo',
              onSelect: (_) {},
            ),
          ),
        );
        expect(find.byKey(const ValueKey('cruxDockTab-solo')), findsOneWidget);
        expect(find.byKey(const ValueKey('cruxDockTab-diff')), findsOneWidget);
      });

      testWidgets('a single CLOSABLE entry still renders as a tab', (
        tester,
      ) async {
        // Header mode is for the one-pinned-surface case; a lone on-demand
        // tab still needs its × visible.
        await tester.pumpWidget(
          _host(
            CruxDock(
              entries: [_entry('fsm', onClose: () {})],
              onSelect: (_) {},
            ),
          ),
        );
        expect(find.byKey(const ValueKey('cruxDockTab-fsm')), findsOneWidget);
      });
    });

    group('close affordance', () {
      testWidgets('closable entries render an × that fires onClose', (
        tester,
      ) async {
        var closed = false;
        await tester.pumpWidget(
          _host(
            CruxDock(
              entries: [
                _entry('a'),
                _entry('fsm', onClose: () => closed = true),
              ],
              activeId: 'fsm',
              onSelect: (_) {},
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey('cruxDockClose-fsm')));
        expect(closed, isTrue);
      });

      testWidgets('pinned entries render no ×', (tester) async {
        await tester.pumpWidget(
          _host(
            CruxDock(
              entries: [_entry('a'), _entry('b')],
              activeId: 'a',
              onSelect: (_) {},
            ),
          ),
        );
        expect(find.byKey(const ValueKey('cruxDockClose-a')), findsNothing);
        expect(find.byKey(const ValueKey('cruxDockClose-b')), findsNothing);
      });
    });

    group('badges', () {
      testWidgets('a non-zero badgeCount renders a count badge', (
        tester,
      ) async {
        await tester.pumpWidget(
          _host(
            CruxDock(
              entries: [_entry('a', badgeCount: 42), _entry('b')],
              activeId: 'a',
              onSelect: (_) {},
            ),
          ),
        );
        expect(find.text('42'), findsOneWidget);
      });

      testWidgets('a tab is one named button with its selected state and its '
          'count; its close button is a separate named button', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          _host(
            CruxDock(
              entries: [
                _entry('a', badgeCount: 3, onClose: () {}),
                _entry('b'),
              ],
              activeId: 'a',
              onSelect: (_) {},
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byKey(const ValueKey('cruxDockTab-a'))),
          isSemantics(
            label: 'label-a',
            value: '3',
            isButton: true,
            isSelected: true,
            hasTapAction: true,
          ),
        );
        expect(
          tester.getSemantics(find.byKey(const ValueKey('cruxDockTab-b'))),
          isSemantics(
            label: 'label-b',
            isButton: true,
            isSelected: false,
          ),
        );
        expect(
          tester.getSemantics(find.byKey(const ValueKey('cruxDockClose-a'))),
          isSemantics(label: 'label-a', isButton: true),
        );
        // The visible label is not a second node.
        expect(find.semantics.byLabel('label-b'), findsOne);
        handle.dispose();
      });

      testWidgets('zero is suppressed', (tester) async {
        await tester.pumpWidget(
          _host(
            CruxDock(
              entries: [_entry('a'), _entry('b')],
              activeId: 'a',
              onSelect: (_) {},
            ),
          ),
        );
        expect(find.byType(Badge), findsNothing);
      });
    });

    group('action cluster', () {
      testWidgets('collapse fires onCollapse', (tester) async {
        var collapsed = false;
        await tester.pumpWidget(
          _host(
            CruxDock(
              entries: [_entry('a')],
              onSelect: (_) {},
              onCollapse: () => collapsed = true,
              collapseTooltip: 'Collapse',
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey('cruxDockCollapse')));
        expect(collapsed, isTrue);
      });

      testWidgets('maximize toggles glyph with isMaximized', (tester) async {
        var maximized = false;
        Widget build() => _host(
          CruxDock(
            entries: [_entry('a')],
            onSelect: (_) {},
            onMaximize: () => maximized = !maximized,
            isMaximized: maximized,
            maximizeTooltip: 'Maximize',
            restoreTooltip: 'Restore',
          ),
        );
        await tester.pumpWidget(build());
        expect(find.byIcon(Icons.open_in_full), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('cruxDockMaximize')));
        await tester.pumpWidget(build());
        expect(find.byIcon(Icons.close_fullscreen), findsOneWidget);
      });

      testWidgets('omits buttons whose callbacks are absent', (tester) async {
        await tester.pumpWidget(
          _host(CruxDock(entries: [_entry('a')], onSelect: (_) {})),
        );
        expect(find.byKey(const ValueKey('cruxDockCollapse')), findsNothing);
        expect(find.byKey(const ValueKey('cruxDockMaximize')), findsNothing);
        expect(find.byKey(const ValueKey('cruxDockPopOut')), findsNothing);
      });
    });

    group('entry actions', () {
      testWidgets("renders only the ACTIVE entry's actions in the cluster", (
        tester,
      ) async {
        Widget build(String activeId) => _host(
          CruxDock(
            entries: [
              CruxDockEntry(
                id: 'stage',
                icon: Icons.dashboard_customize_outlined,
                label: 'Stage',
                actions: const [Icon(Icons.add, key: Key('stage-add'))],
                builder: (_) => const Text('stage-content'),
              ),
              _entry('b'),
            ],
            activeId: activeId,
            onSelect: (_) {},
          ),
        );
        await tester.pumpWidget(build('stage'));
        expect(find.byKey(const Key('stage-add')), findsOneWidget);
        // Another tab activates → the view-specific action disappears.
        await tester.pumpWidget(build('b'));
        expect(find.byKey(const Key('stage-add')), findsNothing);
      });
    });

    group('pop-out', () {
      testWidgets('disabled config renders an inert button with tooltip', (
        tester,
      ) async {
        // The rendered-but-disabled contract: the affordance must exist and
        // explain itself before Flutter multi-window reaches stable.
        await tester.pumpWidget(
          _host(
            CruxDock(
              entries: [_entry('a')],
              onSelect: (_) {},
              popOut: const CruxDockPopOut(
                enabled: false,
                tooltip: 'Available when multi-window reaches stable',
              ),
            ),
          ),
        );
        final button = tester.widget<CruxIconButton>(
          find.descendant(
            of: find.byKey(const ValueKey('cruxDockPopOut')),
            matching: find.byType(CruxIconButton),
          ),
        );
        expect(button.onPressed, isNull);
        expect(button.tooltip, 'Available when multi-window reaches stable');
      });

      testWidgets('enabled config pops out the ACTIVE tab id', (tester) async {
        String? popped;
        await tester.pumpWidget(
          _host(
            CruxDock(
              entries: [_entry('a'), _entry('b')],
              activeId: 'b',
              onSelect: (_) {},
              popOut: CruxDockPopOut(
                enabled: true,
                tooltip: 'Pop out',
                onPopOut: (id) => popped = id,
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey('cruxDockPopOut')));
        expect(popped, 'b');
      });
    });

    group('auto-reveal', () {
      Widget build({
        required List<CruxDockEntry> entries,
        required ValueChanged<String> onAutoReveal,
      }) => _host(
        CruxDock(
          entries: entries,
          activeId: 'a',
          onSelect: (_) {},
          onAutoReveal: onAutoReveal,
        ),
      );

      testWidgets('fires post-frame when a new closable entry appears', (
        tester,
      ) async {
        final revealed = <String>[];
        await tester.pumpWidget(
          build(entries: [_entry('a')], onAutoReveal: revealed.add),
        );
        expect(revealed, isEmpty);

        await tester.pumpWidget(
          build(
            entries: [
              _entry('a'),
              _entry('fsm', onClose: () {}),
            ],
            onAutoReveal: revealed.add,
          ),
        );
        await tester.pump();
        expect(revealed, ['fsm']);
      });

      testWidgets('never fires for the initial entry set', (tester) async {
        // Restoring a session that already has an FSM tab must not steal the
        // user's persisted active tab.
        final revealed = <String>[];
        await tester.pumpWidget(
          build(
            entries: [
              _entry('a'),
              _entry('fsm', onClose: () {}),
            ],
            onAutoReveal: revealed.add,
          ),
        );
        await tester.pump();
        expect(revealed, isEmpty);
      });

      testWidgets('never fires for a new PINNED entry', (tester) async {
        final revealed = <String>[];
        await tester.pumpWidget(
          build(entries: [_entry('a')], onAutoReveal: revealed.add),
        );
        await tester.pumpWidget(
          build(
            entries: [_entry('a'), _entry('b')],
            onAutoReveal: revealed.add,
          ),
        );
        await tester.pump();
        expect(revealed, isEmpty);
      });

      testWidgets('a re-appearing closable entry reveals again', (
        tester,
      ) async {
        // Close FSM, run the analysis again → it should re-reveal.
        final revealed = <String>[];
        await tester.pumpWidget(
          build(
            entries: [
              _entry('a'),
              _entry('fsm', onClose: () {}),
            ],
            onAutoReveal: revealed.add,
          ),
        );
        await tester.pumpWidget(
          build(entries: [_entry('a')], onAutoReveal: revealed.add),
        );
        await tester.pumpWidget(
          build(
            entries: [
              _entry('a'),
              _entry('fsm', onClose: () {}),
            ],
            onAutoReveal: revealed.add,
          ),
        );
        await tester.pump();
        expect(revealed, ['fsm']);
      });
    });

    testWidgets('strip overflows by scrolling, actions stay pinned', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 400,
              child: CruxDock(
                entries: [for (var i = 0; i < 12; i++) _entry('t$i')],
                activeId: 't0',
                onSelect: (_) {},
                onCollapse: () {},
                collapseTooltip: 'Collapse',
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      // The collapse button remains visible despite 12 tabs at 300px.
      expect(find.byKey(const ValueKey('cruxDockCollapse')), findsOneWidget);
    });

    group('drag between docks', () {
      Widget twoDocks({
        required void Function(String, String) onMovedIntoRight,
      }) => MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: CruxDock(
                  dockId: 'bottom',
                  entries: [
                    _entry('a'),
                    CruxDockEntry(
                      id: 'fsm',
                      icon: Icons.account_tree_outlined,
                      label: 'FSM',
                      movable: true,
                      onClose: () {},
                      builder: (_) => const Text('content-fsm'),
                    ),
                  ],
                  activeId: 'fsm',
                  onSelect: (_) {},
                  onTabMovedIn: (_, _) {},
                ),
              ),
              Expanded(
                child: CruxDock(
                  dockId: 'right',
                  entries: [_entry('b')],
                  onSelect: (_) {},
                  onTabMovedIn: onMovedIntoRight,
                ),
              ),
            ],
          ),
        ),
      );

      testWidgets('dropping a movable tab on another dock re-homes it', (
        tester,
      ) async {
        (String, String)? moved;
        await tester.pumpWidget(
          twoDocks(onMovedIntoRight: (id, from) => moved = (id, from)),
        );

        final from = tester.getCenter(
          find.byKey(const ValueKey('cruxDockTab-fsm')),
        );
        // The second dock has one pinned entry → header mode; drop on its
        // strip (the header row hosts the DragTarget too).
        final to = tester.getCenter(find.text('label-b'));
        final gesture = await tester.startGesture(from);
        await tester.pump(const Duration(milliseconds: 600));
        await gesture.moveTo(to);
        await tester.pump();
        await gesture.up();
        await tester.pump();

        expect(moved, ('fsm', 'bottom'));
      });

      testWidgets('a drop back onto the source dock is rejected', (
        tester,
      ) async {
        (String, String)? moved;
        await tester.pumpWidget(
          twoDocks(onMovedIntoRight: (id, from) => moved = (id, from)),
        );
        final from = tester.getCenter(
          find.byKey(const ValueKey('cruxDockTab-fsm')),
        );
        final gesture = await tester.startGesture(from);
        await tester.pump(const Duration(milliseconds: 600));
        // Drop on the SAME dock's strip (over the pinned neighbour tab).
        await gesture.moveTo(
          tester.getCenter(find.byKey(const ValueKey('cruxDockTab-a'))),
        );
        await tester.pump();
        await gesture.up();
        await tester.pump();
        expect(moved, isNull);
      });

      // Under high contrast the drop cue must not sit the labels on a fill
      // the high-contrast scheme turns the other way. The oracle is WCAG 2.1
      // (relative luminance and contrast ratio as its definitions give them;
      // 7:1 is success criterion 1.4.6, 3:1 is 1.4.11), and the comparison
      // is the build WaveCrux and NetCrux used before: the standard seed
      // scheme, whose primary container the strip took on hover.
      for (final brightness in Brightness.values) {
        testWidgets('under high contrast (${brightness.name}) the drop cue '
            'keeps the labels on the strip fill and outlines the strip', (
          tester,
        ) async {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(highContrast: true);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
          final dark = brightness == Brightness.dark;
          const seed = Color(0xFF4CAF50);
          // The maximum-contrast scheme with crux_theme's opaque outline, as
          // cruxHighContrastColorScheme builds it (crux_dock does not depend
          // on crux_theme).
          final scheme =
              ColorScheme.fromSeed(
                seedColor: seed,
                brightness: brightness,
                contrastLevel: 1,
              ).copyWith(
                outline: dark
                    ? const Color(0xFFFFFFFF)
                    : const Color(0xFF000000),
              );
          final before = ColorScheme.fromSeed(
            seedColor: seed,
            brightness: brightness,
          );
          final app = twoDocks(onMovedIntoRight: (_, _) {}) as MaterialApp;
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(colorScheme: scheme),
              highContrastTheme: ThemeData(colorScheme: scheme),
              highContrastDarkTheme: ThemeData(colorScheme: scheme),
              darkTheme: ThemeData(colorScheme: scheme),
              home: app.home,
            ),
          );

          final gesture = await tester.startGesture(
            tester.getCenter(find.byKey(const ValueKey('cruxDockTab-fsm'))),
          );
          await tester.pump(const Duration(milliseconds: 600));
          await gesture.moveTo(tester.getCenter(find.text('label-b')));
          await tester.pump();

          final strip = tester.widget<DecoratedBox>(
            find
                .descendant(
                  of: find.byType(DragTarget<CruxDockDragData>).at(1),
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          final decoration = strip.decoration as BoxDecoration;
          final fill = decoration.color!;
          expect(fill, scheme.surfaceContainerHigh);
          expect(
            decoration.border,
            Border.all(color: scheme.outline, width: 2),
          );
          expect(
            _contrast(scheme.outline, fill),
            greaterThanOrEqualTo(3),
            reason: 'the cue is a component boundary',
          );
          for (final (label, now, old) in [
            ('onSurface', scheme.onSurface, before.onSurface),
            (
              'onSurfaceVariant',
              scheme.onSurfaceVariant,
              before.onSurfaceVariant,
            ),
          ]) {
            final ratio = _contrast(now, fill);
            expect(ratio, greaterThanOrEqualTo(7), reason: label);
            expect(
              ratio,
              greaterThanOrEqualTo(_contrast(old, before.primaryContainer)),
              reason: '$label against the earlier hover fill',
            );
          }
          await gesture.up();
          await tester.pump();
        });
      }

      testWidgets('non-movable tabs do not drag', (tester) async {
        await tester.pumpWidget(
          twoDocks(onMovedIntoRight: (_, _) {}),
        );
        expect(
          find.ancestor(
            of: find.byKey(const ValueKey('cruxDockTab-a')),
            matching: find.byType(Draggable<CruxDockDragData>),
          ),
          findsNothing,
        );
        expect(
          find.ancestor(
            of: find.byKey(const ValueKey('cruxDockTab-fsm')),
            matching: find.byType(Draggable<CruxDockDragData>),
          ),
          findsOneWidget,
        );
      });
    });

    group('narrow-strip resilience', () {
      // The action cluster used to take its natural width unconditionally, so
      // a dock dragged narrower than the cluster overflowed the strip Row
      // (RenderFlex overflow during splitter resizes). The cluster is now
      // capped and scrolls, shedding the active tab's view actions from the
      // left while the standard actions stay pinned at the right edge.
      Widget narrowHost(double width, {required VoidCallback onCollapse}) {
        final actionsEntry = CruxDockEntry(
          id: 'a',
          icon: Icons.table_chart_outlined,
          label: 'label-a',
          builder: (_) => const Text('content-a'),
          actions: [
            for (var i = 0; i < 8; i++)
              IconButton(
                key: ValueKey('busy-action-$i'),
                icon: const Icon(Icons.circle, size: kCruxDockIconSize),
                onPressed: () {},
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 28,
                  height: 28,
                ),
              ),
          ],
        );
        return MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: width,
              height: 400,
              child: CruxDock(
                entries: [actionsEntry, _entry('b')],
                activeId: 'a',
                onSelect: (_) {},
                onCollapse: onCollapse,
                onMaximize: () {},
              ),
            ),
          ),
        );
      }

      testWidgets('a strip narrower than the action cluster does not '
          'overflow', (tester) async {
        await tester.pumpWidget(narrowHost(200, onCollapse: () {}));
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(narrowHost(90, onCollapse: () {}));
        expect(tester.takeException(), isNull);
      });

      testWidgets('the standard actions stay tappable at the right edge '
          'while narrow', (tester) async {
        var collapsed = 0;
        await tester.pumpWidget(narrowHost(90, onCollapse: () => collapsed++));
        // reverse: true anchors the cluster's tail — collapse (the escape
        // hatch) must be on screen and hittable without scrolling.
        await tester.tap(find.byKey(const ValueKey('cruxDockCollapse')));
        expect(collapsed, 1);
        expect(tester.takeException(), isNull);
      });

      testWidgets('shed view actions scroll back into reach', (tester) async {
        await tester.pumpWidget(narrowHost(120, onCollapse: () {}));
        // The leading view action is shed off the cluster's left edge…
        final firstAction = find.byKey(const ValueKey('busy-action-0'));
        expect(firstAction.hitTestable(), findsNothing);
        // …but a drag on the cluster's scroll view brings it back.
        final clusterScroll = find.byWidgetPredicate(
          (w) => w is SingleChildScrollView && w.reverse,
        );
        expect(clusterScroll, findsOneWidget);
        await tester.drag(clusterScroll, const Offset(600, 0));
        await tester.pumpAndSettle();
        expect(firstAction.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a wide strip still gives the cluster its natural width '
          '(no scrolling, tabs keep the rest)', (tester) async {
        await tester.pumpWidget(narrowHost(800, onCollapse: () {}));
        expect(
          find.byKey(const ValueKey('busy-action-0')).hitTestable(),
          findsOneWidget,
        );
        expect(find.text('label-a'), findsOneWidget);
        expect(find.text('label-b'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });

    group('content floor (squeeze protection)', () {
      // The pane open/close animation sweeps the region size through zero,
      // and resting pane minimums can sit below a panel's natural minimum.
      // Below the floor the dock lays content out AT the floor and clips —
      // so a panel with fixed-height children can never transiently
      // RenderFlex-overflow during an open/close.
      Widget strictPanel() => Column(
        children: [
          const SizedBox(height: 100, child: Placeholder()),
          const Divider(height: 1),
          Expanded(child: Container(color: const Color(0xFF224422))),
        ],
      );

      testWidgets('content squeezed below the floor clips instead of '
          'overflowing', (tester) async {
        for (final height in [80.0, 48.0, 40.0]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 400,
                    height: height,
                    child: CruxDock(
                      entries: [
                        CruxDockEntry(
                          id: 'strict',
                          icon: Icons.table_chart_outlined,
                          label: 'Strict',
                          builder: (_) => strictPanel(),
                        ),
                      ],
                      activeId: 'strict',
                      onSelect: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(
            tester.takeException(),
            isNull,
            reason: 'overflow at dock height $height',
          );
        }
      });

      testWidgets('a roomy dock lays content out at its real size', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 400,
                child: CruxDock(
                  entries: [
                    CruxDockEntry(
                      id: 'strict',
                      icon: Icons.table_chart_outlined,
                      label: 'Strict',
                      builder: (_) => strictPanel(),
                    ),
                  ],
                  activeId: 'strict',
                  onSelect: (_) {},
                ),
              ),
            ),
          ),
        );
        // Content region = 400 - 32 strip; the Expanded body fills the rest.
        final size = tester.getSize(find.byType(Placeholder));
        expect(size.height, 100);
        expect(tester.takeException(), isNull);
      });
    });

    group('collapse direction + restore bar', () {
      testWidgets('the hide glyph points into the collapse edge', (
        tester,
      ) async {
        for (final (direction, icon) in [
          (CruxDockCollapseDirection.down, Icons.keyboard_double_arrow_down),
          (CruxDockCollapseDirection.left, Icons.keyboard_double_arrow_left),
          (
            CruxDockCollapseDirection.right,
            Icons.keyboard_double_arrow_right,
          ),
        ]) {
          await tester.pumpWidget(
            _host(
              CruxDock(
                entries: [_entry('a')],
                onSelect: (_) {},
                onCollapse: () {},
                collapseTooltip: 'Hide',
                collapseDirection: direction,
              ),
            ),
          );
          expect(
            find.byIcon(icon),
            findsOneWidget,
            reason: 'glyph for $direction',
          );
        }
      });

      testWidgets('a restore bar lists the collapsed tabs and a tap '
          'restores that tab', (tester) async {
        String? restored;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CruxDockRestoreBar(
                edge: CruxDockCollapseDirection.right,
                entries: [
                  CruxDockRestoreEntry(
                    id: 'values',
                    icon: Icons.data_array,
                    label: 'Values',
                    onRestore: () => restored = 'values',
                  ),
                  CruxDockRestoreEntry(
                    id: 'crossProbe',
                    icon: Icons.sensors_outlined,
                    label: 'Cross-Probe',
                    onRestore: () => restored = 'crossProbe',
                  ),
                ],
              ),
            ),
          ),
        );
        expect(
          find.byKey(const ValueKey('cruxDockRestore-values')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('cruxDockRestore-crossProbe')),
        );
        expect(restored, 'crossProbe');
        // Vertical bar for a side edge.
        final size = tester.getSize(find.byType(CruxDockRestoreBar));
        expect(size.width, kCruxDockRestoreBarThickness);
      });
    });

    testWidgets('renders under a dark theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: CruxDock(
              entries: [
                _entry('a'),
                _entry('b', onClose: () {}),
              ],
              activeId: 'a',
              onSelect: (_) {},
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('label-a'), findsOneWidget);
    });
  });

  testWidgets('an empty panel describes the dock without renaming it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        CruxDock(
          semanticsLabel: 'Details dock',
          entries: [
            CruxDockEntry(
              id: 'details',
              icon: Icons.info_outline,
              label: 'Details',
              builder: (_) => const CruxRegionHint(
                hint: 'Select a test to inspect.',
                child: Text('Select a test to inspect.'),
              ),
            ),
          ],
          onSelect: (_) {},
        ),
      ),
    );
    await tester.pump();

    final data = tester
        .getSemantics(find.bySemanticsLabel(RegExp('^Details dock')))
        .getSemanticsData();
    expect(data.label, startsWith('Details dock'));
    expect(data.hint, 'Select a test to inspect.');
    expect(data.tooltip, 'Select a test to inspect.');
    handle.dispose();
  });

  group('CruxDock split', () {
    /// A dock whose active and split ids are held here, as a host would.
    Widget splitHost({
      required List<CruxDockEntry> entries,
      required ValueNotifier<String> active,
      required ValueNotifier<String?> split,
      double width = 800,
    }) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: width,
          height: 400,
          child: ValueListenableBuilder<String>(
            valueListenable: active,
            builder: (_, activeId, _) => ValueListenableBuilder<String?>(
              valueListenable: split,
              builder: (_, splitId, _) => CruxDock(
                entries: entries,
                activeId: activeId,
                onSelect: (id) => active.value = id,
                splitId: splitId,
                onSplitChanged: (id) => split.value = id,
                splitTooltip: 'Split',
                unsplitTooltip: 'Close split',
              ),
            ),
          ),
        ),
      ),
    );

    testWidgets('the split button keeps the active tab on the right and '
        'shows the next tab beside it', (tester) async {
      final active = ValueNotifier<String>('t');
      final split = ValueNotifier<String?>(null);
      addTearDown(active.dispose);
      addTearDown(split.dispose);
      await tester.pumpWidget(
        splitHost(
          entries: [_entry('t'), _entry('s')],
          active: active,
          split: split,
        ),
      );
      expect(find.text('content-s'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('cruxDockSplit')));
      await tester.pumpAndSettle();
      expect(split.value, 't');
      expect(active.value, 's');
      expect(find.text('content-t'), findsOneWidget);
      expect(find.text('content-s'), findsOneWidget);
      // The active tab on the left, the split tab on the right.
      expect(
        tester.getCenter(find.text('content-s')).dx,
        lessThan(tester.getCenter(find.text('content-t')).dx),
      );
      expect(find.byTooltip('Close split'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cruxDockSplit')));
      await tester.pumpAndSettle();
      expect(split.value, isNull);
      expect(find.text('content-t'), findsNothing);
      expect(find.text('content-s'), findsOneWidget);
    });

    testWidgets("choosing the right pane's tab swaps the panes", (
      tester,
    ) async {
      final active = ValueNotifier<String>('s');
      final split = ValueNotifier<String?>('t');
      addTearDown(active.dispose);
      addTearDown(split.dispose);
      await tester.pumpWidget(
        splitHost(
          entries: [_entry('t'), _entry('s'), _entry('f')],
          active: active,
          split: split,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('cruxDockTab-t')));
      await tester.pumpAndSettle();
      expect(active.value, 't');
      expect(split.value, 's');
      expect(find.text('content-t'), findsOneWidget);
      expect(find.text('content-s'), findsOneWidget);

      // Another tab replaces the left pane only.
      await tester.tap(find.byKey(const ValueKey('cruxDockTab-f')));
      await tester.pumpAndSettle();
      expect(split.value, 's');
      expect(find.text('content-f'), findsOneWidget);
      expect(find.text('content-s'), findsOneWidget);
      expect(find.text('content-t'), findsNothing);
    });

    testWidgets('both shown tabs read as selected', (tester) async {
      final handle = tester.ensureSemantics();
      final active = ValueNotifier<String>('s');
      final split = ValueNotifier<String?>('t');
      addTearDown(active.dispose);
      addTearDown(split.dispose);
      await tester.pumpWidget(
        splitHost(
          entries: [_entry('t'), _entry('s'), _entry('f')],
          active: active,
          split: split,
        ),
      );
      for (final id in ['t', 's']) {
        expect(
          tester.getSemantics(find.byKey(ValueKey('cruxDockTab-$id'))),
          isSemantics(isSelected: true),
          reason: id,
        );
      }
      expect(
        tester.getSemantics(find.byKey(const ValueKey('cruxDockTab-f'))),
        isSemantics(isSelected: false),
      );
      handle.dispose();
    });

    testWidgets('a narrow dock shows the active tab alone, and the split '
        'returns when it widens', (tester) async {
      final active = ValueNotifier<String>('s');
      final split = ValueNotifier<String?>('t');
      addTearDown(active.dispose);
      addTearDown(split.dispose);
      await tester.pumpWidget(
        splitHost(
          entries: [_entry('t'), _entry('s')],
          active: active,
          split: split,
          width: 500,
        ),
      );
      expect(find.text('content-s'), findsOneWidget);
      expect(find.text('content-t'), findsNothing);

      await tester.pumpWidget(
        splitHost(
          entries: [_entry('t'), _entry('s')],
          active: active,
          split: split,
        ),
      );
      expect(find.text('content-s'), findsOneWidget);
      expect(find.text('content-t'), findsOneWidget);
    });

    testWidgets('a split tab that is gone leaves the active tab alone', (
      tester,
    ) async {
      final active = ValueNotifier<String>('s');
      final split = ValueNotifier<String?>('gone');
      addTearDown(active.dispose);
      addTearDown(split.dispose);
      await tester.pumpWidget(
        splitHost(
          entries: [_entry('t'), _entry('s')],
          active: active,
          split: split,
        ),
      );
      expect(find.text('content-s'), findsOneWidget);
      expect(find.text('content-t'), findsNothing);
      expect(find.byTooltip('Split'), findsOneWidget);
    });

    testWidgets('the divider resizes the panes within bounds', (tester) async {
      final active = ValueNotifier<String>('s');
      final split = ValueNotifier<String?>('t');
      addTearDown(active.dispose);
      addTearDown(split.dispose);
      await tester.pumpWidget(
        splitHost(
          entries: [_entry('t'), _entry('s')],
          active: active,
          split: split,
        ),
      );
      final divider = find.byKey(const ValueKey('cruxDockSplitDivider'));
      final before = tester.getCenter(divider).dx;
      expect(before, closeTo(400, 4));
      await tester.drag(divider, const Offset(-150, 0));
      await tester.pumpAndSettle();
      // The drag's start slop is not applied to the panes.
      expect(tester.getCenter(divider).dx, inInclusiveRange(240, 290));
      // Clamped: a pane is never dragged below a fifth of the dock.
      await tester.drag(divider, const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(tester.getCenter(divider).dx, closeTo(160, 4));
    });

    testWidgets('no split button without onSplitChanged, and a one-tab dock '
        'cannot split', (tester) async {
      await tester.pumpWidget(
        _host(
          CruxDock(
            entries: [_entry('a'), _entry('b')],
            activeId: 'a',
            onSelect: (_) {},
          ),
        ),
      );
      expect(find.byKey(const ValueKey('cruxDockSplit')), findsNothing);

      final active = ValueNotifier<String>('t');
      final split = ValueNotifier<String?>(null);
      addTearDown(active.dispose);
      addTearDown(split.dispose);
      await tester.pumpWidget(
        splitHost(entries: [_entry('t')], active: active, split: split),
      );
      final button = tester.widget<CruxIconButton>(
        find.descendant(
          of: find.byKey(const ValueKey('cruxDockSplit')),
          matching: find.byType(CruxIconButton),
        ),
      );
      expect(button.onPressed, isNull);
    });
  });

  group('the action cluster draws owned icon buttons', () {
    // Each button is a CruxIconButton named by its tooltip: the product's
    // string when passed, the English default otherwise, never nameless.
    testWidgets('28 px buttons with a 16 px glyph, named by their tooltips', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          CruxDock(
            entries: [_entry('a'), _entry('b')],
            activeId: 'a',
            onSelect: (_) {},
            onSplitChanged: (_) {},
            splitTooltip: 'Split-L10N',
            onMaximize: () {},
            maximizeTooltip: 'Maximize-L10N',
            popOut: const CruxDockPopOut(enabled: false, tooltip: 'Pop-L10N'),
            onCollapse: () {},
            collapseTooltip: 'Hide-L10N',
          ),
        ),
      );
      expect(find.byType(IconButton), findsNothing);
      for (final (key, name) in [
        ('cruxDockSplit', 'Split-L10N'),
        ('cruxDockMaximize', 'Maximize-L10N'),
        ('cruxDockPopOut', 'Pop-L10N'),
        ('cruxDockCollapse', 'Hide-L10N'),
      ]) {
        final button = find.byKey(ValueKey(key));
        expect(
          find.descendant(of: button, matching: find.byType(CruxIconButton)),
          findsOneWidget,
          reason: key,
        );
        expect(tester.getSize(button), const Size(28, 28), reason: key);
        expect(
          tester.getSize(
            find.descendant(of: button, matching: find.byType(Icon)),
          ),
          const Size.square(kCruxDockIconSize),
          reason: key,
        );
        expect(find.bySemanticsLabel(name), findsOneWidget, reason: key);
      }
      handle.dispose();
    });

    testWidgets('an omitted tooltip falls back to the English name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          CruxDock(
            entries: [_entry('a'), _entry('b')],
            activeId: 'a',
            onSelect: (_) {},
            onSplitChanged: (_) {},
            onMaximize: () {},
            onCollapse: () {},
          ),
        ),
      );
      for (final name in [
        kCruxDockSplitTooltipEn,
        kCruxDockMaximizeTooltipEn,
        kCruxDockCollapseTooltipEn,
      ]) {
        expect(find.bySemanticsLabel(name), findsOneWidget, reason: name);
      }
      handle.dispose();
    });
  });
}
