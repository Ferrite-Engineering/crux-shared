#!/usr/bin/env bash
# Copyright 2026 Ferrite Engineering LLC
# SPDX-License-Identifier: Apache-2.0

#
# Fail when a CLI archive (or the directory about to become one) does not
# open flat, or lacks what its binary needs to run.
#
#   tool/check-cli-archive.sh --exe <path> [options] <archive-or-dir>...
#
# Options:
#   --exe PATH            the executable's path from the archive root, without
#                         the Windows .exe (bin/wavecrux, or lintcrux for an
#                         archive that holds the bare executable); required
#   --prefix NAME         each archive's file name starts with NAME, e.g.
#                         wavecrux-cli- (a directory is not checked for it)
#   --native-name NAME    lib/ holds that native library: libNAME.dylib,
#                         libNAME.so or NAME.dll (repeatable)
#   --license             a LICENSE file at the root (an open core's Apache-2.0
#                         travels with its binary)
#   --lib-refs            every ../lib/<file> the executable names is in lib/;
#                         the names are read out of the executable itself, so
#                         the check follows what `dart build cli` embedded.
#                         On Linux the executable is a launcher that loads the
#                         compiled program from lib/libdartaot<exe>.so; the
#                         names are then read out of that library as well
#   --lib-ref-required S  with --lib-refs: one of those names contains S, e.g.
#                         sqlite3 for a binary that reads SQLite
#   --count N             exactly N archives were given (a release step passes
#                         a glob, and an empty or doubled glob is a failure)
#   -h, --help            this text
#
# "Opens flat": every top-level entry is the executable's own top-level entry
# (bin, or the bare executable), lib or LICENSE. An archive whose payload sits
# under one staging folder (a `ditto --keepParent` zip opens into oc/) fails,
# as does anything else at the root.
#
# Each archive's entries are listed into the log first. Accepts .zip, .tar.gz
# and a directory. Exit 0 when every archive passes, 1 when one fails (each
# problem printed as a GitHub Actions ::error:: line), 64 on a usage error.
#
# The work is done by the Python standard library, so it runs unchanged on the
# macOS, Linux and Windows release hosts (`python3`, or `python` where that is
# the only name). Output is ASCII only: a Windows runner's console is cp1252.
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  awk 'NR > 5 && /^#/ { sub(/^# ?/, ""); print; next } NR > 5 { exit }' \
    "${BASH_SOURCE[0]}"
  exit 0
fi

PY=python3
if ! python3 -c 'import sys' > /dev/null 2>&1; then PY=python; fi

exec "$PY" - "$@" << 'PY'
import argparse
import os
import re
import sys
import tarfile
import zipfile
from pathlib import Path


class Usage(argparse.ArgumentParser):
    def error(self, message):
        self.print_usage(sys.stderr)
        print(f"check-cli-archive.sh: error: {message}", file=sys.stderr)
        sys.exit(64)


LIB_REF = re.compile(rb"\.\.[/\\]lib[/\\][A-Za-z0-9._+-]+")

# On Linux `dart build cli` makes the executable a launcher that loads the
# compiled program from ../lib/libdartaot<name>.so, a format string
# ("../lib/libdartaot%s.so") that LIB_REF cuts at the "%". The hook assets
# (libsqlite3) are then named inside that library, not in the executable.
AOT_PREFIX = "libdartaot"


def lib_refs_of(data):
    return {m.decode("ascii") for m in LIB_REF.findall(data)}


def normalise(entry):
    entry = entry.replace("\\", "/")
    while entry.startswith("./"):
        entry = entry[2:]
    entry = entry.rstrip("/")
    if not entry or entry == ".":
        return None
    # macOS metadata, never part of the payload.
    if entry.startswith("__MACOSX") or entry.rsplit("/", 1)[-1].startswith("._"):
        return None
    return entry


class Payload:
    """The entries of an archive or a directory, and a way to read one."""

    def __init__(self, path):
        self.path = path
        self.name = path.name
        self._raw = {}
        if path.is_dir():
            self.kind = "dir"
            for root, dirs, files in os.walk(path):
                for item in dirs + files:
                    full = Path(root) / item
                    rel = normalise(full.relative_to(path).as_posix())
                    if rel is not None:
                        self._raw[rel] = full
        elif path.name.endswith(".zip"):
            self.kind = "zip"
            with zipfile.ZipFile(path) as z:
                for raw in z.namelist():
                    rel = normalise(raw)
                    if rel is not None:
                        self._raw[rel] = raw
        elif path.name.endswith(".tar.gz"):
            self.kind = "tar"
            with tarfile.open(path, "r:gz") as t:
                for raw in t.getnames():
                    rel = normalise(raw)
                    if rel is not None:
                        self._raw[rel] = raw
        else:
            raise ValueError(f"{path.name}: not a .zip, a .tar.gz or a directory")
        self.entries = sorted(self._raw)

    def read(self, entry):
        raw = self._raw[entry]
        if self.kind == "dir":
            return Path(raw).read_bytes()
        if self.kind == "zip":
            with zipfile.ZipFile(self.path) as z:
                return z.read(raw)
        with tarfile.open(self.path, "r:gz") as t:
            member = t.extractfile(raw)
            return member.read() if member else b""


