# Changelog

This file was backfilled during the CS documentation sweep, so the entry below
describes the package's surface as of 0.1.0 rather than reconstructing the
increments that built it. Changes from here on get their own entries.

## Unreleased

- **Fix: `CruxSearchDialog` rows take the height their text needs.** The list forced every row to 40 px, so at a larger system text size (about 1.12x and up, Windows text size 115 %) the subtitle was clipped, and off a desktop theme the rows sat below the 48 px touch target. Each row now takes the height of a measured prototype, the taller of a full two-line `CruxSearchResultTile` and the host's row for the first result: 40 px on a Crux Desktop theme at the normal text size, the 64 px touch height off one, taller as the text scales. Arrow-key navigation still brings the highlighted row fully into view. The internal `kCruxSearchDialogRowExtent` is gone.

- **New test finder `findCruxButtonWithVariant(variant)`** in `crux_ide_layout_testing.dart`: every `CruxButton` drawn as that variant, for a test that means a dialog's primary button whatever its label says.

- **New: `CruxLabelledRadio<T>`**, one labelled choice of a `RadioGroup<T>` where Material's `RadioListTile` was: a `CruxRadio` with a title and an optional subtitle after it, the whole row choosing the value on a click (choosing the value already chosen does nothing), the radio the only Tab stop with the group's arrow keys, one radio node named by the title then the subtitle, and `enabled: false` greying the text and skipping the radio. Off a desktop theme the radio sits in its 48 px target and the text lines up with its middle. It replaces the labelled radios the products each wrote.

- `CruxListRow` and `CruxChip` take the touch layout under a theme without `CruxDesktopTokens` (phone and tablet), as `CruxButton`, `CruxIconButton`, `CruxTextField` and `CruxCheckbox` do: a row is 48 px for one line (`kCruxListRowTouchHeight`) and 64 px with a subtitle (`kCruxListRowTouchTwoLineHeight`), the whole height its tap target; a chip's face is 32 px (`kCruxChipTouchHeight`), an interactive chip lays out in a 48 px target, and a tag's delete button takes a 32 px square hit area around its 16 px face. Desktop sizes are unchanged.

- `CruxTextField` gains four things, each additive. `expands` with `textAlignVertical`: a multi-line field that fills the height its parent gives it, frame and ring around the whole box, the text at the top by default (an editor that fills a tab). `helperText`: a line under the frame in the secondary label colour, read after the field's name; a non-empty `errorText` takes its place. `variant: CruxTextFieldVariant.inline`: no face, border, ring, padding or minimum height, the text and placeholder in the colour of the field's own `style` (the placeholder at 45 %), for a field edited in place. `onFocusLost` (called each time the field loses focus) and `onTapOutside` (passed to the editor). And the field's semantics node is now its frame between `leading` and `trailing`, not the line of text inside it: the padding moved from the frame into the field's cell, so the layout is unchanged and a 24 px `MinimumTapTargetGuideline` passes on a framed field with no skip (it measured 19 px before). A trailing button stays a node of its own.

- `showCruxErrorSnack`'s snack bar (the layout without a Crux Desktop theme) draws its action label and close glyph in `onErrorContainer`, like its message. Material's defaults for them (`inversePrimary`, `onInverseSurface`) suit the default inverse-surface fill and read at about 1.3:1 on the error container in the standard scheme; with them matched, the message, action and close glyph are each at least 7:1 under the high-contrast scheme and at least what the standard scheme gives.

