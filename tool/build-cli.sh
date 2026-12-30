#!/usr/bin/env bash
# Copyright 2026 Ferrite Engineering LLC
# SPDX-License-Identifier: Apache-2.0

#
# Build a product's headless command-line binary with `dart build cli`, copy
# the native library it loads into the bundle, and check that it runs.
#
#   tool/build-cli.sh [options] <package-dir> <entry-point> [output-dir]
#
#   <package-dir>   the Dart package to build in; its `pub get` has run
#   <entry-point>   relative to <package-dir>, e.g. bin/wavecrux.dart
#   [output-dir]    relative to <package-dir> unless absolute; default build/cli
#
# Options:
#   --native-crate DIR    a Rust cdylib crate (relative to <package-dir>) whose
#                         library the binary loads from the bundle's lib/
#   --native-name NAME    that library's base name: wellen_ffi is
#                         libwellen_ffi.dylib, libwellen_ffi.so or
#                         wellen_ffi.dll (required with --native-crate)
#   --native-from SUB     a directory under the crate's target/ to take the
#                         library from, tried in the order given (repeatable;
#                         default release). When none holds it, cargo builds
#                         target/release, and the script stops when there is
#                         no cargo.
#   --smoke ARGS          also run the binary with ARGS (split on spaces, run
#                         from <package-dir>); it must exit 0 (repeatable)
#   --smoke-licensed ARGS the same for a licensed command: exit 0, or 77
#                         (licence_error) on a build machine with no licence
#   -h, --help            this text
#
# The result is <output-dir>/bundle/: bin/<name> (bin/<name>.exe on Windows),
# where <name> is the entry point's file name without `.dart`, and a lib/ of
# native assets: the hook assets `dart build cli` emits, and the --native-name
# library when one is named. The binary is always run with --version and with
# --help, then with each --smoke and --smoke-licensed command.
#
# Why `dart build cli` and not `dart compile exe`: `dart compile` refuses to
# run while any package in the resolution declares a native build hook, and
# Flutter plugins a desktop app needs (objective_c, sqlite3) do, although the
# binary never loads them: resolution is per package, not per entry point.
# `dart build cli` compiles the same AOT executable and puts the hook assets
# in `bundle/lib/`.
#
# This is also a proof that the binary's import closure is Flutter-free: a
# `package:flutter/...` import anywhere in it fails the compile here.
#
# Each product keeps a thin `tool/build_cli.sh` that calls this with its own
# entry point, library and smoke commands, plus any check only it needs.
set -euo pipefail

usage() {
  # The comment block under the licence header, up to the first code line.
  awk 'NR > 5 && /^#/ { sub(/^# ?/, ""); print; next } NR > 5 { exit }' \
    "${BASH_SOURCE[0]}"
}

die() {
  echo "error: $*" >&2
  exit 1
}

NATIVE_CRATE=""
NATIVE_NAME=""
NATIVE_FROM=()
SMOKE=()
SMOKE_LICENSED=()
POSITIONAL=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --native-crate) NATIVE_CRATE="${2:?--native-crate needs a directory}"; shift 2 ;;
    --native-name) NATIVE_NAME="${2:?--native-name needs a name}"; shift 2 ;;
    --native-from) NATIVE_FROM+=("${2:?--native-from needs a directory}"); shift 2 ;;
    --smoke) SMOKE+=("${2:?--smoke needs arguments}"); shift 2 ;;
    --smoke-licensed) SMOKE_LICENSED+=("${2:?--smoke-licensed needs arguments}"); shift 2 ;;
    -h|--help) usage; exit 0 ;;
    --) shift; POSITIONAL+=("$@"); break ;;
    -*) echo "error: unknown option $1" >&2; usage >&2; exit 64 ;;
    *) POSITIONAL+=("$1"); shift ;;
  esac
done

