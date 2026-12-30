# Changelog

## 0.1.0

- `LibertyCell.pgPinDirections`: the `direction` each `pg_pin` declares
  (`input`, `output`, `inout`), kept by `withoutDetails()` and in the cache
  form (`pg_dir`).
- Initial release, lifted out of NetCrux: `LibertyParser`,
  `LibertyLibrary`, `LibertyCell`, `LibertyPort`, `LibertyStorage`,
  `LibertyParseException`, and the function grammar (`LibertyExpression`,
  `classifyLibertyFunction`, `LibertyGate`).
- The reader now also keeps, each with its source line: the library line,
  its simple and complex attributes (units, `nom_voltage`,
  `default_operating_conditions`, ...) and `operating_conditions` groups;
  each cell's line and simple attributes (`area`, `dont_use`,
  `cell_leakage_power`, ...) and its `leakage_power`, `statetable`,
  `ff_bank`, `latch_bank` and `test_cell` groups; every `pin`, `bus` and
  `bundle` as a `LibertyPin`, internal pins included, with all its simple
  attributes; every `pg_pin` as a `LibertyPgPin` (with its `direction`
  when declared); the `ff` or `latch`
  group's line and attribute lines; each duplicate cell with both lines;
  and whether the file was gzip-compressed.
- `withoutDetails()` on `LibertyLibrary`, `LibertyCell` and
  `LibertyStorage`: the interfaces and drawn data sheet only, whose JSON is
  the form NetCrux cached before the move.
- Unit getters in SI base units (`timeUnitSeconds`,
  `leakagePowerUnitWatts`, `capacitiveLoadUnitFarads`, ...), `null` for an
  absent or unreadable unit.
- Pure Dart; depends only on `package:meta`.