- `showCruxReloadPrompt` returns whether it raised the prompt (false when another caller's prompt was already up, or no messenger is in scope), and `hideCruxReloadPromptOn(ScaffoldMessengerState)` hides the prompt from a messenger held earlier, for a widget being disposed. A host that owns a prompt can now close exactly its own when its tab goes away, and leave another tab's alone.

- **Breaking: a resizer's hit area is its visible bar, and `CruxIdeLayoutTheme.resizerHitTestThickness` is gone.** `panes` 1.6.0 (now the floor) hit-tests a resizer before the panes on both sides of it, so the 12 px hit area around the 6 px bar took clicks meant for the content beside every divider: a right-click 2 px inside a dock never reached the dock. `CruxIdeLayout` now passes `panes` a hit-test thickness equal to `resizerThickness`, so a click on content always reaches the content and the bar still drags; a layout that wants a larger grab target widens `resizerThickness`. A host that passed `resizerHitTestThickness` drops the argument. `Resizer` comes from `package:panes/panes.dart`, no longer from its `src/`.

- `CruxButton` gains `foregroundColor` (the label and glyph colour while enabled, for an action on a coloured strip), `busy` with `busyLabel` (a 16 px spinner in the glyph's place, presses ignored, the disabled look, and `busyLabel` as the node's value; a busy button without one is refused by an assert) and `minTargetHeight` (pads the hit area above and below a face that keeps its height, as the 48 px touch target does). `CruxIconButton` gains `showTooltip`: false draws no `Tooltip`, so the button builds with no `Overlay` above it (a strip in `MaterialApp.builder`), and the tooltip text stays its accessible name; an explicit `size` already held on a phone theme and is now documented and tested. New entry point `crux_ide_layout_testing.dart` with `findCruxButton`, `findCruxChip`, `findCruxIconButton` and `findCruxIconButtonWithIcon`, so products stop keeping their own copies; `flutter_test` moves from the dev dependencies to the dependencies for it.

- `hideCruxReloadPrompt` no longer hides whatever banner is current. A reload prompt still queued behind another banner (WaveCrux Pro's collab join-request banner, say) is dropped without touching the current banner, and removes itself unseen, once, when its turn comes, however many root scaffolds the messenger has.

- The shared surfaces draw the owned controls: the toast's action is a dense tertiary `CruxButton` and its close a 24 px `CruxIconButton`; the reload prompt's Ignore and Reload are tertiary `CruxButton`s; `CruxSearchDialog`'s query field is a `CruxTextField` and `CruxSearchResultTile` is a `CruxListRow` with a `CruxChip` for the kind, the keyboard highlight drawn as the row's selected state; the dialog body keeps explicit child nodes, so a header control such as a help link stays its own semantics node rather than merging with the title. `kCruxSearchDialogRowExtent` is 40, the two-line row height.

- **New: `CruxTextField` and `CruxTextFormField`, the owned text field.** An
  owned frame and focus ring around Material's `TextField` with a collapsed
  decoration, so IME composition, the selection toolbar, undo
  (`undoController`), spell check, autofill, `obscureText`, `maxLines`,
  `inputFormatters`, `controller`, `focusNode` and `onSubmitted` all keep
  working. 28 px tall for a single line (24 px `dense`; a 40 px frame in a
  48 px target off a desktop theme), each a minimum the frame grows past at a
  large text scale, 8 px each side of the text, the neutral
  control face and a 1 px border that lifts on hover; a 1.5 px primary caret
  and the selection at 30 % primary. Focus (by click or keyboard, since the
  caret shows either way) draws a primary border and the shared ring 2 px
  outside, never moving layout; `errorText` draws the error border (an error
  ring while focused) and, when not empty, the message under the field, read
  as the field's hint. Optional `leading` (16 px, secondary colour) and
  `trailing` widgets sit inside the frame, and one appearing or going (a
  clear button shown only while there is text) keeps the field's focus,
  composition and text. A click in the frame's padding focuses the field; on
  a touch layout only a completed tap does, so a scroll that starts on the
  field leaves it alone. The theme's field outline, fill
  and minimum height never draw inside it. One text field node, named by
  `semanticLabel` or by a `CruxFormRow`. `CruxTextFormField` is its `Form`
  field (validator, save, reset to the initial value or to the controller's
  text when the field took it, whatever the host rebuilt in between),
  modelled on `CruxPopUpFormField`. Escape is never handled, so a dialog
  around the field still closes on it.

- **New: `CruxCheckbox` and `CruxRadio<T>`, the owned checkbox and radio
  button.** A 16 px box (3 px radius) and a 16 px circle, drawn on
  `CruxPressable`: unchecked is the neutral face with a 1 px border that
  lifts on hover and press, checked, mixed or selected is the primary face
  with an `onPrimary` check, dash or 6 px dot, darkening on hover and press
  in both brightnesses; disabled is half alpha. Space and Enter toggle; the
  ring shows on keyboard focus only. `CruxCheckbox` is `tristate` on request
  (a null value is mixed; Material's toggle order) and is one checkbox node
  with checked and mixed states. `CruxRadio` belongs to the framework's
  `RadioGroup<T>` above it, which holds the value and gives one Tab stop on
  the selected button and arrow keys between buttons; each is one radio
  button node, checked, in a mutually exclusive group (and selected on macOS
  and iOS, as Material's `Radio`). An enabled `CruxRadio` without a group is
  an assertion. Off a desktop theme both sit in a 48 px target.

- **New: `CruxChip`, the owned chip.** A 22 px face (`kCruxChipHeight`, the
  desktop token Material's `Chip` could not reach under the theme: it drew
  30 px), 4 px radius, 6 px each side of a 12 px medium label that
  ellipsizes, a 14 px avatar in a 16 px slot. `CruxChip(...)` is a tag (plain
  text to a screen reader, no Tab stop; `onDeleted` adds a 16 px delete
  button that is a Tab stop named by `deleteTooltip`, Material's localized
  "Delete" by default); `CruxChip.action` is a button; `CruxChip.selectable`
  (for `FilterChip` and `ChoiceChip` alike) is a button with its selected
  state, the selected segment's fill and a leading check glyph when
  selected. Interactive chips lay out in a 24 px target
  (`kCruxChipTargetHeight`). The neutral face takes 6 % on hover and 12 % on
  press with the border lifting to `outline` (one step up in high contrast);
  `faceColor` and `foregroundColor` tint a status chip.

- **New: `CruxListRow`, the owned list row.** 24 px for one line
  (`CruxDesktopTokens.rowHeight`) and 40 px with a `subtitle`
  (`twoLineRowHeight`), held by the row itself, each line one line and
  ellipsized; a 16 px `leading` glyph in a 20 px slot, `trailing` (a text
  or glyph there takes the subtitle's style and a 16 px glyph size), 8 px
  gaps and `padding`. A tappable row (`onTap`) is a Tab stop that Space and
  Enter activate and takes a 6 % hover and 12 % press overlay; a `selected`
  row the selected segment's fill and label colour on every part;
  `enabled: false` draws the text and glyphs at 38 %. One semantics node per row (title and subtitle read
  together, a button when tappable, selected when selected); a trailing
  control keeps its own node. The focus ring is drawn inside the row.

- **New: `CruxButton` and `CruxIconButton`, the owned push and icon
  buttons.** `CruxButton` has four variants (`CruxButtonVariant.normal`,
  `primary`, `destructive`, `tertiary`), is 28 px tall (24 px `dense`) and at
  least 64 px wide with 12 px each side of the label, takes an optional
  16 px leading `icon` in place of Material's `.icon` constructors, and draws
  its faces and borders from the `ColorScheme`: a neutral face under a 6 %
  hover and 12 % press overlay with a border that lifts to `outline`, filled
  faces that darken on hover and press in both brightnesses, and a disabled
  label at 38 % over a half-alpha face. `CruxIconButton` is 28 x 28 with an
  18 px glyph, a transparent face that takes 8 % on hover and 12 % on press,
  a `toggled` state (the secondary container, and the selected state on its
  node) and a `tooltip` that is its name. Both are drawn on `CruxPressable`:
  Space and Enter activate them, the focus ring shows on keyboard focus only
  and never moves layout, the cursor is the click cursor on Windows and Linux
  and the arrow on macOS, and each is one button node. Under a theme
  without `CruxDesktopTokens` (a phone or tablet layout) both keep the
  48 px touch target: the button a 40 px face inside it, the icon button
  48 px square.

- **Changed: `CruxDialogAction` draws a `CruxButton`** of its role's variant,
  at least 72 px wide, in place of `OutlinedButton`, `FilledButton` and
  `TextButton`. Behaviour (focus, autofocus, Enter, the destructive role's
  safe focus) is unchanged; the pixels follow the owned button. A test that
  found an action by `FilledButton`, `OutlinedButton` or `TextButton` finds
  it by `CruxButton` now.

- **Changed: `CruxOverflowMenu`'s "⋯" trigger is a `CruxIconButton`** (the
  control height square under a desktop theme and the 48 px touch target
  otherwise, as before) in place of `IconButton`. A test that found it by `IconButton`
  finds it by `CruxIconButton` (its `cruxOverflowMenuButton` key is kept).

- **New: `CruxControlStyle` is exported**: the sizes and colours every owned
  control draws with, from `CruxDesktopTokens` and the `ColorScheme`, for a
  product drawing a control of its own. It gains the accent, destructive and
  toggled colours and the `accentHover`, `accentPressed` and `iconHover`
  overlays the buttons use.

- **Fix: clicking the scrim of a typed-input dialog keeps focus in its text
  field** (crux-shared#91). On desktop a text field unfocuses itself when a
  pointer goes down outside its tap region, and the barrier of a
  non-dismissible `showCruxDialog` was outside it. The route now carries a
  translucent tap region in the text-field group, so the scrim click is
  absorbed by the barrier as before (and the platform cue still plays) and the
  field keeps focus.

- **Fix: context menus open at the pointer inside a tab's navigator**
  (crux-shared#76). `showMenu` lays a menu out in the nearest navigator's
  overlay unless told otherwise, while the position was measured against the
  root overlay or taken as a global point. In a per-tab navigator the two
  overlays have different origins, so the menu opened below the click by the
  height of the toolbar and tab bar. `showCruxContextMenu`, `CruxOverflowMenu`
  and its submenus now open on the root navigator. New `cruxMenuPosition`
  returns the `RelativeRect` against the root overlay for a global point (or a
  span); a menu opened with `showMenu` by hand takes it together with
  `useRootNavigator: true`.

- **Fix: `PlatformContextMenu` keeps the content's own semantics nodes on a
  touch layout** (crux-shared#69). The touch-and-pen filter had put the long
  press on a second, nested detector, and the content's semantics merged into
  it: a value and the control beside it (a lock, a button without its own tap
  action) became one node with one label. Both recognizers are back on one
  detector, the device filter on the long-press recognizer alone, so the
  semantics tree is the one from before the filter. A screen reader's long
  press opens the menu at the centre of the content.

- **Fix: `PlatformContextMenu` long-press is touch and pen only**
  (crux-shared#65). A mouse or trackpad button held past the long-press
  timeout is a slow click, common over a remote display, and no longer opens
  the menu. Right-click is unchanged.

- **`cruxOpenUrl` and `cruxRevealFile`.** Open a link or reveal a file, and
  when no browser or file manager could (a Linux host displayed remotely
  often has neither), show an error toast naming the address or the path
  with a Copy action, and write the same line to standard error. The words
  are `CruxExternalOpenStrings` in English, Simplified Chinese, Japanese and
  Korean. `cruxReportingUrlLauncher` wraps any launcher the same way.
  `CruxHelpLink` opens through `cruxOpenUrl`.
- **`CruxToasts.showErrorFor`**: the context-free error toast with its
  message and action built from the host window's context, so they follow
  its locale.
- Depends on `crux_io`.

- **`showCruxDialog` states its closed loop on the root navigator too**
  (crux-shared#58). It relied on `showDialog`'s default; it now passes
  `TraversalEdgeBehavior.closedLoop` itself, as it already did for a tab's
  navigator, so Tab stays inside every Crux dialog while the page routes hand
  it on to the strips above the `Navigator`.

- **Export namespace narrowed by 7 symbols.** `CruxFocusRegionState`, `CruxToastCard`, `kCruxDialogDefaultWidth`, `kCruxDialogGutter`, `kCruxPaneResizeStep`, `kCruxSearchDialogRowExtent`, `kCruxSearchDialogSize` left the barrel. No product build and no other package referenced them, so none was deprecated first; the declarations are unchanged and stay under `lib/src/`.

- **Fix: closing a `showCruxDialog` dialog returns keyboard focus.** The
  platform can leave focus on the window's root scope while a modal is up, and
  an app-level shortcut then reaches no one until the user clicks into the
  window. When the dialog's route leaves the tree, focus now goes back to the
  node that held it when the dialog opened, or to the navigator's enclosing
  scope when that node is gone. It is left alone when it is already under the
  dialog's navigator, or inside another pushed route
  (`cruxFocusIsInPushedRoute`), so an action that focused a control or opened
  a dialog keeps what it took. The shared command palette, which opens through
  `showCruxDialog`, gets the fix with it. A dialog on a tab's own navigator
  already returned focus to the tab's control and still does. No API change.

- `cruxFocusIsInPushedRoute([FocusNode?])`: whether focus is in a route above
  the first page of its navigator, on any navigator. A window-level key
  handler returns early while it is true, so Escape in a tab dialog does not
  also reach the screen.
- `showCruxDialog(navigator:)` keeps Tab and Shift+Tab inside the dialog
  (closed loop), as a dialog on the root navigator does.
- `CruxFocusRegionScope` treats focus resting on a nested navigator's own
  node, or on its first page's route scope, as lost and puts it in the
  primary region, unless a route is open above that page. A control inside a
  pushed route is never where focus goes back to. `CruxFocusRegion` entry
  focuses a control, never a focus scope (a nested navigator's page, which
  sorts first and announces nothing).
- `CruxSegment(iconOnly: true)`: an icon-only segment for narrow docks. The
  `label` stays required and becomes the semantic name and the tooltip (on
  hover and on keyboard focus); `tooltip` overrides the text. Same height,
  ring, states and keyboard as a labelled segment; 16 px icon with 7 px (6
  dense) padding, so three fit in 96 px. Mixed with labelled segments works.
- **`CruxSegmentedControl` / `CruxSegment`: the owned segmented control.**
  28 px (24 px `dense`), a 4 px radius, one flat bordered track with flush
  segments and dividers that hide beside the selected one, the selected
  segment filled (a clear step from the face in light) with a semibold
  label, no check glyph. One Tab stop on the selected segment; arrows, Home
  and End move focus between segments, Space and Enter select. The focus
  ring is drawn per segment, inside it, so it never overlaps a neighbour.
  One semantics group named `semanticLabel`, a button per segment with its
  selected state. Single-select.
- **`CruxPopUpButton` / `CruxPopUpItem` / `CruxPopUpFormField`: the owned
  pop-up button, replacing `DropdownButton` and `DropdownButtonFormField`
  on desktop.** The chosen value in regular weight with one plain chevron,
  sized to the widest item unless `width` or `expand`; an owned menu route
  below it (above when there is no room) with a check on the chosen item.
  Space, Enter and Alt+Down open it with focus on the chosen item; arrows,
  Home, End and type-ahead move; Escape closes with nothing changed and
  focus returns to the button. A button node with the value and the
  expanded state. `CruxPopUpFormField` adds validation, saving, reset and
  the error border for a `Form`.
- `CruxDesktopTokens.groupRadius` (6 px): the corner radius of group boxes
  and cards.

- `showCruxInfoSnack` with a `CruxToastAction` now leaves after
  `kCruxActionSnackDuration` on phone and tablet. The Material snack bar it
  uses stays until its action is chosen unless told otherwise, which ignored
  the duration.
- `showCruxErrorSnack` on phone and tablet stays until dismissed, as on
  desktop, with or without an action; the snack bar carries a close icon.
- `showCruxDialog(blocking: false)`: a surface with no scrim that closes on a
  click outside it and on Escape. Focus-in, `modalGuardKey` and the semantics
  behaviour are unchanged; the default is the blocking dialog with the theme's
  scrim.
- `CruxMenuItem.trailingBuilder`: an optional trailing widget, typically a tier
  badge. Built only while the menu is open, identical in the "⋯" and
  right-click menus; the item stays enabled and the badge's own semantics are
  read once after the label.

- `CruxToasts.showInfo` / `CruxToasts.showError` (and `CruxToasts` itself is
  now exported): the desktop toast with no `BuildContext`, for feedback raised
  after the originating widget is gone. Returns whether it was shown; never
  throws. `CruxIdeLayout` registers its window as the host.
- `showCruxDialog` takes an optional `navigator:`: the dialog is pushed on
  that navigator (a tab's own, from crux_workspace) instead of the one
  `context` finds.
- `CruxSubmenu`: a menu item that opens a second menu beside itself (click,
  Enter or Right arrow). `CruxMenuItem` gains an optional `tooltip`.
- `cruxTextInputFocused()`: whether a text field holds focus, for a
  window-level shortcut that must leave the key to the field.
- An error toast's close button is now a Tab stop from inside a modal
  dialog too: the toast's focus follows the scope the user is tabbing in.
- `showCruxInfoSnack` / `showCruxErrorSnack` take an optional `action`
  (`CruxToastAction`: label and callback): a text button in the toast,
  reachable with Tab, announced after the message, closing the toast when
  chosen. An info toast with an action stays for `kCruxActionSnackDuration`
  (8 s) and never leaves while hovered or focused. Phone and tablet: a
  `SnackBarAction`. `CruxToastCard` gains `action` / `onAction`.

- **Crux Desktop components.** `showCruxDialog` (showDialog's named
  parameters plus `modalGuardKey`; Escape always closes) and `CruxDialog` /
  `CruxDialogAction` (title, body, action row, Enter for the default action,
  a destructive role, focus moved in on open, size clamped to the window).
  `confirmCruxDestructiveAction` is rebuilt on them: Cancel is now an
  outlined button holding focus, the confirm is still the error-coloured
  `FilledButton`. `CruxOverflowMenu` ("⋯"), `CruxContextMenuRegion`
  (right-click, Shift+F10, the Menu key) and `showCruxContextMenu` over one
  `CruxMenuEntry` list. `CruxDesktopTokens`, the theme extension whose
  presence marks a Crux Desktop theme.
- **`showCruxInfoSnack` / `showCruxErrorSnack` are toasts on desktop.** Under
  a theme carrying `CruxDesktopTokens` they show a `CruxToastCard`
  bottom-right above the status bar in the root overlay: one at a time, the
  newest replacing it, info gone after `kCruxInfoSnackDuration`, an error
  staying until closed. Without the tokens (phone, tablet, and every product
  not yet on `cruxDesktopTheme`) they are the same snack bars as before.
  Both take an optional `key`; `hideCruxSnack` removes the one showing.
- **`CruxChromeColors` moved here from `crux_theme`**, which re-exports it,
  and this package no longer depends on `crux_theme`. The edge now runs
  `crux_theme` -> `crux_ide_layout`, so the theme widgets can open
  `showCruxDialog` and the toasts. The chrome-token layout test moved to
  `crux_theme` with it.

- `showCruxReloadPrompt` / `hideCruxReloadPrompt`: the source-changed prompt
  every product shows when a watched file changes and auto-reload is set to
  prompt. A `MaterialBanner` with the product's message, Ignore, then the
  reload action; it stays until the user chooses, a second call while it is
  up does nothing, and the message is announced to screen readers. Three
  products had shown a snackbar whose only button was the reload, which
  never timed out and could not be declined (crux-shared#35).

- `CruxPanelEmptyState` describes its region. A named `CruxFocusRegion` is
  now a `CruxRegionHintHost`, and the empty state mounts a `CruxRegionHint`
  with its message, so while a panel is empty its region keeps its title as
  its name and gains the message as its description (semantics hint and
  tooltip). The visible message keeps its own node for browse mode.
  `crux_a11y` moves from a dev dependency to a dependency.

- `CruxDockRestoreFrame`: the fixed frame that places up to three
  collapsed-region restore bars around the IDE layout, always as
  `Row(leftBar?, Expanded(Column(Expanded(child), bottomBar?)), rightBar?)`
  with keyed slots (`leftBarKey`, `rightBarKey`, `bottomBarKey`,
  `centerKey`). Four products carried this frame, and all four once chose
  the wrapper widget by which regions were collapsed, so every dock toggle
  changed the widget type above the IDE layout and Flutter rebuilt every
  dock, the pane scope, the show/hide animation and the dock scroll
  positions beneath it; in one product a `GlobalKey`'d canvas then crossed a
  fresh semantics boundary and tripped a `flushSemantics` assertion under a
  screen reader. The bars arrive built, so the frame has no dock dependency
  and each product keeps the widget that owns its entries. A test pins the
  invariant: toggling any bar keeps the layout's element and state.
- The pane resizers follow the theme's `splitter` (at rest) and
  `splitter.hover` (hovered, dragged or focused) chrome tokens, read from
  `crux_theme`'s `CruxChromeColors`; the defaults are unchanged. A colour set
  in `CruxIdeLayoutTheme` still wins. Depends on `crux_theme`.

## 0.3.0

- `CruxFocusRegion` and `CruxFocusRegionScope`: keyboard regions. Tab stays
  inside a region until its controls are exhausted; F6 / Shift+F6 move to the
  next / previous region (reading order, restoring the control F6 left) and
  work even while nothing has focus, but never reach behind a dialog.
- The scope restores lost focus on desktop (`restoreLostFocus`): when focus
  falls onto a bare scope — the focused control was rebuilt away, or the
  window returned from a native dialog — it goes back to the control last
  focused inside the screen, else the `primary` region, else the first
  region. `CruxIdeLayout`'s center pane is primary. Liveness is judged by the
  node's parent link and a mounted element, not its context or cached
  ancestors, which a detached node keeps — trusting those asked a removed
  button for focus and left the window with none.
- Keyboard resizing: with focus inside a side or bottom region,
  Ctrl+Shift+Arrow (Cmd+Shift+Arrow on Apple platforms) grows or shrinks it
  by `kCruxPaneResizeStep`, within its minimum, and persists the size like a
  drag. It replaces the resizers' own arrow keys, which needed them focused.
  The key handler adds nothing to the semantics tree; a `CallbackShortcuts`
  in its place merged a search field with the text below it into one node.
- `CruxIdeLayout` makes each of its four panes a region, excludes a hidden
  pane's controls from focus, and keeps the `panes` resizers out of the Tab
  order. The resizers carry no semantics, so a screen reader announced each
  one as "text", and their full height interleaved one dock's buttons with
  another's. Dragging still resizes; keyboard resizing through those stops is
  gone until `panes` can label them.
- `announceCrux` speaks a message through the screen reader.
  `showCruxInfoSnack` (polite) and `showCruxErrorSnack` (assertive) now call
  it: a SnackBar is a live region, and the desktop bridges ignore live
  regions, so neither helper was ever heard.

## 0.2.1

- `CruxIdeLayout` now clamps its pixel-sized regions to the window. `panes`
  lays a pixel-sized region out as a hard `SizedBox` and never checks it
  against the container, so a window shorter/narrower than
  `regions + resizers + centerMinSize` starved the center region to zero and
  then overflowed the `RenderFlex` (a clipped panel plus a debug-mode overflow
  assert — hit in WaveCrux with a tall stage panel open). Regions now shrink
  instead: the bottom region against the available height, the left and right
  regions in proportion against the available width. The clamp is transient —
  never written to the `IdePanelLayoutSink` — so regions grow back to their
  stored sizes as the window does.

## 0.2.0

- `PlatformContextMenu` — the suite's "long-press = right-click" wrapper,
  promoted from the proven WaveCrux implementation as the shared source of
  truth. Fires `onContextMenu` with the global position on secondary-tap-up
  everywhere, and on long-press start in touch contexts. The host supplies
  `isTouchLayout` from its responsive-layout classification (replacing the
  product-side device-class provider read); the host platform is read from
  the inherited theme. `shouldEnableLongPressContextMenu` exposes the gating
  rule for reuse and tests.
- Feedback helpers: `showCruxInfoSnack` / `showCruxErrorSnack` — the
  standard floating snack bars (4 s info via `kCruxInfoSnackDuration`, 6 s
  error-container-styled error via `kCruxErrorSnackDuration`) — and
  `confirmCruxDestructiveAction`, the standard destructive-action
  confirmation dialog (Cancel left, error-colored filled confirm right,
  `false` on any non-confirm dismissal).

## 0.1.0

- Initial release. `CruxIdeLayout` — the four-region dockable IDE shell,
  implemented over `package:panes`, rendered by every product in the suite.
- `IdePanelLayout` (read) + `IdePanelLayoutSink` (write) adapters: each host
  projects its own panel-layout state onto these rather than adopting a shared
  state model, so no product has to restructure its state to use the shell.
- The shared widget owns the `IdeController`, the resizer theme
  (`CruxIdeLayoutTheme`), and the visibility/size synchronization boilerplate
  that was previously duplicated per product.
- Re-exports `panes`' `PaneSize` and `IdePaneBuilder` so hosts can write their
  adapters and pane builders without importing `panes` directly.
