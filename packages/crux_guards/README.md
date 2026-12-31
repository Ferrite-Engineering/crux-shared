# crux_guards

Static-guard scanners the four products run from their own `test/static/`
tests. Each was written, or was about to be written, once per product; here
it is written once, and each product keeps only a thin test with its own file
list and its own exemptions.

| Scanner | Rule |
|---|---|
| `cruxAuditOutlineText` | A `ColorScheme`'s `outline` token never colours text. Every `.outline` member access is a finding unless pinned to its file, line and trimmed text with a reason. |
| `cruxAuditUnusedL10nKeys` + `cruxArbMessageKeys` | Every key in the template ARB is read by some hand-written `lib/` code, or retained with a reason. |
| `cruxAuditRefAfterAwait` | A `ConsumerState`'s `ref`, or a `WidgetRef` parameter, is never used after an `await` without a `mounted` check in between. |
| `cruxAuditModalGuard` | Every `showDialog` / `showModalBottomSheet` / `showGeneralDialog` / `showCruxDialog` runs inside `ModalGuard.run(...)` (a `showCruxDialog` may pass `modalGuardKey:` instead), or its enclosing member is allowed with the reason it cannot be re-fired. |
| `cruxAuditDismissibleFormDialogs` | A dialog that holds typed input passes `barrierDismissible: false`; forms the scan cannot infer are declared as known forms. |
| `cruxAuditCruxDesktop` + `cruxParseDesktopAllowList` / `cruxFormatDesktopAllowList` | No raw Material pattern the Crux Desktop layer replaces (`showDialog`, `AlertDialog`, `SimpleDialog`, `SnackBar`, `showSnackBar`, `Icons.more_vert`, `Switch`, `Switch.adaptive`, `SwitchListTile`, `CheckboxListTile`, `SegmentedButton`, `DropdownButton`, `DropdownButtonFormField`, and the stock leaf controls: the four Material buttons, `IconButton`, `TextField`, `TextFormField`, `Checkbox`, `Radio`, `RadioListTile`, the chips, `Slider`, `ListTile`), outside a phone-only call site or a per-file allow-list with exact counts that only shrinks. |
| `cruxAuditPrivateEmptyStates` | No private `*Empty*` / `*Placeholder*` class duplicates `CruxPanelEmptyState`, unless exempted with a reason. |
| `cruxAuditProcessExit` | No call or tear-off of `dart:io`'s `exit`: a product ends its own process with `crux_telemetry`'s `cruxExit`, which marks the session's exit clean first, unless the enclosing member is exempted with a reason. |
| `cruxAuditTranslucentContainerFills` | No `primaryContainer`, `secondaryContainer`, `tertiaryContainer` or `errorContainer` made translucent (`withValues(alpha: ...)`, `withOpacity`, `withAlpha`), outside a site marked `// crux-hc: guarded, <where>` whose high-contrast branch draws the cue another way. |

## Shape

Every scanner takes `CruxGuardSource`s (a path and the text) and returns a
`CruxGuardResult`: the findings, how many files it scanned and how many sites
matched, so the host can assert the scan was not vacuous. Nothing here reads
the disk or calls `test()`.

```dart
final result = cruxAuditRefAfterAwait(sources: libSources, exemptions: [
  CruxRefAfterAwaitExemption(
    file: 'lib/app.dart',
    function: '_handleQuit',
    reason: 'reads a root-container provider that outlives the widget',
  ),
]);
expect(result.isClean, isTrue, reason: result.describe());
expect(result.filesScanned, greaterThan(100));
```

## The Crux Desktop guard

`cruxAuditCruxDesktop` keeps a product's desktop layout on the Crux Desktop
widgets. Each finding names the pattern and its replacement:

