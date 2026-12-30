// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_material/crux_material.dart';
import 'package:crux_theme/crux_theme.dart' show CruxChromeColors;
import 'package:crux_workspace/src/workspace.dart';

/// Fixed pane widths for a split the layout decides rather than the user,
/// for example a book-posture foldable whose hinge sets where the panes meet.
/// Widths are in reading order: [startWidth] is the first pane's.
@immutable
class CruxLockedPaneSplit {
  /// Creates a locked split.
  const CruxLockedPaneSplit({
    required this.startWidth,
    required this.gap,
    required this.endWidth,
  });

  /// Width of the first pane.
  final double startWidth;

  /// Width between the panes, in place of the divider.
  final double gap;

  /// Width of the second pane.
  final double endWidth;

  @override
  bool operator ==(Object other) =>
      other is CruxLockedPaneSplit &&
      other.startWidth == startWidth &&
      other.gap == gap &&
      other.endWidth == endWidth;

  @override
  int get hashCode => Object.hash(startWidth, gap, endWidth);
}

/// Returns the locked geometry for a row [totalWidth] wide, or null when the
/// user's divider applies.
typedef PaneSplitLockedLayout =
    CruxLockedPaneSplit? Function(double totalWidth);

/// Two panes side by side with a drag-resizable divider between them: the
/// default split layout of `PaneHost`, and usable on its own.
///
/// The divider is a 12 dp hit area around a 6 dp bar (keyed
/// `paneSplitterBar`; the hit area is keyed `paneSplitter`) with the
/// resize-column cursor. Dragging it moves width between the panes, neither
/// going below [minPaneWidth]; a row too narrow for two minimums splits
/// evenly. Double-clicking it restores the even split. In a right-to-left
/// [Directionality] the first pane is on the right and the divider still
/// follows the pointer.
///
/// [fraction] is the first pane's share of the usable width (the row less the
/// divider), null for an even split. [onFractionChanged] is called once when
/// a drag ends or is cancelled, with the new share, and with null on a
/// double-click; never on every frame of a drag. Without it the row keeps the
/// share in its own state.
///
/// The bar takes the theme's `splitter` chrome token at rest and
/// `splitter.hover` while hovered or dragged, falling back to
/// `outlineVariant` and `primary`. Under the platform's high-contrast
/// setting it is `outline` at rest and `primary` while active.
///
/// The divider is pointer-only, like the tables' column dividers: it is not
/// in the semantics tree and is not a Tab stop. The even split keeps both
/// panes usable without it.
///
/// Any number of [children] other than two is laid out as an even row.
class CruxResizablePaneRow extends StatefulWidget {
  /// Creates a resizable pane row.
  const CruxResizablePaneRow({
    required this.children,
    this.fraction,
    this.onFractionChanged,
    this.minPaneWidth = defaultMinPaneWidth,
    this.lockedLayout,
    super.key,
  });

  /// The narrowest a pane can be dragged, in logical pixels.
  static const double defaultMinPaneWidth = 240;

  /// Width of the divider's hit area.
  static const double hitWidth = 12;

  /// Width of the divider's visible bar.
  static const double barWidth = 6;

  /// The panes, in reading order.
  final List<Widget> children;

  /// The first pane's share of the usable width, or null for an even split.
  final double? fraction;

  /// Called with the new share when a drag ends, and with null when a
  /// double-click restores the even split.
  final ValueChanged<double?>? onFractionChanged;

  /// The narrowest a pane can be dragged.
  final double minPaneWidth;

  /// When it returns a [CruxLockedPaneSplit] for the current width, the panes
  /// take those widths, the bar is hidden, and the drag and the double-click
  /// do nothing. The panes are not remounted when it starts or stops
  /// returning one.
  final PaneSplitLockedLayout? lockedLayout;

  @override
  State<CruxResizablePaneRow> createState() => _CruxResizablePaneRowState();
}

class _CruxResizablePaneRowState extends State<CruxResizablePaneRow> {
  static const double _even = 0.5;

  late double _fraction = widget.fraction ?? _even;

