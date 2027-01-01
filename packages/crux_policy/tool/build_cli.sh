#!/usr/bin/env bash
# Copyright 2026 Ferrite Engineering LLC
# SPDX-License-Identifier: Apache-2.0

# Build the `crux-policy` administrator CLI.
#
# The ONE build of it: `.github/workflows/release-crux-policy.yml` calls this
# script rather than repeating the command, and `ci.yml` runs it on every push,
# so a release can never be the first time the binary was compiled, and a
# local build is the same build the release makes.
#
# What ships is ONE self-contained executable, so the build is
# `dart compile exe`, the SDK command whose output is a single file (the
# runtime with the compiled program embedded) on every platform. Not
# `dart build cli`: on Linux, the Dart in Flutter 3.50 makes its
# bundle/bin/<name> a launcher that loads the program from
# ../lib/libdartaot<name>.so, so the one file would be the bare Dart runtime
# (its `--version` prints the VM's version and exits 0). `dart compile exe`
# refuses a program whose dependencies declare a native build hook; this
# package is pure Dart and guarded to stay that way, so it has none.
#
# The file is written as `crux-policy` directly: that is the name every page
# and example types.
#
# Usage:
#   tool/build_cli.sh [output-dir] [extra `dart compile exe` flags...]
#
#   tool/build_cli.sh                                    # host platform
#   tool/build_cli.sh build/cli/linux-arm64 \
#     --target-os linux --target-arch arm64              # cross-compile
#
# Cross-compiling to Linux works from any host. macOS and Windows targets
# must be built on their own OS.
#
# The shippable file is:
#   <output-dir>/crux-policy        (crux-policy.exe for a Windows build)
set -euo pipefail

cd "$(dirname "$0")/.."

OUT_DIR="${1:-build/cli}"
shift || true

# A named target means a cross build: it cannot be run here.
CROSS=0
TARGET_OS=""
prev=""
for arg in "$@"; do
  if [[ "$prev" == "--target-os" ]]; then
    TARGET_OS="$arg"
  fi
  case "$arg" in
    --target-os=*) TARGET_OS="${arg#--target-os=}"; CROSS=1 ;;
    --target-os | --target-arch | --target-arch=*) CROSS=1 ;;
  esac
  prev="$arg"
done
if [[ -z "$TARGET_OS" && "${OS:-}" == "Windows_NT" ]]; then
  TARGET_OS="windows"
fi
EXE=""
if [[ "$TARGET_OS" == "windows" ]]; then
  EXE=".exe"
fi
SHIPPED="${OUT_DIR}/crux-policy${EXE}"

mkdir -p "${OUT_DIR}"
rm -f "${SHIPPED}"

echo "==> dart compile exe $* -o ${SHIPPED} bin/crux_policy.dart"
dart compile exe "$@" -o "${SHIPPED}" bin/crux_policy.dart

if [[ ! -f "${SHIPPED}" ]]; then
  echo "error: expected executable at ${SHIPPED}" >&2
  exit 1
fi
chmod +x "${SHIPPED}"

# Smoke-test a native build, always. Skipped ONLY when a target was named on
# the command line: deciding by "does it run" would let a broken native
# binary skip its own test. A cross-compiled binary is exercised by the
# release workflow, under emulation.
if [[ "$CROSS" == 1 ]]; then
  echo "==> cross-compiled (--target-*): smoke test left to the caller"
  echo "==> built ${SHIPPED}"
  exit 0
fi

# The proof is what the binary says, not that it exits 0: the bare Dart
# runtime also exits 0 for --version and --help. The expected answers are the
# published CLI contract (package README, release workflow): the version line
# names this package's pubspec version, --help prints the usage, and an
# unknown command is a usage error (64). A copy alone in an empty directory is
# what runs, so a file the binary needs beside it fails here.
VERSION="$(grep -m1 '^version:' pubspec.yaml | sed -E 's/^version:[[:space:]]*//; s/\+.*$//')"
if [[ -z "$VERSION" ]]; then
  echo "error: could not read the version from pubspec.yaml" >&2
  exit 1
fi

SMOKE_DIR="$(mktemp -d)"
BIN="${SMOKE_DIR}/crux-policy${EXE}"
cleanup() {
  rm -f "${BIN}"
  rmdir "${SMOKE_DIR}" 2> /dev/null || true
}
trap cleanup EXIT
cp "${SHIPPED}" "${BIN}"

fail() {
  echo "error: the shipped crux-policy does not run on its own: $*" >&2
  exit 1
}

echo "==> smoke test"
rc=0
got="$("${BIN}" --version)" || rc=$?
got="${got%$'\r'}"
echo "${got}"
if [[ "$rc" != 0 ]]; then
  fail "--version exited ${rc}"
fi
if [[ "$got" != "crux-policy ${VERSION}" ]]; then
  fail "--version printed '${got}', expected 'crux-policy ${VERSION}'"
fi

rc=0
usage="$("${BIN}" --help)" || rc=$?
if [[ "$rc" != 0 ]]; then
  fail "--help exited ${rc}"
fi
if [[ "$usage" != *"crux-policy init"* ]]; then
  fail "--help does not print the crux-policy usage"
fi

rc=0
"${BIN}" frobnicate > /dev/null 2>&1 || rc=$?
if [[ "$rc" != 64 ]]; then
  fail "an unknown command exited ${rc}, expected 64"
fi

echo "==> built ${SHIPPED}"
