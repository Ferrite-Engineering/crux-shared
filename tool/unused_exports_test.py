#!/usr/bin/env python3
# Copyright 2026 Ferrite Engineering LLC
# SPDX-License-Identifier: Apache-2.0

"""Tests for the golden reader in tool/unused-exports.py.

    python3 tool/unused_exports_test.py
"""

from __future__ import annotations

import importlib.util
import os
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location(
    "unused_exports", os.path.join(HERE, "unused-exports.py")
)
unused_exports = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(unused_exports)


def _read(text: str) -> list[tuple[str, str]]:
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "x.api.txt")
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)
        return unused_exports.exported_symbols(path)


class ExportLines(unittest.TestCase):
    def test_reexported_library_is_skipped(self) -> None:
        text = (
            "# header\n\n"
            "export package:flutter/material.dart\n"
            "class Foo\n"
        )
        self.assertEqual(_read(text), [("Foo", "class")])

    def test_export_with_combinator_is_skipped(self) -> None:
        text = (
            "export package:flutter_localizations/flutter_localizations.dart"
            " show GlobalWidgetsLocalizations\n"
            "get bar ->\n"
        )
        self.assertEqual(_read(text), [("bar", "variable")])

    def test_unknown_line_still_fails(self) -> None:
        with self.assertRaises(SystemExit):
            _read("import package:x/x.dart\n")


if __name__ == "__main__":
    unittest.main()
