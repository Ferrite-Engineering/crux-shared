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
the stream the parser reads. `comb_loop` exits 1 (`check -assert` found the
loop); the two latch cases exit 0 (a latch is a `proc` warning, not a
`check` problem).

## `windows_drive.stderr.txt`

Typed by hand, not captured: the `latch_incomplete` latch line followed by
the `comb_loop` transcript, with every bare file name replaced by the same
file under `C:\work\rtl\`. It is what the same run reports for sources on a
Windows drive, given that Yosys writes the path it was given into both the
process name and each `source:` span.
