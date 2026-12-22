#!/usr/bin/env python3
# Copyright 2026 Ferrite Engineering LLC
# SPDX-License-Identifier: Apache-2.0
"""Move Flutter packages off package:flutter/material.dart onto crux_material.

usage: tool/migrate-to-crux-material.py <crux_material path, relative to each package> <package-dir> [...]

  e.g. from a product repo root:
    python3 crux-shared/tool/migrate-to-crux-material.py crux-shared/packages/crux_material .

For each package dir:
  * rewrites `import 'package:flutter/material.dart'` (any combinators) to
    `import 'package:crux_material/crux_material.dart'`
  * rewrites GlobalMaterialLocalizations.delegate / GlobalCupertinoLocalizations.delegate
    to the crux_material_localizations constants and adds that import
  * adds crux_material to dependencies (used under lib/ or bin/) or
    dev_dependencies (test-only), in sorted position
Nested checkouts (submodules) are skipped. Prints the files it touched. Does not reorder imports: run
`dart fix --apply --code=directives_ordering` afterwards.
"""
import os
import re
import sys

IMPORT_RE = re.compile(r"^import 'package:flutter/material\.dart'", re.M)
NEW_IMPORT = "import 'package:crux_material/crux_material.dart'"
L10N_IMPORT = "import 'package:crux_material/crux_material_localizations.dart';"
SKIP_DIRS = {'.dart_tool', 'build', '.git', 'crux-shared', 'crux-shared-pro', 'crux_material'}


def dart_files(root):
    for dirpath, dirnames, filenames in os.walk(root):
        # A nested checkout (a submodule: the open core inside a Pro overlay)
        # is its own repository and is migrated on its own.
        dirnames[:] = [
            d for d in dirnames
            if d not in SKIP_DIRS and not d.startswith('.')
            and not os.path.exists(os.path.join(dirpath, d, '.git'))
        ]
        for f in filenames:
            if f.endswith('.dart') and not f.endswith('.g.dart') and not f.endswith('.freezed.dart'):
                yield os.path.join(dirpath, f)


def add_import_after_first_import(src, line):
    if line in src:
        return src
    m = re.search(r"^import .*?;\n", src, re.M | re.S)
    if not m:
        return line + '\n' + src
    return src[:m.start()] + line + '\n' + src[m.start():]


def migrate_file(path):
    src = open(path, encoding='utf-8').read()
    orig = src
    src = IMPORT_RE.sub(NEW_IMPORT, src)
    uses_l10n = False
    if 'GlobalMaterialLocalizations.delegate' in src or 'GlobalCupertinoLocalizations.delegate' in src:
        src = src.replace('GlobalMaterialLocalizations.delegates', 'cruxSdkLocalizationsDelegates')
        src = src.replace('GlobalMaterialLocalizations.delegate', 'cruxMaterialLocalizationsDelegate')
        src = src.replace('GlobalCupertinoLocalizations.delegate', 'cruxCupertinoLocalizationsDelegate')
        uses_l10n = True
        src = add_import_after_first_import(src, L10N_IMPORT)
        # flutter_localizations stays only if the file still names something
        # crux_material_localizations does not re-export.
        rest = re.sub(r"^import .*?;\n", '', src, flags=re.M | re.S)
        others = re.findall(r'\bGlobal\w+Localizations\b|\bkMaterialSupportedLanguages\b|\bkCupertinoSupportedLanguages\b|\bkWidgetsSupportedLanguages\b|\bMaterialLocalization[A-Z]\w*|\bCupertinoLocalization[A-Z]\w*', rest)
        others = [o for o in others if o != 'GlobalWidgetsLocalizations']
        if not others:
            src = re.sub(r"^import 'package:flutter_localizations/flutter_localizations\.dart';\n", '', src, flags=re.M)
    if src != orig:
        open(path, 'w', encoding='utf-8').write(src)
        return True, uses_l10n
    return False, False


def add_dependency(pubspec, section, rel_path):
    lines = open(pubspec, encoding='utf-8').read().split('\n')
    text = '\n'.join(lines)
    if re.search(r'^  crux_material:', text, re.M):
        return False
    try:
        start = lines.index(section + ':')
    except ValueError:
        # Create the section at the end.
        if lines and lines[-1] == '':
            lines.pop()
        lines += ['', section + ':', '  crux_material:', '    path: ' + rel_path, '']
        open(pubspec, 'w', encoding='utf-8').write('\n'.join(lines))
        return True
    end = start + 1
    while end < len(lines) and (lines[end] == '' or lines[end].startswith(' ') or lines[end].startswith('#')):
        if lines[end].startswith('#') :
            break
        end += 1
    insert_at = None
    for i in range(start + 1, end):
        m = re.match(r'^  ([A-Za-z0-9_]+):', lines[i])
        if m and m.group(1) > 'crux_material':
            j = i
            while j - 1 > start and lines[j - 1].startswith('  #'):
                j -= 1
            insert_at = j
            break
    if insert_at is None:
        insert_at = end
        while insert_at - 1 > start and lines[insert_at - 1] == '':
            insert_at -= 1
    lines[insert_at:insert_at] = ['  crux_material:', '    path: ' + rel_path]
    open(pubspec, 'w', encoding='utf-8').write('\n'.join(lines))
    return True


def main():
    rel = sys.argv[1]
    for pkg in sys.argv[2:]:
        lib_use = test_use = False
        for f in dart_files(pkg):
            changed, _ = migrate_file(f)
            src = open(f, encoding='utf-8').read()
            if 'package:crux_material/' in src:
                relf = os.path.relpath(f, pkg)
                if relf.startswith('lib' + os.sep) or relf.startswith('bin' + os.sep):
                    lib_use = True
                else:
                    test_use = True
            if changed:
                print('  rewrote', f)
        pubspec = os.path.join(pkg, 'pubspec.yaml')
        if lib_use:
            if add_dependency(pubspec, 'dependencies', rel):
                print('  dep', pubspec)
        elif test_use:
            if add_dependency(pubspec, 'dev_dependencies', rel):
                print('  dev dep', pubspec)


if __name__ == '__main__':
    main()