  /// Pointer over the divider, or a drag in progress: the bar lights up.
  bool _hovered = false;
  bool _dragging = false;

  @override
  void didUpdateWidget(CruxResizablePaneRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new committed share from outside (a loaded workspace, a reset made
    // elsewhere) replaces the local one, except under a drag in progress.
    if (widget.fraction != oldWidget.fraction && !_dragging) {
      _fraction = widget.fraction ?? _even;
    }
  }

  void _endDrag() {
    if (!_dragging) return;
    setState(() => _dragging = false);
    if (_fraction != (widget.fraction ?? _even) &&
        Workspace.isValidSplitFraction(_fraction)) {
      widget.onFractionChanged?.call(_fraction);
    }
  }

  void _reset() {
    setState(() => _fraction = _even);
    widget.onFractionChanged?.call(null);
  }

  Color _barColor(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final active = _hovered || _dragging;
    if (MediaQuery.highContrastOf(context)) {
      return active ? colorScheme.primary : colorScheme.outline;
    }
    // The theme's `splitter` / `splitter.hover` chrome tokens when it sets
    // them, as the dock splitters read them; otherwise the Material defaults
    // the dock splitters fall back to.
    final chrome = CruxChromeColors.of(context);
    return active
        ? chrome?.splitterHover ?? colorScheme.primary
        : chrome?.splitter ?? colorScheme.outlineVariant;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.children.length != 2) {
      return Row(
        children: [
          for (final c in widget.children) Expanded(child: c),
        ],
      );
    }
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final barColor = _barColor(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final locked = widget.lockedLayout?.call(totalWidth);
        final dividerWidth = locked?.gap ?? CruxResizablePaneRow.hitWidth;
        final usable = (totalWidth - dividerWidth).clamp(0.0, double.infinity);
        final minFrac = usable > 0
            ? (widget.minPaneWidth / usable).clamp(0.0, _even)
            : 0.0;
        final maxFrac = 1.0 - minFrac;
        final clampedFrac = _fraction.clamp(minFrac, maxFrac);
        final startWidth = locked?.startWidth ?? usable * clampedFrac;
        final endWidth = locked?.endWidth ?? usable - startWidth;
        final draggable = locked == null;

        return Row(
          children: [
            SizedBox(width: startWidth, child: widget.children[0]),
            MouseRegion(
              cursor: draggable
                  ? SystemMouseCursors.resizeColumn
                  : MouseCursor.defer,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              // Pointer-only: no node, no Tab stop, and no unnamed scroll
              // actions from the drag recogniser.
              child: ExcludeSemantics(
                child: GestureDetector(
                  key: const ValueKey('paneSplitter'),
                  behavior: HitTestBehavior.opaque,
                  onDoubleTap: draggable ? _reset : null,
                  onHorizontalDragStart: draggable
                      ? (_) => setState(() => _dragging = true)
                      : null,
                  onHorizontalDragEnd: draggable ? (_) => _endDrag() : null,
                  onHorizontalDragCancel: draggable ? _endDrag : null,
                  onHorizontalDragUpdate: draggable
                      ? (details) {
                          if (usable <= 0) return;
                          // The first pane is on the right in RTL, so a
                          // drag to the left widens it.
                          final dx = rtl ? -details.delta.dx : details.delta.dx;
                          // Accumulate from state, not from the width this
                          // closure captured at the last build: several move
                          // events can arrive before the next frame rebuilds.
                          setState(() {
                            final current =
                                _fraction.clamp(minFrac, maxFrac) * usable;
                            final next = (current + dx) / usable;
                            _fraction = next.clamp(minFrac, maxFrac);
                          });
                        }
                      : null,
                  child: SizedBox(
                    width: dividerWidth,
                    child: Center(
                      child: Container(
                        key: const ValueKey('paneSplitterBar'),
                        width: draggable ? CruxResizablePaneRow.barWidth : 0,
                        color: barColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(width: endWidth, child: widget.children[1]),
          ],
        );
      },
    );
  }
}