def problems(payload, args):
    name = payload.name
    listed = payload.entries
    if not listed:
        return [f"{name}: the archive is empty"]
    found = []
    present = set(listed)

    exe_top = args.exe.split("/", 1)[0]
    allowed = {exe_top, "lib", "LICENSE"}
    if "/" not in args.exe:
        allowed.add(f"{args.exe}.exe")
    tops = {entry.split("/", 1)[0] for entry in listed}
    extra = sorted(tops - allowed)
    if extra:
        nested = [entry for entry in listed if "/" in entry]
        if len(tops) == 1 and nested:
            found.append(
                f"{name}: everything is under one top-level folder, {extra[0]}/ "
                "(the archive must open flat)"
            )
        else:
            found.append(
                f"{name}: the archive root holds {', '.join(extra)}; it must open "
                f"flat into {', '.join(sorted(allowed))}"
            )

    if args.prefix and payload.kind != "dir" and not name.startswith(args.prefix):
        found.append(f"{name}: not a CLI archive name this check knows (expected {args.prefix}...)")

    exe = None
    for candidate in (args.exe, f"{args.exe}.exe"):
        if candidate in present:
            exe = candidate
            break
    if exe is None:
        found.append(f"{name}: no {args.exe} at the archive root")

    for lib in args.native_name:
        names = (f"lib/lib{lib}.dylib", f"lib/lib{lib}.so", f"lib/{lib}.dll")
        if not any(n in present for n in names):
            found.append(
                f"{name}: no {lib} library in lib/ (every command that opens a "
                "file would fail)"
            )

    if args.license and "LICENSE" not in present:
        found.append(f"{name}: no LICENSE (the open core's Apache-2.0 travels with it)")

    if (args.lib_refs or args.lib_ref_required) and exe is not None:
        refs = lib_refs_of(payload.read(exe))
        launcher = {r for r in refs if re.split(r"[/\\]", r)[-1] == AOT_PREFIX}
        aot_missing = False
        if launcher:
            refs -= launcher
            stem = exe.rsplit("/", 1)[-1]
            if stem.endswith(".exe"):
                stem = stem[: -len(".exe")]
            aot = f"lib/{AOT_PREFIX}{stem}.so"
            if aot in present:
                print(f"   ok: {exe} loads {aot}")
                refs |= lib_refs_of(payload.read(aot))
            else:
                found.append(f"{name}: {exe} loads ../{aot}, which is not in lib/")
                aot_missing = True
        refs = sorted(refs)
        if not refs and aot_missing:
            pass
        elif not refs:
            found.append(
                f"{name}: {exe} names no ../lib/ native library; the check "
                "cannot tell what it needs"
            )
        else:
            if args.lib_ref_required and not any(args.lib_ref_required in r for r in refs):
                found.append(
                    f"{name}: {exe} names no {args.lib_ref_required} library under "
                    f"../lib/ (it names {', '.join(refs)})"
                )
            for ref in refs:
                lib = re.split(r"[/\\]", ref)[-1]
                if f"lib/{lib}" in present:
                    print(f"   ok: {exe} loads lib/{lib}")
                else:
                    found.append(f"{name}: {exe} loads ../lib/{lib}, which is not in lib/")
    return found


def main(argv):
    parser = Usage(prog="check-cli-archive.sh", add_help=False)
    parser.add_argument("--exe", required=True)
    parser.add_argument("--prefix")
    parser.add_argument("--native-name", action="append", default=[])
    parser.add_argument("--license", action="store_true")
    parser.add_argument("--lib-refs", action="store_true")
    parser.add_argument("--lib-ref-required")
    parser.add_argument("--count", type=int)
    parser.add_argument("archives", nargs="*")
    args = parser.parse_args(argv)
    if args.exe.startswith("/") or args.exe.endswith(".exe") or not args.exe:
        parser.error("--exe is a path from the archive root, without .exe")

    failures = []
    if args.count is not None and len(args.archives) != args.count:
        failures.append(
            f"expected {args.count} CLI archive(s), found {len(args.archives)}: "
            f"{' '.join(args.archives) or 'none'}"
        )
    elif not args.archives:
        parser.error("no archive given")

    for arg in args.archives:
        path = Path(arg)
        print(f"{path.name}:")
        try:
            payload = Payload(path)
            for entry in payload.entries:
                print(f"   {entry}")
            failures.extend(problems(payload, args))
        except (OSError, ValueError, KeyError, zipfile.BadZipFile, tarfile.TarError) as error:
            failures.append(f"{path.name}: {error}")
    for failure in failures:
        print(f"::error::{failure}")
    if failures:
        return 1
    print(f"{len(args.archives)} CLI archive(s) open flat, each with what its binary needs.")
    return 0


sys.exit(main(sys.argv[1:]))
PY
