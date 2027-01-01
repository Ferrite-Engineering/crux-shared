# crux_ide_layout

The cross-suite **dockable IDE-layout shell** for the EDACrux suite. One
`CruxIdeLayout` widget renders the four-region (`left | center | right` over
`center / bottom`) `panes` `IdeLayout` for all four Crux
products.

Before this package each app hand-wrote a near-identical `*IdeLayout` wrapper:
build an `IdeController` from its `PanelLayoutState`, `ref.listen` the provider
to re-apply vis.ibility, feed `onPaneStateChanged` / `onSizeChanged` back into
the notifier, and wrap it all in a `PaneTheme`. This package lifts that
boilerplate into one implementation; each app keeps only a thin adapter from
its own `PanelLayoutState` to two small interfaces.

## How it works

`CruxIdeLayout` is **provider-agnostic**. The host watches its own panel state
and supplies:

- an [`IdePanelLayout`](lib/src/ide_panel_layout.dart) — read side: `leftVisible`
  / `leftSize` (and right/bottom), with sizes as `PaneSize?` so the app picks
  pixel vs. fraction units;
- an [`IdePanelLayoutSink`](lib/src/ide_panel_layout.dart) — write side: where
  drag-to-collapse / drag-to-resize gestures are persisted;
- the four region builders, optional per-region min sizes, an optional
  `centerMinSize`, and an optional `CruxIdeLayoutTheme`.

The resizers follow the active theme's `splitter` (at rest) and
`splitter.hover` (hovered, dragged or focused) chrome tokens, read from
`crux_theme`'s `CruxChromeColors`, and otherwise `outlineVariant` and
`primary`. A colour passed in `CruxIdeLayoutTheme` outranks the theme, so
leave those null unless the product means to opt out of the user's choice.

A resizer takes clicks and drags on its visible bar (`resizerThickness`, 6 px
by default) and nowhere else. `panes` hit-tests a resizer before the panes on
both sides of it, so a wider hit area would take clicks meant for the content
beside every divider; a layout that wants a larger grab target widens the bar.

On each rebuild the widget diffs the new visibility against what it last applied
and pushes only the deltas onto the controller, so a View-menu toggle, a
drag-to-collapse, and a device-class force-hide all converge through one path.

```dart
class _MyIdeLayout extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(panelLayoutProvider);
    final notifier = ref.read(panelLayoutProvider.notifier);
    return CruxIdeLayout(
      layout: _MyLayoutAdapter(state),     // implements IdePanelLayout
      sink: _MyLayoutSink(notifier),       // implements IdePanelLayoutSink
      leftBuilder: (ctx, _) => const HierarchyPane(),
      centerBuilder: (ctx, _) => const Canvas(),
      rightBuilder: (ctx, _) => const InspectorPane(),
      bottomBuilder: (ctx, _) => const DiagnosticsPane(),
    );
  }
}
```

## Per-app variation it absorbs

- **Pixels vs. fractions** — the adapter returns `PaneSize?`; consumers may
  return `PaneSize.pixel(...)` or `PaneSize.fraction(...)`.
- **Per-region min sizes** — passed as optional `leftMinSize` / `rightMinSize` /
  `bottomMinSize`.
- **Center floor** — `centerMinSize` re-declares the center pane with a minimum
  (WaveCrux pins 120dp).
- **Global vs. per-tab state** — the host decides what `panelLayoutProvider`
  scope the adapter reads; WaveCrux mounts one `CruxIdeLayout` per tab.
- **Device-class force-hide** — WaveCrux's adapter returns
  `preference && !isPhone`, keeping that policy in the app, not the shared
  widget.
- **No drag-resize persistence** — an app can leave the sink's
  size setters as no-ops.

## Toasts without a `BuildContext`

`CruxToasts.showInfo(message, {action, key})` and `CruxToasts.showError(...)`
raise the same desktop toast as `showCruxInfoSnack` / `showCruxErrorSnack` for
feedback that outlives its widget (a closed context menu, a background re-run
that fails after its panel unmounted). The host is a window whose root overlay
holds a `CruxIdeLayout` or has shown a context toast; with several windows the
most recently focused wins. With no host, or under a non-desktop theme, the
call returns false and does nothing (a debug build writes a line to stderr).

## Badges in menu rows