| Pattern id | Replacement |
|---|---|
| `showDialog` | `showCruxDialog` |
| `AlertDialog` (and `AlertDialog.adaptive`), `SimpleDialog` | `CruxDialog` |
| `SnackBar`, `showSnackBar` | `showCruxInfoSnack` / `showCruxErrorSnack` |
| `Icons.more_vert` (and its `_outlined` / `_rounded` / `_sharp` variants) | `CruxOverflowMenu` (`Icons.more_horiz`) |
| `Switch`, `Switch.adaptive` | `CruxSwitch` |
| `SwitchListTile` (and `.adaptive`) | `CruxFormRow.toggle` |
| `CheckboxListTile` (and `.adaptive`) | `CruxFormRow.checkbox` |
| `SegmentedButton` | `CruxSegmentedControl` |
| `DropdownButton` | `CruxPopUpButton` |
| `DropdownButtonFormField` | `CruxPopUpButton` (`CruxPopUpFormField` where a `Form` validates or saves it) |
| `TextButton` (and `.icon`) | `CruxButton`, `CruxButtonVariant.tertiary` (`normal` for a dialog's Cancel or Close) |
| `FilledButton` (and `.icon`, `.tonal`, `.tonalIcon`) | `CruxButton`, `CruxButtonVariant.primary` (`normal` for the tonal forms) |
| `OutlinedButton`, `ElevatedButton` (and `.icon`) | `CruxButton`, `CruxButtonVariant.normal` |
| `IconButton` (and `.filled`, `.filledTonal`, `.outlined`) | `CruxIconButton` |
| `TextField` | `CruxTextField` |
| `TextFormField` | `CruxTextFormField` |
| `Checkbox` (and `.adaptive`) | `CruxCheckbox` |
| `Radio` (and `.adaptive`) | `CruxRadio` |
| `RadioListTile` (and `.adaptive`) | `CruxLabelledRadio` |
| `Chip`, `InputChip`, `RawChip` | `CruxChip` |
| `ActionChip` (and `.elevated`) | `CruxChip.action` |
| `FilterChip`, `ChoiceChip` (and `.elevated`) | `CruxChip.selectable` |
| `Slider` (and `.adaptive`) | `CruxSlider` |
| `ListTile` | `CruxListRow` |

`Tooltip` is not a pattern: `cruxDesktopTheme` styles Material's tooltip and
the owned controls host it. The static helpers on a banned type
(`TextButton.styleFrom`, `ListTile.divideTiles`) are not sites. The owned
controls' own implementation files are the only legitimate users of the
stock widgets; crux-shared lists them in its own scan of itself
(`packages/crux_guards/test/crux_shared_desktop_self_test.dart`).

Each product runs it from `test/static/` in the open core and in the Pro
overlay, over that repo's `lib/`, with an allow-list file of the sites not yet
migrated. The file only shrinks, an entry leaving as its site moves:

```dart
import 'dart:io';

import 'package:crux_guards/crux_guards.dart';
import 'package:test/test.dart';

void main() {
  test('no raw Material pattern the Crux Desktop layer replaces', () {
    final sources = [
      for (final f in Directory('lib').listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')))
        CruxGuardSource(
          path: f.path.replaceAll(r'\', '/'),
          source: f.readAsStringSync(),
        ),
    ];
    final result = cruxAuditCruxDesktop(
      sources: sources,
      allowances: cruxParseDesktopAllowList(
        File('test/static/crux_desktop_allowlist.txt').readAsStringSync(),
      ),
    );
    expect(result.isClean, isTrue, reason: result.describe());
    expect(result.filesScanned, greaterThan(100));
  });
}
```

The allow-list holds one entry per line, `file | pattern | count | reason`;
`#` starts a comment line:

```text
# Sites not yet on the Crux Desktop layer. Lower a count as each one moves.
lib/features/foo/foo_dialog.dart | showDialog | 2 | moves onto showCruxDialog with the rest of the foo dialogs
```

Counts are exact. A file with more unannotated sites than its count is a
finding per extra site; one with fewer is a finding telling the author to lower
the count; an entry with no site left is a finding to remove it. To seed the
file once, print the current sites and paste the output:

```dart
print(cruxFormatDesktopAllowList(
  cruxFindDesktopSites(sources),
  reason: 'not yet migrated to the Crux Desktop layer',
));
```

A call site that renders only in the phone layout keeps its Material widget
under a marker comment with a reason. The marker covers the statement or
member it sits above, never a whole file or class:

```dart
// crux-desktop: phone-only, the phone settings sheet keeps Material 3 toggles
final toggle = Switch(value: enabled, onChanged: onChanged);
```

A marker with no reason, and a marker that covers no site, are findings.

## The translucent container guard

A high-contrast theme uses the maximum-contrast seed scheme
(`crux_theme`'s `cruxHighContrastColorScheme`), which turns the four accent
containers the other way: light on dark, dark on light. Each still reads
under its own `on…Container` colour, opaque. Laid over the surface at part
alpha, though, it lands mid-tone and no text colour reads on it: `onSurface`
on the primary container at 45 % falls from 11.1:1 to 6.1:1 on a dark
surface. `cruxAuditTranslucentContainerFills` flags every such fill. The fix
is in the widget: under `MediaQuery.highContrastOf(context)` draw the cue as
an outline, or as the opaque container under its matched `on…Container`
text. Once that branch keeps the fill off, mark the site; the marker covers
the statement or argument it sits above, up to its member, never a whole
file or class:

```dart
final outlined = isSelected && MediaQuery.highContrastOf(context);
final tinted = isSelected && !outlined;
return Container(
  foregroundDecoration: outlined
      ? BoxDecoration(border: Border.all(color: scheme.outline, width: 2))
      : null,
  // crux-hc: guarded, `outlined` replaces the tint under high contrast
  color: tinted ? scheme.primaryContainer.withValues(alpha: 0.6) : null,
  child: child,
);
```

A marker with no reason, and a marker that covers no site, are findings. The
scan is unresolved: a container colour stored in a variable or passed
through a parameter before it is made translucent, `Color.lerp` or
`Color.alphaBlend` over an opaque container, and an opaque container under
mismatched text (`onSurface` on `primaryContainer`) are invisible to it, so
a product's high-contrast tests still compute the ratios.

Each product runs it from `test/static/` over its `lib/`:

```dart
final result = cruxAuditTranslucentContainerFills(sources: libSources);
expect(result.isClean, isTrue, reason: result.describe());
expect(result.filesScanned, greaterThan(100));
```

crux-shared runs it over every package's own `lib/`
(`packages/crux_guards/test/crux_shared_translucent_fill_self_test.dart`).

## Shared properties

- **Syntax, not text.** Each scanner parses with `package:analyzer`'s
  `parseString`, so a comment or a string never matches. None resolves types,
  and each states what that costs in its own documentation.
- **Exact lists.** An exemption or retention entry that matches nothing is a
  finding, so a list cannot outlive the code it describes.
- **Pure Dart.** No Flutter dependency, so a guard test can run under
  `dart test` as well as `flutter test`.

## Exported on purpose

`tool/unused-exports.py` reports a symbol as *internal* when no other package and no product references it. These stay in the export namespace, for the reason given:

- **Named by an exported signature** (a host can receive or must name the type): `CruxDesktopPattern` (in `CruxDesktopAllowance`), `CruxDesktopSite` (in `cruxFindDesktopSites`), `CruxDialogSite` (in `cruxFindDialogSites`), `CruxGuardResult` (in `cruxAuditCruxDesktop`).
