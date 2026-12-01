// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crux_mcp/crux_mcp.dart';
import 'package:test/test.dart';

import 'support/fixture.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('crux_mcp_ioerr'));
  tearDown(() => root.deleteSync(recursive: true));

  test('a read error on the input ends serve with that error, after the '
      'requests already read are answered and telemetry is closed', () async {
    File('${root.path}/a.sv').writeAsStringSync('module a; endmodule\n');
    final logged = <String>[];
    var closed = false;
    final server = fixtureServer(
      root: root.path,
      log: logged.add,
      telemetry: McpTelemetry(
        consented: () => false,
        sink: (_, _) {},
        environment: const <String, String>{},
        close: () async => closed = true,
      ),
    );
    final input = StreamController<List<int>>();
    final output = StreamController<List<int>>();
    final lines = <String>[];
    output.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(lines.add);
    final served = server.serve(input.stream, output.sink);
    const ping = <String, Object?>{'jsonrpc': '2.0', 'id': 7, 'method': 'ping'};
    input.add(utf8.encode('${jsonEncode(ping)}\n'));
    const failure = FileSystemException('stdin went away');
    input.addError(failure);

    await expectLater(
      served.timeout(const Duration(seconds: 10)),
      throwsA(same(failure)),
    );
    await input.close();
    await output.close();
    expect(lines, hasLength(1), reason: 'the ping read before it is answered');
    expect(jsonDecode(lines.single), containsPair('id', 7));
    expect(closed, isTrue, reason: 'telemetry is closed before serve ends');
    expect(logged.single, contains('the input failed'));
  });

  test(
    'an input that ends normally still completes without an error',
    () async {
      final server = fixtureServer(root: root.path);
      final input = StreamController<List<int>>();
      final output = StreamController<List<int>>();
      output.stream.listen((_) {});
      final served = server.serve(input.stream, output.sink);
      await input.close();
      await served.timeout(const Duration(seconds: 10));
      await output.close();
    },
  );
}