`CruxMenuItem(trailingBuilder: (context) => badge)` draws a widget, typically
a tier badge, at the row's trailing edge in both the "⋯" menu and the
right-click menu. The builder runs only while the menu is open, so a badge that
records an impression records it when shown. The item stays enabled; the badge
is not part of the label and its own semantics are read once after it.

## Keys while a tab dialog is open

`showCruxDialog(navigator: ...)` pushes on a tab's own navigator, inside the
screen's route, so `ModalRoute.of(context).isCurrent` stays true for a
window-level key handler while the dialog is up. Escape pressed to close the
dialog would also clear a selection or cancel a cursor. Every product's
window-level handler (a `HardwareKeyboard` handler, or a `Focus` around the
whole screen) that acts on bare keys returns early while
`cruxFocusIsInPushedRoute()` is true: focus is in a route above the first
page of its navigator (a dialog, a sheet, a popup menu) on any navigator.

`CruxFocusRegionScope` treats focus resting on a nested navigator's own node,
or on its first page's route scope, as lost (both announce nothing), and puts
it back unless a route is open above that page.

## Owned controls

The Crux Desktop controls are drawn by the suite on `crux_a11y`'s
`CruxPressable` (Space and Enter, hover, press, one semantics node, the click
cursor on Windows and Linux and the arrow on macOS) and `CruxFocusRing` (on
keyboard focus only, 2 px outside, never moving layout), in the colours of
`CruxControlStyle`:

