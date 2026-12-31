# crux_flow test fixtures: provenance

Nothing under a `*.expected.*` name here was produced by this package. Every
expectation comes from the tool's own output read independently, from the
RTL by construction, or from upstream source read without running it.

## `nextpnr/` and `fusesoc/`

A copy of the SimCrux open core's place-and-route fixtures
(`verification/fixtures/flow/nextpnr/` and `verification/fixtures/flow/fusesoc/`
in the `simcrux` repository, commit `88b29a8`), which hold the full
provenance: regenerator, command lines and the weekly live re-check.
Three cases are not copies: `lut_named_ice40`, `ram_end_ice40` and
`mixed_init_ice40`, written here (see "The iCE40 mapping cases" below).
Copied here because this package's tests run in this repository's CI, which
has no SimCrux checkout. Refresh by copying again; never edit a capture by
hand.

What was copied, and what was left out:

- Per case: `report.json` (`--report --detailed-timing-report`), `pnr.log`
  (`--log`), `exit_code.txt`, `max_frequency.txt` (the `grep` of nextpnr's
  own `Max frequency` lines) and `verdict.expected.json`.
- `rtl/` (the designs) and `mapping.expected.json` (registers and lines
  written from `rtl/path_adder.v`, not from any tool).
- From the FuseSoC run of `servant` on iCEBreaker, made without `--report`:
  its nextpnr log as `fusesoc/next.log`, and `verdict.expected.json`.
- Left out: the synthesized designs (`netlist.json`, 0.25 to 1.7 MB each).
  Their `src` attributes lost the user span before each `|` in the
  capture's path rewrite, so `synthesized/` (below) is a fresh capture
  instead.

Tools: OSS CAD Suite tag `2026-10-21` (Yosys 0.70+186, nextpnr
0.11.1-77-g6b438a1c), and FuseSoC 2.4.7 with Edalize 0.6.8; `versions.txt`
in each directory holds the exact lines the tools printed. Captured
2026-10-21. Machine paths were rewritten to `<work>`, `<home>` and
`<yosys-share>` by the regenerator.

Where the expectations come from:

- `verdict.expected.json`: the PASS or FAIL on nextpnr's own last
  `Max frequency` line, the constraint the case was run with, and nextpnr's
  exit status, written by hand after reading that line.
- `mapping.expected.json`: written from the RTL. The only deep path between
  registers in `path_adder.v` is `sum_q <= src_a + src_b` (line 16).

Eleven cases: `rescreen_ice40`, `rescreen_ice40_dsp` and `rescreen_ecp5`
(an 8 by 8 multiplier into an accumulator, at 100 MHz), and
`path_<family>_met` (12 MHz) and `path_<family>_violated` (1000 MHz) for
`ice40`, `ecp5`, `gowin` and `gatemate`. The four families write one report
schema; GateMate adds a `clk-skew` segment type, Gowin has no `source`
segment, and GateMate cell names are opaque.

## `elaboration/` and `synthesized/`

Yosys's own output for the two designs in `nextpnr/rtl/`, made with the
same OSS CAD Suite build as the place-and-route fixtures (tag `2026-10-21`,
Yosys 0.70+186), run from inside `nextpnr/rtl/` so the recorded source
paths are the bare file names. Captured 2026-10-21.

- `elaboration/path_adder.json` and `elaboration/top.json`: the source
  elaboration, exactly the script the suite's Yosys runner builds:

  ```
  yosys -q -p 'read_verilog "path_adder.v"; hierarchy -check -top path_adder; proc; write_json "<out>"'
  yosys -q -p 'read_verilog "top.v"; hierarchy -check -top top; proc; write_json "<out>"'
  ```

  Unedited. A live test re-elaborates both with whatever `yosys` is on
  `PATH` and requires the same registers, lines and files.