if [[ ${#POSITIONAL[@]} -lt 2 || ${#POSITIONAL[@]} -gt 3 ]]; then
  usage >&2
  exit 64
fi
if [[ -n "$NATIVE_CRATE" && -z "$NATIVE_NAME" ]] || [[ -z "$NATIVE_CRATE" && -n "$NATIVE_NAME" ]]; then
  echo "error: --native-crate and --native-name go together" >&2
  exit 64
fi
if [[ ${#NATIVE_FROM[@]} -gt 0 && -z "$NATIVE_CRATE" ]]; then
  echo "error: --native-from needs --native-crate" >&2
  exit 64
fi
[[ ${#NATIVE_FROM[@]} -gt 0 ]] || NATIVE_FROM=(release)

PACKAGE_DIR="${POSITIONAL[0]}"
ENTRY="${POSITIONAL[1]}"
OUT_DIR="${POSITIONAL[2]:-build/cli}"

cd "$PACKAGE_DIR" || die "no package directory ${PACKAGE_DIR}"
[[ -f "$ENTRY" ]] || die "no entry point ${ENTRY} in $(pwd)"

NAME="$(basename "$ENTRY" .dart)"
case "$(uname -s)" in
  Darwin) EXT=""; LIB_PREFIX="lib"; LIB_SUFFIX=".dylib" ;;
  Linux) EXT=""; LIB_PREFIX="lib"; LIB_SUFFIX=".so" ;;
  MINGW*|MSYS*|CYGWIN*) EXT=".exe"; LIB_PREFIX=""; LIB_SUFFIX=".dll" ;;
  *) die "no CLI build for $(uname -s)" ;;
esac

# The native library first, so a bundle that would answer every command with
# an engine error is refused before the compile.
NATIVE_LIB=""
if [[ -n "$NATIVE_CRATE" ]]; then
  LIB_FILE="${LIB_PREFIX}${NATIVE_NAME}${LIB_SUFFIX}"
  echo "==> native library (${LIB_FILE})"
  for sub in "${NATIVE_FROM[@]}"; do
    if [[ -f "${NATIVE_CRATE}/target/${sub}/${LIB_FILE}" ]]; then
      NATIVE_LIB="${NATIVE_CRATE}/target/${sub}/${LIB_FILE}"
      break
    fi
  done
  if [[ -z "$NATIVE_LIB" ]]; then
    command -v cargo > /dev/null ||
      die "no ${LIB_FILE} built under ${NATIVE_CRATE}/target and no cargo to build it"
    echo "==> cargo build --release (${NATIVE_NAME})"
    cargo build --release --manifest-path "${NATIVE_CRATE}/Cargo.toml"
    NATIVE_LIB="${NATIVE_CRATE}/target/release/${LIB_FILE}"
    [[ -f "$NATIVE_LIB" ]] || die "cargo built no ${NATIVE_LIB}"
  fi
fi

echo "==> dart build cli -t ${ENTRY} -o ${OUT_DIR}"
dart build cli -t "$ENTRY" -o "$OUT_DIR"

BUNDLE="${OUT_DIR}/bundle"
BIN="${BUNDLE}/bin/${NAME}${EXT}"
[[ -x "$BIN" ]] || die "expected executable at ${BIN}"

if [[ -n "$NATIVE_LIB" ]]; then
  mkdir -p "${BUNDLE}/lib"
  cp "$NATIVE_LIB" "${BUNDLE}/lib/${LIB_FILE}"
  echo "    ${NATIVE_LIB} -> ${BUNDLE}/lib/${LIB_FILE}"
fi

# A binary that cannot print its own version and usage is not worth signing:
# this catches an AOT compile that succeeded and produced something that dies
# on `dart:ui` at startup.
echo "==> smoke test"
"$BIN" --version
"$BIN" --help > /dev/null
for args in ${SMOKE[@]+"${SMOKE[@]}"}; do
  read -r -a words <<< "$args"
  echo "    ${NAME} ${args}"
  "$BIN" "${words[@]}" > /dev/null
done
for args in ${SMOKE_LICENSED[@]+"${SMOKE_LICENSED[@]}"}; do
  read -r -a words <<< "$args"
  echo "    ${NAME} ${args}"
  rc=0
  "$BIN" "${words[@]}" > /dev/null || rc=$?
  if [[ $rc -ne 0 && $rc -ne 77 ]]; then
    die "${BIN} ${args} exited ${rc} (expected 0, or 77 without a licence)"
  fi
done

echo "==> built ${BIN}"
