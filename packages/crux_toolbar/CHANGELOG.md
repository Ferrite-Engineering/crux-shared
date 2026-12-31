## Unreleased

- `CruxToolbarOverflowMenu`'s button is a `CruxIconButton`; the phone bottom sheet's rows stay Material list tiles, marked phone-only for the Crux Desktop guard.

- **Changed: `CruxToolbarButton` draws `crux_ide_layout`'s `CruxIconButton`**
  in place of Material's `IconButton`, at the same `CruxToolbarMetrics` size
  and glyph size. A selected button is the icon button's toggled state (the
  secondary container as its face, the selected state on its node); the
  `toolbar.icon` and `toolbar.iconActive` chrome tokens still colour the
  glyph, and a disabled button's glyph is the disabled colour. The ring
  shows on keyboard focus only and never moves layout, and the cursor is the
  click cursor on Windows and Linux and the arrow on macOS. The split
  button's face and the run/stop button, which draw a `CruxToolbarButton`,
  follow. A test that found a toolbar button by `IconButton` finds it by
  `CruxIconButton`. `crux_toolbar` now depends on `crux_ide_layout` directly
  (it was already in its closure through `crux_theme`).

- **Fix: the overflow popup opens under its button inside a tab's navigator**
  (crux-shared#76). `CruxToolbarOverflowMenu` measured its position against
  the root overlay but laid the popup out in the nearest navigator's, so in a
  per-tab navigator it opened below the button by the height of the chrome
  above the tab. It now opens on the root navigator.

- **Fix: a held mouse button no longer opens a split button's menu**
  (crux-shared#65). Long press opens the sibling menu for a finger or a pen
  only. A mouse or trackpad press that is held, as over a remote display
  where the button-up arrives late, fires the faced variant on release.
  Right-click and the corner triangle still open the menu for the mouse.
- A split button's face now has an accessible name. It was announced as a bare
  "button" while enabled (and flagged as a nameless stop by the focus-walk
  harness); it now carries the same text its tooltip shows, enabled or
  disabled. `CruxToolbarButton(tooltipOnHoverOnly: true)` states that text as
  its semantics label. No public API change.

- **Export namespace narrowed by 1 symbol.** `cruxToolbarTooltip` left the barrel. No product build and no other package referenced them, so none was deprecated first; the declarations are unchanged and stay under `lib/src/`.

- The overflow button is the suite's "⋯" (`Icons.more_horiz`), never "⋮".

- The toolbar surface takes the theme's `toolbar.background` chrome token
  and an enabled button's resting glyph takes `toolbar.icon`, both read from
  `CruxChromeColors`; unset, they keep `surfaceContainerHigh` and the
  `IconButton`'s own colour. A disabled button keeps its disabled colour, and
  a toggled-on glyph still takes `toolbar.iconActive`.

- A toggled-on button's glyph takes the theme's `toolbar.iconActive` chrome
  token, read from `crux_theme`'s `CruxChromeColors`, and `primary` when the
  theme leaves it unset (as before). Depends on `crux_theme`.

## 0.1.0

- Initial extraction of the application toolbar from the four product
  toolbars into one shared, generic implementation.
- `CruxToolbar<A>` renders `[common] · divider · [specific]` with a stable
  auto-hiding overflow slot and an edge fade.
- `CruxToolbarMetrics` replaces four independent sets of magic numbers.
- `CruxToolbarSplitButton` — a Photoshop-style grouped tool button.
- `CruxRunStopButton` — a single morphing run/cancel control.
- Live-binding tooltips via `crux_keybindings.formatShortcutLabel`.