- `elaboration/regfile.v`, `elaboration/regfile.json` and
  `elaboration/regfile_mem.json`: a four-word register file and a plain
  register, hand-written for the memory cases, elaborated with the Yosys
  on `PATH` when captured (Yosys 0.69+post, Homebrew), run from inside `elaboration/`
  so the recorded paths are the bare file name:

  ```
  yosys -q -p 'read_verilog regfile.v; hierarchy -check -top regfile; proc; write_json regfile.json'
  yosys -q -p 'read_verilog regfile.v; hierarchy -check -top regfile; proc; memory -nomap; write_json regfile_mem.json'
  ```

  Unedited. The first keeps the memory in the `memories` section (the
  suite's Yosys runner script); the second has it as a `$mem_v2` cell. The
  expected lines in `memory_registers_test.dart` are read off `regfile.v`.

- `synthesized/path_adder_ice40.json`: the iCE40 synthesis of
  `path_adder.v`,

  ```
  yosys -q -p 'read_verilog "path_adder.v"; synth_ice40 -top path_adder; write_json "<out>"'
  ```

  reduced by `synthesized/trim_design.py`, which keeps only the top module
  (dropping the cell-library black boxes) and, span by span after splitting
  each `src` attribute on `|`, replaces the Yosys share directory prefix
  with `<yosys-share>`:

  ```
  python3 -I trim_design.py <out> path_adder_ice40.json <oss-cad-suite>/libexec/../share/yosys
  ```

  Nothing else is changed. Splitting first matters: a prefix rewrite over
  the whole attribute string also swallows the user span before the `|`.

The mapping tests take every expectation from `nextpnr/mapping.expected.json`
(written from the RTL); these files are inputs only.

## The iCE40 mapping cases

`nextpnr/lut_named_ice40/`, `nextpnr/ram_end_ice40/` and
`nextpnr/mixed_init_ice40/`, with `synthesized/lut_named_ice40.json`,
`synthesized/ram_end_ice40.json`, `synthesized/mixed_init_ice40.json`,
`elaboration/lut_named.json`, `elaboration/ram_end.json` and
`elaboration/mixed_init.json`: written for the resolver's rules that a LUT
output never reads as a register, that a block RAM maps to its memory, and
that a declared register stored partly inverted is still a register. The
designs are `nextpnr/rtl/lut_named.v` (an accumulator that powers up all
ones, which iCE40 synthesis stores inverted, so the adder's LUT inputs mix
flip-flop and LUT outputs under one net name), `nextpnr/rtl/ram_end.v` (a
16-bit adder writing an inferred `SB_RAM40_4K`, so the worst path ends at
the RAM) and `nextpnr/rtl/mixed_init.v` (a one-hot `state` powering up
`4'b0001` beside a counter powering up `8'h05` in one always block, so the
declared net `state` holds an inverter LUT's output beside three flip-flop
outputs), all hand-written. `mixed_init_ice40` was added on 2026-12-31 with
the same tools; that run reproduced the other two cases byte for byte
except the runtimes in `pnr.log`, which were left as they were.

Made on macOS arm64 on 2026-12-29 with Homebrew's Yosys 0.70+post and
nextpnr-ice40 0.11.1 (formula revision `0.11.1_2`, which prints an empty
version string); `nextpnr/versions.txt` holds the lines they printed. The
regenerator is `regen_mapping_cases.sh` (beside this file):

```
bash regen_mapping_cases.sh <empty work directory>
```

Per design, from inside the work directory so the recorded paths are bare
file names:

```
yosys -q -p 'read_verilog <d>.v; synth_ice40 -top <d>; write_json synth.json'
yosys -q -p 'read_verilog <d>.v; hierarchy -check -top <d>; proc; write_json elab.json'
nextpnr-ice40 --up5k --package sg48 --json synth.json --freq 12 \
  --report report.json --detailed-timing-report --log pnr.log
```

`report.json`, `pnr.log`, `exit_code.txt` and `max_frequency.txt` have
machine paths rewritten as SimCrux's regenerator rewrites them; `synth.json`
is reduced by `synthesized/trim_design.py` as `path_adder_ice40.json` was;
`elab.json` is unedited. Two runs differ only in the runtimes `pnr.log`
prints. Each case's `verdict.expected.json` was written by hand from its
`max_frequency.txt`.

`nextpnr/mapping_ice40_cases.expected.json` holds the expectations:

- Lines from the RTL: `acc <= acc + src_a` is line 16 of `lut_named.v`,
  `src_a` and `acc` are declared on lines 12 and 13; in `ram_end.v` the
  memory `mem` is declared on line 15, `mem[waddr] <= src_a + src_b` is
  line 22, and `src_a` and `src_b` are declared on lines 10 and 11.
- The combinational nets on `lut_named_ice40`'s worst path that share a
  name with a flip-flop's output, read off `synth.json` with a short script
  over each cell's `connections` and `port_directions`: in
  `q_SB_LUT4_O_I3_SB_LUT4_O_I0_SB_LUT4_I3_O` bit 1 is an `SB_DFF`'s `Q` and
  bit 2 an `SB_LUT4`'s `O`; in `q_SB_LUT4_O_I3_SB_LUT4_O_I3` bits 0 and 1
  are `SB_DFF` outputs and bit 3 an `SB_CARRY`'s `CO`. Both nets carry the
  adder's span (line 16) in the report.
- The RAM cell's names: `mem.0.0` in `synth.json`, `mem.0.0_RAM` in the
  report.
- `rtl_registers`: every `reg` each design declares, read off the RTL
  (`src_a` and `acc` in `lut_named.v`; `src_a`, `src_b`, `waddr`, `raddr`,
  `mem` and `rdata` in `ram_end.v`). A register set read from either
  synthesized design names nothing outside its list.
- `worst_path_start` of `lut_named_ice40`: the report's worst
  register-to-register path starts at
  `q_SB_LUT4_O_I3_SB_LUT4_O_I0_SB_DFF_Q_D_SB_LUT4_O_LC`, which packs the
  `SB_DFF` `q_SB_LUT4_O_I3_SB_LUT4_O_I0_SB_DFF_Q`. Read off `synth.json`'s
  connections: that flip-flop's `D` is an `SB_LUT4` whose inputs are
  `src_a`'s bit 0 and an inverted copy of the flip-flop's own `Q`, under the
  adder's span (line 16), so it stores `acc[0]` inverted. `src_a`'s
  flip-flops load another `src_a` bit or `d` directly. The synthesized
  design keeps no net named `acc`, so the start may map to `acc` or to no
  register, never to another name.
- `acc_flip_flops` of `lut_named_ice40`: every `SB_DFF` in `synth.json`
  whose `Q` is not a bit of `src_a`, read off the connections with a short
  script. The RTL declares only `src_a` and `acc`, so each stores an `acc`
  bit, and resolving it may name `acc` or nothing, never `src_a`.
- `mixed_init_ice40`: `state` and `cnt` declared on lines 9 and 12 of
  `mixed_init.v`. `flip_flops` maps every `SB_DFF`/`SB_DFFE` of `synth.json`
  to the register it stores, read off the connections with a short script:
  a flip-flop whose `Q` is a bit of the net `state` or `cnt` (each carries
  its declaration span alone), or whose `Q` feeds a one-input `SB_LUT4`
  (`LUT_INIT` `0000000011111111`, an inverter) whose `O` is such a bit, or,
  for the two inverted `cnt` bits whose LUT output reaches no declared net
  (`cnt`'s bits 0 and 2 are `x` there), by counting: the RTL holds twelve
  register bits in twelve flip-flops, `state`'s four are accounted for, and
  `cnt`'s six direct ones leave its bits 0 and 2. `worst_path` is the
  report's first path, from the cell packing the inverted `state[0]`
  flip-flop to the one packing `cnt_SB_DFF_Q` (`cnt[7]`);
  `input_path_end` is where `go` arrives, `state_SB_DFFE_Q_2_DFFLC`,
  packing `state_SB_DFFE_Q_2` (`state[1]`).

## `librelane/`

A slim copy of the SimCrux open core's LibreLane fixtures
(`verification/fixtures/flow/librelane/` in the `simcrux` repository,
commit `115cbb9b`), whose `PROVENANCE.md` holds the full provenance: the
LibreLane releases (3.0.16 at `01ddb25`, 3.0.15 at `d7538ec`, each through
its own `shell.nix`), the open PDKs (sky130A, gf180mcuD and IHP sg13g2
through ciel at the versions both releases pin), the designs and
configurations, the regenerator and the weekly live re-run. Captured
2026-10-22 on macOS arm64.

Eight cases: on 3.0.16 `sky130A_met`, `sky130A_timing`, `sky130A_drc`,
`sky130A_antenna`, `sky130A_stopped`, `gf180mcuD_met` and `ihp-sg13g2_met`,
and on 3.0.15 `sky130A_met`. A ninth, 3.0.17 `sky130A_met`, is copied
from SimCrux's `3.0.17/sky130A_met` capture (LibreLane 3.0.17 at
`64ef808`, the same PDK versions, captured 2026-10-29 on Linux x64 by
SimCrux's weekly live workflow; SimCrux's `PROVENANCE.md` has the run).
Copied by a script that reads SimCrux's fixtures and writes these; the same
copy rerun over SimCrux's 3.0.16 `sky130A_met` and `sky130A_timing`
reproduces the committed files byte for byte, apart from line endings and
the `differs_by_platform` note SimCrux added to the timing case's
expectation afterwards. Per case:

- `case.expected.json` and `exit_code.txt`, unchanged. The expectations
  were written by hand from each configuration's intent and from
  LibreLane's records read with `jq` and `ls`, never by a reader.
- `run/flow.log`, `run/error.log`, `run/warning.log`,
  `run/final/metrics.json` and `run/final/metrics.csv`, unchanged.
- `run/resolved.json`: only the keys the readers read (`meta`, `PDK`,
  `STD_CELL_LIBRARY`, `DESIGN_NAME`, `CLOCK_PORT`, `CLOCK_PERIOD`, every
  `*VIOLATION_CORNERS`, every `ERROR_ON_*`, `WIRE_LENGTH_THRESHOLD`), values
  unchanged.
- Every step directory, with a zero-byte `config.json` (every step has
  one), a zero-byte `state_out.json` where the step wrote one (the readers
  key on its presence), and `runtime.txt` unchanged.
- The post-PnR STA step's corner directories with `max.rpt` and `min.rpt`:
  the nominal typical corner's listings unchanged for 3.0.16 `sky130A_met`,
  `sky130A_timing`, 3.0.15 `sky130A_met` and 3.0.17 `sky130A_met`,
  zero-byte placeholders for
  every other corner and case (as SimCrux trims them).
- `06-yosys-synthesis/path_adder.nl.v.json` (the synthesis sidecar),
  unchanged, for `sky130A_timing` only.

`librelane/mapping.expected.json` is SimCrux's, written from
`path_adder.v`: the worst register-to-register path starts at `src_a` or
`src_b` and ends at `sum_q`. The OpenSTA tests count paths and read slacks
from the listings with plain regular expressions, independently of the
reader.

## `metric_diff/`

Upstream LibreLane's own `compare` output, the oracle for `MetricDiff`.
`handbuilt/gold.metrics.json` and `handbuilt/new.metrics.json` are a pair
written by hand from the metric names and aggregators of LibreLane 3.0.16
`library.py` (no run data: the upstream librelane-metrics repository has no
licence, so nothing derived from it is here). Each `compare_py.<v>.md` is
what LibreLane 3.0.16 (`VERSION`), installed from its tag into a scratch
virtual environment, printed for

```
python -m librelane.common.metrics compare --table-verbosity <V> -f <filter> gold.metrics.json new.metrics.json
```

with `<V>` each of `CRITICAL`, `WORSE`, `CHANGED`, `ALL`, and the filter
`*` (`handbuilt/`) or `DEFAULT` (`handbuilt_default/`, the same pair).
Captured 2026-10-22. The regenerator is SimCrux's
`tool/flow/regen_metric_diff_parity.sh`; it writes only `compare_py.*.md`.

## `metrics/library-3.0.16.tsv`

The metric definitions of upstream LibreLane 3.0.16
(`librelane/common/metrics/library.py`, tag `3.0.16`, commit `01ddb25`),
extracted with Python's `ast` module from the source text without importing
or running it:

```
python3 -I -c "import ast,sys; t=ast.parse(open(sys.argv[1]).read()); ..." library.py
```

One row per `Metric(...)` call, in file order: name, `aggregator`,
`higher_is_better`, `critical`, `dont_aggregate`, each as written in the
source (`None` where the argument is absent). The package's own table is
held to it row by row.

## `metrics/upstream_vectors.json`

The inputs and expected outputs of upstream LibreLane's own unit tests for
`parse_metric_modifiers` and `aggregate_metrics`
(`test/common/test_common.py` at tag `3.0.16`), transcribed by hand.
