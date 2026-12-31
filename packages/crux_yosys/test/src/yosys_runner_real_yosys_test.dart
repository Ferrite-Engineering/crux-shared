// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';

import 'package:crux_yosys/crux_yosys.dart';
import 'package:test/test.dart';

/// Whether a real `yosys` can be spawned on this machine.
bool _yosysOnPath() {
  try {
    return Process.runSync('yosys', <String>['-V']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void main() {
  final skip = _yosysOnPath() ? false : 'yosys is not on PATH';

  late Directory tempDir;
  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('crux_yosys_real_');
  });
  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test(
    'include paths and defines reach a real Yosys, spaces and all',
    () async {
      // The include directory and the source both sit under a folder whose
      // name has a space. The header gives WIDTH_A; EXTRA comes from a
      // define with no default, so a define that never applied fails the
      // elaboration instead of passing silently.
      final root = Directory('${tempDir.path}/Getting Started')..createSync();
      final include = Directory('${root.path}/include files')..createSync();
      File('${include.path}/defs.vh').writeAsStringSync('`define WIDTH_A 4\n');
      final source = File('${root.path}/rtl top.v')
        ..writeAsStringSync(
          '`include "defs.vh"\n'
          'module t(output [`WIDTH_A + `EXTRA - 1:0] y);\n'
          '  assign y = 0;\n'
          'endmodule\n',
        );

      final result = await YosysRunner(tempDirectory: tempDir).run(
        YosysRunRequest(
          sources: <YosysSourceFile>[YosysSourceFile(source.path)],
          defines: const <String>['EXTRA=2'],
          includePaths: <String>[include.path],
        ),
      );

      expect(
        result,
        isA<YosysRunSuccess>(),
        reason: result is YosysRunFailure ? result.stderr : '',
      );
      final json =
          jsonDecode(
                (result as YosysRunSuccess).rawJson,
              )
              as Map<String, Object?>;
      final modules = json['modules']! as Map<String, Object?>;
      final t = modules['t']! as Map<String, Object?>;
      final ports = t['ports']! as Map<String, Object?>;
      final y = ports['y']! as Map<String, Object?>;
      expect(y['bits'], hasLength(6));
      // The per-run link directory is removed with the run.
      expect(tempDir.listSync().where((e) => e.path.endsWith('.inc')), isEmpty);
    },
    skip: skip,
  );

  test(
    'the formal read keeps an assertion the default read refuses',
    () async {
      final source = File('${tempDir.path}/p.v')
        ..writeAsStringSync(
          'module p(input clk, input a);\n'
          '  always @(posedge clk) assert (a == a);\n'
          'endmodule\n',
        );
      final runner = YosysRunner(tempDirectory: tempDir);
      final plain = await runner.run(
        YosysRunRequest(
          sources: [YosysSourceFile(source.path)],
          topModule: 'p',
        ),
      );
      expect(plain, isA<YosysRunFailure>());
      final formal = await runner.run(
        YosysRunRequest(
          sources: [YosysSourceFile(source.path)],
          topModule: 'p',
          frontend: YosysFrontend.verilogFormal,
        ),
      );
      expect(
        formal,
        isA<YosysRunSuccess>(),
        reason: formal is YosysRunFailure ? formal.stderr : '',
      );
      // Yosys 0.6x writes an assertion as a `$check` cell of flavour
      // `assert`; older releases as `$assert`. Either is the assertion kept.
      final json = (formal as YosysRunSuccess).rawJson;
      expect(
        json.contains(r'"type": "$assert"') ||
            json.contains('"FLAVOR": "assert"'),
        isTrue,
      );
    },
    skip: skip,
  );

  test(
    'a script reads a Liberty library before the gate-level design',
    () async {
      final lib = File('${tempDir.path}/cells.lib')
        ..writeAsStringSync('''
library (cells) {
  cell (INVX1) {
    area : 1;
    pin (A) { direction : input; }
    pin (Y) { direction : output; function : "!A"; }
  }
}
''');
      final netlist = File('${tempDir.path}/top.nl.v')
        ..writeAsStringSync(
          'module top(input a, output y);\n'
          '  INVX1 u0 (.A(a), .Y(y));\n'
          'endmodule\n',
        );
      final result = await YosysRunner(tempDirectory: tempDir).runScript(
        YosysScriptRequest(
          commands: [
            YosysScriptCommands.readLiberty(lib.path),
            YosysScriptCommands.readVerilog([netlist.path]),
            YosysScriptCommands.hierarchy('top'),
          ],
        ),
      );
      expect(
        result,
        isA<YosysRunSuccess>(),
        reason: result is YosysRunFailure ? result.stderr : '',
      );
      final json =
          jsonDecode((result as YosysRunSuccess).rawJson)
              as Map<String, Object?>;
      final modules = json['modules']! as Map<String, Object?>;
      final cell = modules['INVX1']! as Map<String, Object?>;
      final attributes = cell['attributes']! as Map<String, Object?>;
      expect(attributes.containsKey('blackbox'), isTrue);
      final top = modules['top']! as Map<String, Object?>;
      final cells = top['cells']! as Map<String, Object?>;
      expect((cells['u0']! as Map<String, Object?>)['type'], 'INVX1');
      expect(
        tempDir.listSync().where((e) => e.path.endsWith('.json')),
        isEmpty,
      );
    },
    skip: skip,
  );

  test(
    'allowUndefinedModules keeps instances of a module no source defines',
    () async {
      final source = File('${tempDir.path}/top.v')
        ..writeAsStringSync(
          'module top(input a, output y);\n'
          '  wire n;\n'
          "  INV u1 (.A(a), .Y(n), .VDD(1'b1));\n"
          '  BUF u2 (n, y);\n'
          'endmodule\n',
        );
      final request = YosysRunRequest(
        sources: <YosysSourceFile>[YosysSourceFile(source.path)],
        topModule: 'top',
      );
      final runner = YosysRunner(tempDirectory: tempDir);

      // By default `hierarchy -check` refuses the design.
      final checked = await runner.run(request);
      expect(checked, isA<YosysRunFailure>());
      expect(
        checked.stderr + checked.stdout,
        contains('is not part of the design'),
      );

      final result = await runner.run(
        YosysRunRequest(
          sources: request.sources,
          topModule: 'top',
          allowUndefinedModules: true,
        ),
      );
      expect(
        result,
        isA<YosysRunSuccess>(),
        reason: result is YosysRunFailure ? result.stderr : '',
      );
      final json =
          jsonDecode((result as YosysRunSuccess).rawJson)
              as Map<String, Object?>;
      final modules = json['modules']! as Map<String, Object?>;
      expect(modules.keys, <String>['top']);
      final top = modules['top']! as Map<String, Object?>;
      final cells = top['cells']! as Map<String, Object?>;
      final u1 = cells['u1']! as Map<String, Object?>;
      final u2 = cells['u2']! as Map<String, Object?>;
      expect(u1['type'], 'INV');
      expect(u1.containsKey('port_directions'), isFalse);
      expect(
        (u1['connections']! as Map<String, Object?>).keys,
        unorderedEquals(<String>['A', 'Y', 'VDD']),
      );
      // Positional connections are numbered.
      expect(
        (u2['connections']! as Map<String, Object?>).keys,
        unorderedEquals(<String>[r'$1', r'$2']),
      );
    },
    skip: skip,
  );

  test(
    'libertyFiles make the cells black boxes a checked hierarchy accepts, '
    'without their pg_pins',
    () async {
      final library = File('${tempDir.path}/std cells.lib')
        ..writeAsStringSync('''
library (fx) {
  cell (INV) {
    pg_pin (VPWR) { pg_type : primary_power ; }
    pg_pin (VGND) { pg_type : primary_ground ; }
    pin (A) { direction : input ; }
    pin (Y) { direction : output ; function : "!A" ; }
  }
}
''');
      final netlist = File('${tempDir.path}/top.v')
        ..writeAsStringSync(
          'module top(input a, output y);\n'
          '  INV u1 (.A(a), .Y(y));\n'
          'endmodule\n',
        );
      final powered = File('${tempDir.path}/powered.v')
        ..writeAsStringSync(
          'module top(input a, input VPWR, input VGND, output y);\n'
          '  INV u1 (.A(a), .Y(y), .VPWR(VPWR), .VGND(VGND));\n'
          'endmodule\n',
        );
      final runner = YosysRunner(tempDirectory: tempDir);

      // Without the library the cell is unknown.
      final unknown = await runner.run(
        YosysRunRequest(
          sources: <YosysSourceFile>[YosysSourceFile(netlist.path)],
          topModule: 'top',
        ),
      );
      expect(unknown, isA<YosysRunFailure>());

      final result = await runner.runKeepingJson(
        YosysRunRequest(
          sources: <YosysSourceFile>[YosysSourceFile(netlist.path)],
          topModule: 'top',
          libertyFiles: <String>[library.path],
        ),
      );
      expect(
        result,
        isA<YosysRunSuccess>(),
        reason: result is YosysRunFailure ? result.stderr : '',
      );
      final jsonFile = File((result as YosysRunSuccess).jsonPath!);
      final json =
          jsonDecode(jsonFile.readAsStringSync()) as Map<String, Object?>;
      jsonFile.deleteSync();
      final modules = json['modules']! as Map<String, Object?>;
      final inv = modules['INV']! as Map<String, Object?>;
      expect(
        (inv['ports']! as Map<String, Object?>).keys,
        unorderedEquals(<String>['A', 'Y']),
      );

      final rejected = await runner.run(
        YosysRunRequest(
          sources: <YosysSourceFile>[YosysSourceFile(powered.path)],
          topModule: 'top',
          libertyFiles: <String>[library.path],
        ),
      );
      expect(rejected, isA<YosysRunFailure>());
      expect(
        rejected.stderr + rejected.stdout,
        contains('does not have a port named'),
      );
    },
    skip: skip,
  );

  // Whether this Yosys warns on a latch by itself (0.70) or only logs it
  // (0.52), the latch warning gives exactly one diagnostic, at the process
  // that infers it.
  test(
    'warnOnLatchInference reports each latch once on this Yosys',
    () async {
      // Line 3 opens the process; `q` keeps its value when `en` is low.
      final source = File('${tempDir.path}/latch.v')
        ..writeAsStringSync(
          'module latch(input en, input d, output reg q);\n'
          '  // one latch\n'
          '  always @* begin\n'
          '    if (en) q = d;\n'
          '  end\n'
          'endmodule\n',
        );
      final result = await YosysRunner(tempDirectory: tempDir).run(
        YosysRunRequest(
          sources: <YosysSourceFile>[YosysSourceFile(source.path)],
          topModule: 'latch',
          warnOnLatchInference: true,
        ),
      );
      expect(
        result,
        isA<YosysRunSuccess>(),
        reason: result is YosysRunFailure ? result.stderr : '',
      );
      final diagnostics = const YosysDiagnosticParser().parse(result.stderr);
      final latch = diagnostics.single;
      expect(latch.severity, YosysDiagnosticSeverity.warning);
      expect(latch.message, startsWith('Latch inferred for signal'));
      expect(latch.filePath, source.path);
      expect(latch.line, 3);
    },
    skip: skip,
  );

  test(
    'a write_json snapshot under a path with white space is written, beside '
    'the final one',
    () async {
      final spaced = Directory('${tempDir.path}/Jane Doe/tmp')
        ..createSync(recursive: true);
      final source = File('${tempDir.path}/top.v')
        ..writeAsStringSync(
          'module top(input clk, input d, output reg q);\n'
          '  always @(posedge clk) q <= d;\n'
          'endmodule\n',
        );
      final snapshot = '${spaced.path}/snapshot.json';
      final result = await YosysRunner(tempDirectory: spaced).run(
        YosysRunRequest(
          sources: <YosysSourceFile>[YosysSourceFile(source.path)],
          topModule: 'top',
          extraCommands: <String>[
            YosysScriptCommands.writeJson(snapshot),
            'flatten',
          ],
        ),
      );
      expect(
        result,
        isA<YosysRunSuccess>(),
        reason: result is YosysRunFailure ? result.stderr : '',
      );
      final written = File(snapshot);
      expect(written.existsSync(), isTrue);
      final json =
          jsonDecode(written.readAsStringSync()) as Map<String, Object?>;
      expect((json['modules']! as Map<String, Object?>).keys, contains('top'));
    },
    skip: skip,
  );

  final slang = skip == false && _yosysHasSlang()
      ? false
      : 'this yosys has no yosys-slang';

  test(
    'blackboxVerilogFiles let yosys-slang read an instance of a module no '
    'source defines, as a cell of its own type with named connections',
    () async {
      final stubs = File('${tempDir.path}/prims.v')
        ..writeAsStringSync(
          '(* blackbox *) module VENDOR_BUF(input I, output O);\n'
          'endmodule\n',
        );
      final source = File('${tempDir.path}/top.sv')
        ..writeAsStringSync(
          'module top(input a, output y);\n'
          '  VENDOR_BUF u0 (.I(a), .O(y));\n'
          'endmodule\n',
        );
      YosysRunRequest request({List<String> stubFiles = const <String>[]}) =>
          YosysRunRequest(
            sources: <YosysSourceFile>[
              YosysSourceFile.systemVerilog(source.path),
            ],
            topModule: 'top',
            frontend: YosysFrontend.slang,
            allowUndefinedModules: true,
            blackboxVerilogFiles: stubFiles,
          );
      final runner = YosysRunner(tempDirectory: tempDir);

      // The unknown module is refused without a definition.
      expect(await runner.run(request()), isA<YosysRunFailure>());

      final result = await runner.run(request(stubFiles: [stubs.path]));
      expect(
        result,
        isA<YosysRunSuccess>(),
        reason: result is YosysRunFailure ? result.stderr : '',
      );
      final json =
          jsonDecode((result as YosysRunSuccess).rawJson)
              as Map<String, Object?>;
      final top =
          (json['modules']! as Map<String, Object?>)['top']!
              as Map<String, Object?>;
      final cell =
          (top['cells']! as Map<String, Object?>)['u0']!
              as Map<String, Object?>;
      expect(cell['type'], 'VENDOR_BUF');
      expect(
        (cell['connections']! as Map<String, Object?>).keys,
        unorderedEquals(<String>['I', 'O']),
      );
    },
    skip: slang,
  );
}

bool _yosysHasSlang() {
  try {
    final probe = Process.runSync('yosys', <String>['-p', 'help read_slang']);
    return probe.exitCode == 0 &&
        probe.stdout.toString().contains('read_slang [options]');
  } on ProcessException {
    return false;
  }
}
