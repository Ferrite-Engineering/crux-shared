# Changelog

## Unreleased

- `cruxAuditTranslucentContainerFills`: no `primaryContainer`,
  `secondaryContainer`, `tertiaryContainer` or `errorContainer` made
  translucent (`withValues(alpha: ...)`, `withOpacity`, `withAlpha`) under
  any receiver, because a high-contrast scheme turns those containers the
  other way and a part-alpha fill of one lands mid-tone, where no text
  reads. A site whose `MediaQuery.highContrastOf` branch already draws the
  cue another way (an outline, or the opaque container under its own
  on-container colour) carries `// crux-hc: guarded, <where>` above its
  statement or argument; a marker without a reason, or covering no site, is
  a finding. crux-shared runs it over every package's `lib/`
  (`test/crux_shared_translucent_fill_self_test.dart`). The marker-comment
  scan it shares with `cruxAuditCruxDesktop` moved to one private helper;
  the Crux Desktop guard's behaviour is unchanged.

- **`CruxDesktopPattern.radioListTile`.** A `RadioListTile` (or
  `RadioListTile.adaptive`) construction is a finding naming
  `CruxLabelledRadio`, the labelled radio in `crux_ide_layout`; allow-list
  files take the id `RadioListTile`. A product's `test/static/` guard turns
  red on its first scan with this pattern until each `RadioListTile` moves,
  is marked phone-only, or is listed with its count and reason.

- The crux-shared self-scan's allow-list keeps only the owned controls'
  implementation files: the Recent row is a `CruxListRow`, the agreement
  tick a labelled `CruxCheckbox`, and the shared auto-reload and language
  tiles mark their phone and tablet branches phone-only (their desktop
  branches already drew `CruxSegmentedControl` and `CruxPopUpButton`).

- **The Crux Desktop guard bans the stock leaf controls.** Seventeen new
  `CruxDesktopPattern`s, one per Material leaf the owned controls replace:
  `textButton`, `filledButton`, `outlinedButton`, `elevatedButton` (each
  naming `CruxButton` and its variant), `iconButton` (`CruxIconButton`),
  `textField` (`CruxTextField`), `textFormField` (`CruxTextFormField`),
  `checkbox` (`CruxCheckbox`), `radio` (`CruxRadio`), `chip`, `inputChip`,
  `rawChip` (`CruxChip`), `actionChip` (`CruxChip.action`), `filterChip`,
  `choiceChip` (`CruxChip.selectable`), `slider` (`CruxSlider`) and
  `listTile` (`CruxListRow`). The named constructors that build the same
  widget count as their type (`TextButton.icon`, `FilledButton.tonal` and
  `.tonalIcon`, `IconButton.filled`, `.filledTonal` and `.outlined`, the
  chips' `.elevated`, `Checkbox`, `Radio` and `Slider`'s `.adaptive`); the
  static helpers on the same types (`TextButton.styleFrom`,
  `ListTile.divideTiles`) do not. Allow-list files take the ids
  `TextButton`, `FilledButton`, `OutlinedButton`, `ElevatedButton`,
  `IconButton`, `TextField`, `TextFormField`, `Checkbox`, `Radio`, `Chip`,
  `InputChip`, `ActionChip`, `FilterChip`, `ChoiceChip`, `RawChip`, `Slider`
  and `ListTile`. `Tooltip` stays allowed: the theme styles it. A product's
  `test/static/` guard turns red on its first scan with these patterns
  until each site moves, is marked phone-only, or is listed with its count
  and reason.

- `test/crux_shared_desktop_self_test.dart`: crux-shared runs the Crux
  Desktop guard over every package's own `lib/`. Its allow-list
  (`test/crux_shared_desktop_allow_list.txt`) names the owned controls'
  implementation files, the only legitimate users of the stock widget they
  wrap (`CruxTextField`'s editor, `CruxSlider`'s slider, `showCruxDialog`
  and the snack helpers), and every other site kept on purpose with why; a
  new stock site in a shared widget is a finding. The files of the controls
  the suite draws itself (`CruxButton`, `CruxIconButton`, `CruxCheckbox` and
  `CruxRadio`, `CruxChip`, `CruxListRow`) may hold no entry at all, and
  `CruxTextField`'s and `CruxSlider`'s only their one wrapped widget.

- `cruxAuditCipherSignatures` (with `kCruxCipherSignatures` and
  `CruxCipherSignature`): the source half of the export-control guard. Reads
  the text of every source it is given, in any language and comments
  included, for constants a hand-written ChaCha20, Salsa20, AES or Poly1305
  cannot avoid; takes no exemptions. The package-name guards read
  `pubspec.lock` and never see a cipher written out by hand or vendored
  under another name.