| Control | Replaces | Notes |
|---|---|---|
| `CruxButton` | `FilledButton`, `OutlinedButton`, `TextButton` and their `.icon` constructors | `CruxButtonVariant.normal`, `primary`, `destructive`, `tertiary`; 28 px tall (24 px `dense`), at least 64 px wide; an optional 16 px leading `icon`; `foregroundColor` for the label and glyph on a coloured strip; `busy` puts a 16 px spinner in the glyph's place, ignores presses and gives the node the `busyLabel` value; `minTargetHeight` pads the hit area without growing the face. `CruxDialogAction` draws one, at least 72 px wide |
| `CruxIconButton` | `IconButton` | 28 x 28 with an 18 px glyph by default (an explicit `size` holds on a phone theme too); `toggled` for an on/off button (the secondary container as its face, the selected state on its node); the `tooltip` is its name; `showTooltip: false` draws no `Tooltip`, so the button needs no `Overlay` (a strip above the `Navigator`) and the tooltip text is its name alone. `CruxOverflowMenu`, `crux_toolbar`'s `CruxToolbarButton` and `crux_dock`'s action cluster draw one |
| `CruxSegmentedControl` | `SegmentedButton` | one Tab stop, arrows between segments |
| `CruxPopUpButton` | `DropdownButton`, `DropdownButtonFormField` | an owned menu with type-ahead |
| `CruxTextField`, `CruxTextFormField` | `TextField`, `TextFormField` | an owned frame and ring around Material's editing (IME, selection toolbar, undo, spell check, autofill kept): 28 px single line (24 px `dense`), 8 px text padding, a 1.5 px primary caret, the selection at 30 % primary; focus draws a primary border and the ring on any focus (the caret shows either way); `errorText` draws the error border and message; `helperText` a line under the frame, replaced by a non-empty error; optional `leading` and `trailing` inside the frame; `expands` fills a bounded box; `CruxTextFieldVariant.inline` drops the face, border, ring and padding and keeps its style's colour; `onFocusLost`, `onTapOutside`; the semantics node is the frame, so a 24 px tap-target check passes. `CruxTextFormField` adds validation, save and reset |
| `CruxCheckbox` | `Checkbox` | a 16 px box, `tristate` (a null value is mixed, Material's toggle order); one checkbox node with checked and mixed states. `CruxFormRow.checkbox` (`crux_settings_ui`) draws one |
| `CruxRadio<T>` | `Radio<T>` | a 16 px circle in a framework `RadioGroup<T>`, which holds the value: one Tab stop on the selected button, the arrows move the selection; one radio button node, checked, in a mutually exclusive group |
| `CruxLabelledRadio<T>` | `RadioListTile<T>` | a `CruxRadio` with a `title` and an optional `subtitle` after it (13 px and 12 px secondary, wrapping); a click anywhere on the row chooses the value (the chosen one does nothing); the radio is the only Tab stop and one radio node named by the title then the subtitle; `enabled: false` greys the text and skips the radio |
| `CruxChip` | `Chip`, `InputChip`, `ActionChip`, `FilterChip`, `ChoiceChip` | a 22 px face, 4 px radius, 12 px medium label; `CruxChip(...)` is a tag (no Tab stop; `onDeleted` adds a delete button that is one), `.action` a button, `.selectable` a button with its selected state and a leading check when selected; an interactive chip lays out in a 24 px target; `faceColor` and `foregroundColor` for a status tint |
| `CruxListRow` | `ListTile` | 24 px for one line, 40 px with a `subtitle`, each line ellipsized; `leading` (16 px glyph, 20 px slot), `trailing`, `selected` (the selected segment's fill), `onTap` (a Tab stop; Space and Enter), `enabled`, `padding`; one node per row, the ring drawn inside the row |

Under a theme without `CruxDesktopTokens` (the phone and tablet layouts) the
controls take touch sizes: `CruxButton` a 40 px face in a 48 px target,
`CruxIconButton`, `CruxCheckbox`, `CruxRadio` and `CruxLabelledRadio`'s radio
a 48 px target, `CruxTextField` a 40 px frame in a 48 px target, `CruxChip` a
32 px face (`kCruxChipTouchHeight`) with an interactive chip in a 48 px target
and the delete button in a 32 px square, and `CruxListRow` 48 px for one line
(`kCruxListRowTouchHeight`) and 64 px with a subtitle
(`kCruxListRowTouchTwoLineHeight`).

The ring is painted outside the control, so a parent that clips at its edge (a
`ClipRect`, a scroll view's edge) must leave 4 px of room, 5 px in high
contrast.

Tooltips stay Material's `Tooltip`, styled by `crux_theme`'s desktop theme;
there is no owned tooltip.

### Finding them in a test

A `CruxButton` with an icon (or a busy one) and a selected `CruxChip` draw
their label as one `Text.rich` run with a `WidgetSpan`, so `find.text(label)`
finds nothing. `package:crux_ide_layout/crux_ide_layout_testing.dart` exports
the finders every product's tests use instead: `findCruxButton(label, {icon})`,
`findCruxButtonWithVariant(variant)`,
`findCruxChip(label)`, `findCruxIconButton(tooltip)` and
`findCruxIconButtonWithIcon(icon)`. Import it from tests only; it depends on
`flutter_test`.

`CruxControlStyle.of(context)` gives the sizes (from `CruxDesktopTokens`) and
colours (from the `ColorScheme`) they all draw with, for a product drawing a
control of its own: the neutral face and its 6 % and 12 % overlays, the
border that lifts on hover, the accent and destructive faces that darken in
both brightnesses, the disabled half-alpha face and 38 % label.

## Dependencies

`flutter`, `panes`; `flutter_test` for the test finders only (`crux_a11y`
already brings it into every graph). No Riverpod dependency — the host drives
rebuilds.

## Exported on purpose

`tool/unused-exports.py` reports a symbol as *internal* when no other package and no product references it. These stay in the export namespace, for the reason given:

- **Named by an exported signature** (a host can receive or must name the type): `CruxFocusRegionScopeState` (in `CruxFocusRegionScope`).
- **Variant of the exported sealed `CruxMenuEntry`; a host's entry list and any switch over it need every variant**: `CruxMenuDivider`.
- **Intent a host binds when it rebinds the region keys instead of taking `kCruxRegionShortcuts`**: `CruxNextRegionIntent`, `CruxPreviousRegionIntent`.
- **Callback type named in an exported signature; a host passing a closure never writes it**: `CruxSearchRowBuilder`.
- **The default region-key map a host replaces or extends**: `kCruxRegionShortcuts`.
- **The style a product's own owned control draws with, so it matches the shared ones** (no product draws one yet): `CruxControlStyle`.
- **The owned controls the product sweeps move their Material buttons onto**: `CruxButton`, `CruxButtonVariant`, `CruxIconButton`.
- **The owned controls the product sweeps move their Material chips and list tiles onto**: `CruxChip`, `CruxListRow`, `kCruxChipHeight`, `kCruxChipTargetHeight`, `kCruxChipTouchHeight`, `kCruxListRowTouchHeight`, `kCruxListRowTouchTwoLineHeight`.
- **The labelled radio the product sweeps move their `RadioListTile`s and own labelled radios onto**: `CruxLabelledRadio`.
