#!/usr/bin/env bash
# Copyright 2026 Ferrite Engineering LLC
# SPDX-License-Identifier: Apache-2.0
#
# Regenerates the three iCE40 mapping cases written for this package (not
# copied from SimCrux): nextpnr/lut_named_ice40, nextpnr/ram_end_ice40 and
# nextpnr/mixed_init_ice40,
# with their synthesized designs under synthesized/ and their source
# elaborations under elaboration/. See PROVENANCE.md.
#
#   tool: yosys and nextpnr-ice40 on PATH (or YOSYS / NEXTPNR_ICE40 set)
#   bash regen_mapping_cases.sh <empty work directory>
#
# Each design is synthesized and elaborated from inside the work directory,
# so the recorded source paths are bare file names, then placed and routed
# with the same options as the copied path_ice40_met case. Machine paths in
# the report and the log are rewritten to <work>, <home> and <yosys-share>,
# as SimCrux's regenerator writes them; the synthesized design is reduced
# by synthesized/trim_design.py. Nothing else is edited.
set -euo pipefail

if [ $# -ne 1 ]; then
  echo "usage: $0 <empty work directory>" >&2
  exit 64
fi
yosys="${YOSYS:-yosys}"
nextpnr="${NEXTPNR_ICE40:-nextpnr-ice40}"
here="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$1"
work="$(cd "$1" && pwd -P)"

scrub() {
  sed -E \
    -e "s|$work|<work>|g" \
    -e "s|$HOME|<home>|g" \
    -e 's#[^ ":|]*/share/yosys/#<yosys-share>/#g' \
    "$1" > "$1.scrubbed"
  mv "$1.scrubbed" "$1"
}

# run_case <case> <design>
run_case() {
  local name="$1" design="$2"
  local dir="$work/$name"
  local dest="$here/nextpnr/$name"
  mkdir -p "$dir" "$dest"
  cp "$here/nextpnr/rtl/$design.v" "$dir/$design.v"
  ( cd "$dir"
    "$yosys" -q -p "read_verilog $design.v; synth_ice40 -top $design; write_json synth.json"
    "$yosys" -q -p "read_verilog $design.v; hierarchy -check -top $design; proc; write_json elab.json"
    set +e
    "$nextpnr" --up5k --package sg48 --json synth.json --freq 12 \
      --report report.json --detailed-timing-report --log pnr.log \
      > /dev/null 2>&1
    echo $? > exit_code.txt
    set -e
    grep 'Max frequency' pnr.log > max_frequency.txt || true
  )
  for f in report.json pnr.log exit_code.txt max_frequency.txt; do
    scrub "$dir/$f"
    cp "$dir/$f" "$dest/$f"
  done
  # Yosys records the share directory as it reached it (through its own
  # binary's bin/.. path); trim_design.py rewrites that exact prefix.
  local prefix
  prefix="$(grep -o -m 1 '[^"|]*/share/yosys' "$dir/synth.json")"
  prefix="${prefix%%$'\n'*}"
  python3 -I "$here/synthesized/trim_design.py" "$dir/synth.json" \
    "$here/synthesized/${design}_ice40.json" "$prefix"
  cp "$dir/elab.json" "$here/elaboration/$design.json"
}

run_case lut_named_ice40 lut_named
run_case ram_end_ice40 ram_end
run_case mixed_init_ice40 mixed_init

{
  echo "yosys: $("$yosys" -V)"
  echo "nextpnr-ice40: $("$nextpnr" --version 2>&1 | tail -n 1)"
  echo "nextpnr-ice40 binary: $(readlink "$(command -v "$nextpnr")" || command -v "$nextpnr")"
} > "$work/versions.txt"
echo "versions: $work/versions.txt"
