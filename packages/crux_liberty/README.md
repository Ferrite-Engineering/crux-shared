# crux_liberty

The suite's Liberty (`.lib`) reader. It reads a standard-cell library in one
forward pass, plain or gzip-compressed, keeps each cell's interface and the
data-sheet attributes of the cell, its pins and its power pins with the line
each was declared on, and steps over the timing and power tables by counting
braces. Pure Dart, so a headless engine can use it.

```dart
import 'package:crux_liberty/crux_liberty.dart';

final library = LibertyParser.parseFile('sky130_fd_sc_hd__tt_025C_1v80.lib');
for (final cell in library.cells) {
  final y = cell.pin('Y');
  print('${cell.name} line ${cell.line}: ${y?.function} '
      '(parses: ${y?.functionExpression != null})');
}
print(library.leakagePowerUnitWatts); // 1e-9 for "1nW"
```

## Surface

| Symbol | Purpose |
|---|---|
| `LibertyParser` | `parseFile` (plain or gzip, decided by the content) and `parseString`. Throws `LibertyParseException` with the file and line. |
| `LibertyLibrary` | Name and line, every library attribute (`attributes`, `complexAttributes`) with lines, the corner (`nomVoltage`, `nomTemperature`, `defaultOperatingConditions`, `operatingConditions`), units as written and in SI base units, `isGzip`, `cells`, `duplicateCells`, `warnings`. |
| `LibertyCell` | The interface as a stub declares it (`ports`, `functions`, `clockPins`, `threeStatePins`, `pgPins`, `storage`, `stateNames` over every `ff` and `latch` group), and the data sheet: `line`, `attributes` with lines (`area`, `dontUse`, `cellLeakagePower`), `pins`, `pgPinDetails` and `groups` (`leakage_power`, `statetable`, `ff_bank`, `latch_bank`, `test_cell`). |
| `LibertyPort`, `LibertyPortDirection` | One stub port: scalar, power pin or bus. Internal pins are not ports. |
| `LibertyPin`, `LibertyPinDirection` | One `pin`, `bus` or `bundle` group as declared, internal pins included: direction, bus range, every simple attribute and its line (`function` and its parse, `three_state`, `clock`, `related_power_pin`, `related_ground_pin`, `capacitance`, `max_capacitance`, `max_fanout`), and member pins. |
| `LibertyPgPin` | One `pg_pin` with its `pg_type`, `voltage_name`, `direction`, every other attribute, and lines. |
| `LibertyGroup` | A small group read whole: arguments, attributes and their lines. |
| `LibertyStorage`, `LibertyStorageKind` | The single `ff` or `latch` group, its expressions and their lines. |
| `LibertyExpression` and its subclasses, `LibertyOperator` | The Boolean grammar of `function`, `next_state` and the like: `tryParse`, `variables`, `evaluate` over a truth-table row. |
| `classifyLibertyFunction`, `LibertyGate`, `maxClassifiedInputs` | Which simple gate a combinational function is, by its truth table. |

## What is read, and what is not

Every simple attribute of a `library`, `cell`, `pin`, `bus`, `bundle`,
`pg_pin`, `ff` and `latch` group is kept as text with its line; a few have
typed getters. Groups inside a pin (`timing`, `internal_power`) and every
library-level table template are skipped unread: they are nearly all of a
characterised library's bytes, and skipping them is what keeps a library of
hundreds of megabytes fast to read.

A cell declared twice keeps its first declaration; the second is recorded in
`duplicateCells` with both lines and as a warning.

## Interfaces only

The attribute maps, pins and lines are most of the model: many times the
JSON and several times the memory of the interfaces alone.
`LibertyLibrary.withoutDetails()` (and the same on `LibertyCell` and
`LibertyStorage`) keeps the path, name, warnings and each cell's `ports`,
`area`, `functions`, `clockPins`, `threeStatePins`, `pgPins`, `storage`
expressions, `stateNames` and `hasOtherStorage`, and drops the rest. A reader that keeps
libraries for a long time, caches them, or copies them between isolates,
and cites nothing, keeps that form: NetCrux's gate-level reader does.

## Exported on purpose

`LibertyPin`, `LibertyPinDirection`, `LibertyPgPin` and `LibertyGroup` carry
the attributes and lines that library and gate-level checks cite, and the
groups a cell-model generator reads; they are public for those consumers
even where the first consumer reads only `ports`.

## Why it is shared

It was NetCrux's, which reads a design's cell libraries to elaborate
gate-level netlists and draw their cells. Library lint and functional cell
models read the same files, and two readers of one format would disagree on
the first library one of them mis-reads.
