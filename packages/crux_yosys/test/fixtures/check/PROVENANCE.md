# crux_yosys `check` fixtures: provenance

Inputs for `test/src/yosys_diagnostic_parser_test.dart`. Nothing here was
produced by this package. The expected files, lines and columns in the
tests are read off the RTL below, never off the parser.

## The RTL

Hand-written, one finding each:

- `comb_loop.v`: a combinational loop through two cells. `n1 = a & n2`
  (line 9) and `n2 = b | n1` (line 10); each right-hand side starts at
  column 15.
- `latch_incomplete.v`: `q` is assigned only when `en` is high, in the
  `always @*` that opens on line 7, so `proc` infers a latch for `q`.
- `latch_loop_int.v`: the `for` loop over `integer i` runs only when `en`
  is high, in the `always @*` that opens on line 8, so `proc` infers
  latches for the slices of `i`.
- `latch_loop.v`: a combinational loop through a latch. `n = a ^ q`
  (line 8, right-hand side at column 14) feeds the latch on `q`, which
  `proc` infers from the `always @*` that opens on line 9, column 3 and
  assigns `q` only when `en` is high; `q` is declared on line 5, column 15
  (`output reg  q`). Yosys lists the auto-named latch cell
  (`$auto$proc_dlatch.cc:<line>:proc_dlatch$<n>`) and a `wire` line among
  the loop's continuation lines.

## The transcripts

`<case>.stderr.txt` is Yosys's stderr, unedited, and `<case>.exit_code.txt`
its exit status. `versions.txt` holds what `yosys -V` printed:
Yosys 0.70+post (Homebrew, macOS arm64). Captured by running, from inside
this directory so the recorded paths are the bare file names, the script
shape the suite's Yosys runner builds plus the `check -assert` LintCrux's
Yosys check adds:

```
yosys -q -p 'read_verilog "<case>.v"; hierarchy -check -top <case>; proc; check -assert; write_json "<case>.json"'
```

The JSON output was discarded. `-q` sends the warnings to stderr, which is
the stream the parser reads. `comb_loop` and `latch_loop` exit 1
(`check -assert` found the loop); the two latch-only cases exit 0 (a latch
is a `proc` warning, not a `check` problem). `latch_loop` was captured
later with the same Yosys build and script; re-running the capture left the
other three transcripts byte-identical.

## The latch-warning transcripts (`*_logger*`)

`latch_incomplete_logger` and `latch_loop_logger` were captured with the
same Yosys build, from the same directory, with the script the runner
builds for a request that sets `warnOnLatchInference`: the statement
`logger -warn "Latch inferred"` added directly before `proc`.

```
yosys -q -p 'read_verilog "<case>.v"; hierarchy -check -top <case>; logger -warn "Latch inferred"; proc; check -assert; write_json "<case>.json"'
```

(`<case>` is `latch_incomplete` or `latch_loop`; the `_logger` suffix is
the transcript's name only.) Yosys 0.70 already prints the latch as a
warning, so each latch appears twice: the original warning, then the
logger's `Warning: Found log message matching -W regex:` with the original
line, `Warning: ` and all, on the line after it. Exit statuses as without
the logger (0 and 1). Re-running the plain `latch_loop` capture at the same
time left `latch_loop.stderr.txt` byte-identical.

`latch_incomplete_logger_0_52.stderr.txt` is typed by hand, not captured:
no Yosys 0.52 was available where the fixtures were made. It is what Yosys
0.52 (the Ubuntu package) prints for `latch_incomplete.v` under the same
script, taken from the transcript in the LintCrux issue that reported the
missing latch (lintcrux#81): 0.52 logs the latch inference as plain text,
which `-q` hides, so the only latch output is the logger's warning, its
second line the plain log message with no `Warning: ` prefix. The process
name and cell name are those of the 0.70 capture above, except the
`proc_dlatch.cc` line number, 432 in 0.52 as in the issue's transcript.

`latch_loop_logger_0_52.stderr.txt` (exit status 1) is typed the same way
for `latch_loop.v`: the logger's two lines for the latch, as above, then
the logic-loop warning, its indented continuation lines and the
`check -assert` summary exactly as in `latch_loop.stderr.txt`, `check`
reporting the loop as a warning on 0.52 as on 0.70 (lintcrux#81). The
latch cell in the loop listing carries 0.52's `proc_dlatch.cc:432` like
the logged message. The loop lines and the summary come after the latch
because `proc` runs before `check`.

## `windows_drive.stderr.txt`

Typed by hand, not captured: the `latch_incomplete` latch line followed by
the `comb_loop` transcript, with every bare file name replaced by the same
file under `C:\work\rtl\`. It is what the same run reports for sources on a
Windows drive, given that Yosys writes the path it was given into both the
process name and each `source:` span.
