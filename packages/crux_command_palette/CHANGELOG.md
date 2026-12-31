# Changelog

## Unreleased

- The palette's search field is a `CruxTextField` (framed, with the search glyph inside), in place of a borderless Material `TextField`.

- Under high contrast the highlighted row keeps the palette's fill and text
  colours and is marked by a 2 px outline. The high-contrast scheme's primary
  container at 60 % over the palette landed mid-tone, where neither text
  colour reached 7:1.

- **Export namespace narrowed by 1 symbol.** `defaultShortcutActivatorLabel` left the barrel. No product build and no other package referenced them, so none was deprecated first; the declarations are unchanged and stay under `lib/src/`.

- **Fix: closing the palette returns keyboard focus.** The palette opens
  through `showCruxDialog`, which now hands focus back to the node that held it
  before the palette opened (or to the navigator's scope) when the route
  leaves, unless the chosen action opened another dialog. A product that
  opened the palette through `showCruxDialog` itself and wrapped it in a local
  focus-return widget no longer needs the wrapper. Tests cover Escape, a scrim
  click with focus dropped to the window root, and an action that opens a
  dialog. No API change in this package.
- `CommandPalette.show` opens through `showCruxDialog`, so the palette takes
  the theme's dialog scrim (18 % under a Crux Desktop theme) rather than a
  fixed one. New dependency on `crux_ide_layout`.

- **Fix: the shortcut hint on each row is readable.** The hint was painted
  with `colorScheme.outline`, a border token that every product theme replaces
  with its own, dimmer border colour. It measured 1.08:1 against the selected
  row in a dark product theme and 1.34:1 in a light one, where text needs
  4.5:1. The hint now uses `onSurfaceVariant` on a plain row and
  `onPrimaryContainer` on the selected row, the pair the row's label already
  follows. (#22)
- The accessibility guard now binds a shortcut to every demo action and
  measures each hint against its own row. It had opened the palette with no
  bindings, so no hint was ever rendered; and Flutter's contrast guideline
  judges a whole row by its label, so it could not see the hint even when one
  was there. The guard's theme also carries a product-style border colour for
  `outline`.
- No public API change, and no version bump.

## 0.0.2

- **Fix: Enter now executes the highlighted action.** The palette handled
  Enter only as a framework key event, but on every platform whose engine owns
  the focused field's text-input connection the keystroke is translated into a
  `TextInputAction.done` and never arrives as a `KeyDownEvent`. Keyboard
  execution was therefore dead in shipped desktop builds while widget tests —
  which deliver synthetic key events — stayed green. The query field's
  `onSubmitted` is now wired to the same handler, and a latch keeps a platform
  that delivers *both* signals from popping twice or dispatching twice.
- The ↑/↓/Enter/Escape handler now reports the keys as consumed (a `Focus`
  with an `onKeyEvent` returning `KeyEventResult.handled`, replacing the
  always-ignoring `KeyboardListener`). Arrow keys no longer move the query
  field's caret while moving the highlight, and Escape no longer bubbles on to
  the enclosing `ModalRoute` and pops a second route.
- No public API change.

## 0.0.1

- Initial extraction. `CommandPalette<T extends CruxAction>` generic widget
  lifted from WaveCrux open-core's `CommandPaletteDialog`. All
  wavecrux-specific bits (provider reads, hidden-action filter, L10N keys,
  TrackpadScrollListener wrapper) are now caller-supplied constructor
  parameters so the widget itself is product-agnostic.