- **Export namespace narrowed by 3 symbols.** `kCruxDesktopPhoneOnlyMarker`, `kCruxModalOpeners`, `kCruxTypedInputMarkers` left the barrel. No product build and no other package referenced them, so none was deprecated first; the declarations are unchanged and stay under `lib/src/`.

- `CruxDesktopPattern.segmentedButton`, `.dropdownButton` and
  `.dropdownButtonFormField`: the Crux Desktop guard flags `SegmentedButton`,
  `DropdownButton` and `DropdownButtonFormField` constructions (with or
  without type arguments, `const`, or an import prefix) and names
  `CruxSegmentedControl` and `CruxPopUpButton` (`CruxPopUpFormField` in a
  validating form). Allow-list files take the ids `SegmentedButton`,
  `DropdownButton` and `DropdownButtonFormField`; the phone-only marker
  covers them as it covers the others.

- `cruxAuditCruxDesktop` + `CruxDesktopPattern`, `CruxDesktopSite`,
  `cruxFindDesktopSites`, `CruxDesktopAllowance`, `cruxParseDesktopAllowList`,
  `cruxFormatDesktopAllowList` and `kCruxDesktopPhoneOnlyMarker`: no raw
  Material pattern the Crux Desktop layer replaces (`showDialog`,
  `AlertDialog`, `SimpleDialog`, `SnackBar`, `showSnackBar`,
  `Icons.more_vert`, `Switch`, `Switch.adaptive`, `SwitchListTile`,
  `CheckboxListTile`), each finding naming its replacement. Constructions
  match in both unresolved forms (`AlertDialog(` and `const AlertDialog(`),
  through an import prefix too. A call site marked
  `// crux-desktop: phone-only, <reason>` is exempt; a marker without a
  reason or covering no site is a finding. The rest are absorbed by a
  per-file allow-list with exact counts, parsed from and seeded as text.
- `showCruxDialog` is a modal opener for `cruxFindDialogSites`,
  `cruxAuditModalGuard` and `cruxAuditDismissibleFormDialogs`. It is guarded
  inside `ModalGuard.run` or when it passes `modalGuardKey:` (anything but
  the literal `null`), and is dismissible unless it passes
  `barrierDismissible: false`.

- `cruxAuditProcessExit` + `CruxProcessExitExemption`: no product ends its
  own process with `dart:io`'s `exit` (a call, a tear-off, or either through
  a prefix), because that skips the unclean-shutdown detector's clean-exit
  path and the next launch counts a normal quit as a crash. Products call
  `crux_telemetry`'s `cruxExit`. Shadowing declarations and member accesses
  on other objects do not match; an exemption that matches nothing is a
  finding.

- Three guards lifted from the Pro overlays' copies, each with exact
  accounting (an entry that matches nothing is a finding):
  - `cruxAuditModalGuard` + `CruxModalGuardAllowance`: every `showDialog`,
    `showModalBottomSheet` and `showGeneralDialog` sits inside
    `ModalGuard.run(...)`, or its enclosing member is allowed with a reason.
    One default-guarded rule replaces the four copies' different
    reachability heuristics.
  - `cruxAuditDismissibleFormDialogs` + `CruxKnownFormDialog` +
    `CruxDismissibleFormAllowance`: a dialog that holds typed input (its
    call names `TextEditingController` / `TextField` / `TextFormField`, or a
    class that does, itself or through its `State`) passes
    `barrierDismissible: false` (`isDismissible: false` for a sheet).
    Classes resolve across `sources` and `classSources`.
  - `cruxAuditPrivateEmptyStates` + `CruxEmptyStateExemption`: no private
    class named `*Empty*` / `*Placeholder*` outside the exemptions
    (`includePublic` widens it to public classes).
- `cruxFindDialogSites`, `CruxDialogSite` and `CruxClassIndex`: the shared
  dialog-site scan, keyed `path#member`, for a host's own canaries.

## 0.1.0

- Initial release: the shared home for static guards that were copied, or
  about to be copied, into each product.
- `cruxAuditOutlineText` and `CruxOutlineExemption`: the open cores'
  `outline_text_guard_test`, lifted. Reads tokens, so prose never matches,
  and accounts exactly: an exemption that matches nothing is a finding.
- `cruxAuditUnusedL10nKeys`, `CruxL10nRetention` and `cruxArbMessageKeys`:
  every template-ARB key is read by an identifier in the parsed `lib/`, or
  retained with a reason; a stale retention is a finding.
- `cruxAuditRefAfterAwait` and `CruxRefAfterAwaitExemption`: a widget's
  `ref` used after an `await` with no `mounted` check in between, in a
  `ConsumerState` or a function taking a `WidgetRef`, closures included. An
  await in a branch that leaves by `return`/`throw`/`break`/`continue` does
  not count.
- `CruxGuardSource`, `CruxGuardFinding`, `CruxGuardResult`.
