# crux_a11y

Accessibility workarounds and guards shared by the EDACrux products.

## Why it exists

The desktop accessibility bridge in the Flutter engine
(`shell/platform/common/accessibility_bridge.cc`, shared by macOS, Windows and
Linux) rejects any semantics update that serializes a node no other node lists
in its `childrenInTraversalOrder`. After one rejection the native tree stops
following the app, so a screen reader keeps describing the previous screen. In
release builds a related null dereference in the same file can also terminate
the process. Two framework widgets produce such a node in ordinary use:

- `Slider` inside a dialog or pushed route
  ([flutter/flutter#190357](https://github.com/flutter/flutter/issues/190357)).
- `Tooltip` hosted directly inside a `MenuAnchor` builder, the moment the
  tooltip appears
  ([flutter/flutter#182444](https://github.com/flutter/flutter/issues/182444)).

## What is here

| Export | Use |
|---|---|
| `CruxSlider` (`crux_a11y.dart`) | Drop-in for `Slider` anywhere a dialog or route hosts it. Same parameters, same keyboard and screen-reader behaviour; the value indicator's portal is confined to a private `Overlay`. Under a theme whose slider theme carries `CruxSliderOverlayShape` (`crux_theme`'s desktop theme) it draws the shared focus ring around its thumb on keyboard focus, 1.5 px or 2.5 px in high contrast, a 6 % disc on thumb hover and 12 % while dragged (`cruxSliderOverlayColor`); under any other theme it is the stock slider. |
| `CruxModalGate`, `CruxModalSurface` (`crux_a11y.dart`) | A modal surface that cannot be a route, such as a licence agreement or consent disclosure mounted above the `Navigator`. The gate keeps the app behind the surface out of focus and semantics, so Tab and Enter cannot reach it, and moves focus to the app's first control when the surface closes. The surface names the dialog for a screen reader, keeps Tab cycling inside it, and consumes Escape. |
| `CruxRoutedContent` (`crux_a11y.dart`) | The routed content in `MaterialApp.builder`, innermost, directly around the `Navigator`. Every route's modal barrier blocks the semantics of whatever was painted before it in the same container, so without this boundary the strips a product draws above the `Navigator` (beta expiry, update, licence expiry) were silent Tab stops a screen reader could not find. With it they are named stops, and Tab runs from the page through them and back, including on Flutter 3.50, whose closed-loop 'Navigator Scope' around the routed content (flutter/flutter#192601) it opens to its parent. |
| `CruxPressable`, `CruxPressState`, `CruxFocusRing` (`crux_a11y.dart`) | The interaction core and focus ring every owned desktop control is drawn on (`crux_ide_layout`'s `CruxButton`, `CruxIconButton`, `CruxSegmentedControl`, `CruxPopUpButton`, `CruxCheckbox`, `CruxRadio`, and `CruxSwitch` here): a Tab stop that a click, Space or Enter activates, one semantics node (a button; or with `button: false` a switch by `toggled`, a checkbox by `checked` and `mixed`, a radio button by `checked` and `inMutuallyExclusiveGroup`), the click cursor on Windows and Linux and the arrow on macOS, and a ring on keyboard focus only, 2 px outside, painted over the layout. |
| `CruxSwitch` (`crux_a11y.dart`) | The 32×18 desktop switch, drawn at size on `CruxPressable`: one toggled node named by its row, Space and Enter. |
| `CruxScrollRegion` (`crux_a11y.dart`) | A block of scrolling text as one named Tab stop that scrolls with the arrow keys, Page Up/Down, Home and End, with a focus outline. |
| `walkFocus`, `FocusWalk`, `FocusStop`, `expectCleanFocusWalk`, `expectFocusAnnounced`, `describeFocus`, `expectFocusWalkGolden`, `AnnouncementRecorder` (`crux_a11y_testing.dart`) | The focus walk. Enable semantics, pump a surface, and `walkFocus` presses Tab until focus cycles, recording at each stop what the desktop bridge gives NVDA or VoiceOver. `expectCleanFocusWalk` fails on the defects a label scan cannot see; `expectFocusAnnounced` checks focus landed somewhere named; `expectFocusWalkGolden` pins the transcript as a text file (`flutter test --update-goldens` rewrites it); `AnnouncementRecorder` captures what `SemanticsService.sendAnnouncement` speaks. |
| `SemanticsOrphanGuard`, `SemanticsOrphanTestBinding`, `SemanticsOrphanRecording` (`crux_a11y_testing.dart`) | Widget-test harness. Install the binding, enable semantics with `tester.ensureSemantics()`, drive the surface, then `SemanticsOrphanGuard.instance.check()`. Fails with the offending node and the update it appeared in. |

## The focus walk

A label scan answers "does every control have a name". A screen reader user
asks different questions — what is focused when the window opens, what is
heard at each Tab, whether the order makes sense, whether a failure is ever
spoken — and every one of them can be wrong with every label present. The
focus walk turns those questions into assertions:

| Rule | What the user hears |
|---|---|
| `silentStop` | Nothing: focus moved to a widget with no semantics node of its own |
| `namelessStop` | "text", "grouping", "check box" — a bare role |
| `twoNames` | One control announced under two names ("Stats. Show Statistics") |
| `containerRepeatsName` | "Statistics grouping, Show Statistics button" |
| `unspeakableGlyph` | "Diagnostics ? Logs" — an arrow read as a question mark |
| `offscreenStop` | A stop on a row the list built below the visible area |
| `noCycle` | A trap, or an order too long to finish |

The model follows `shell/platform/common/accessibility_bridge.cc`: the label
is the accessible name, the tooltip the description, the role comes from the
flags in the bridge's order, and the semantics hint is dropped because the
desktop bridges never expose it. It is a model, not NVDA: it is exact about
what Flutter serializes and approximate about how a given screen reader words
it, which is why the transcript is kept as a golden rather than asserted
line by line in most tests.

```dart
testWidgets('the start screen is announced and walks cleanly', (tester) async {
  final handle = tester.ensureSemantics();
  await tester.pumpWidget(const MyApp());
  await tester.pumpAndSettle();

  expectFocusAnnounced(tester, named: 'Open File', context: 'launch');
  final walk = await walkFocus(tester);
  expectCleanFocusWalk(walk);
  expectFocusWalkGolden(walk, 'test/a11y/goldens/start_screen.txt');
  handle.dispose();
});
```

For a `MenuAnchor` whose builder returns a `Tooltip`, insert
`Semantics(container: true, child: ...)` between them; the two overlay
anchors then land in different semantics nodes and neither loses its
identifier. There is no widget for that because the boundary is the fix.

## Example

```dart
void main() {
  SemanticsOrphanTestBinding.ensureInitialized();

  testWidgets('settings dialog serializes no orphan', (tester) async {
    SemanticsOrphanGuard.instance.reset();
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    handle.dispose();
    SemanticsOrphanGuard.instance.check(context: 'settings dialog');
  });
}
```

## Exported on purpose

`tool/unused-exports.py` reports a symbol as *internal* when no other package and no product references it. These stay in the export namespace, for the reason given:

- **Named by an exported signature** (a host can receive or must name the type): `CruxPressState` (in `CruxPressBuilder`), `FocusWalkProblem` (in `FocusWalk`), `FocusWalkRule` (in `FocusWalk`), `RecordedSemanticsNode` (in `SemanticsOrphan`), `SemanticsOrphan` (in `SemanticsOrphanGuard`), `SemanticsOrphanRecording` (in `SemanticsOrphanTestBinding`).
- **Callback type named in an exported signature; a host passing a closure never writes it**: `CruxPressBuilder`, `CruxRegionHintBuilder`, `CruxScrollRegionBuilder`.
