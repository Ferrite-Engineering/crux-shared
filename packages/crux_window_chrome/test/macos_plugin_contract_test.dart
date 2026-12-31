// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:crux_window_chrome/src/window_attention.dart';
import 'package:crux_window_chrome/src/window_foreground.dart';
import 'package:flutter_test/flutter_test.dart';

/// The macOS plugin under `macos/` answers the channel the Dart hand-off
/// invokes, with the method names it sends, and is the class the pubspec
/// names, so Flutter's generated registrant registers it.
///
/// The Swift side cannot run here (no macOS engine in a unit test), so this
/// reads its source: a renamed channel, method or class would otherwise pass
/// every Dart test and leave every product's cross-probe without a hand-off
/// on macOS, silently (the Dart side degrades to "no hand-off").
void main() {
  const swiftPath =
      'macos/crux_window_chrome/Sources/crux_window_chrome/'
      'CruxWindowChromePlugin.swift';
  late String swift;
  late String pubspec;

  setUpAll(() {
    swift = File(swiftPath).readAsStringSync();
    pubspec = File('pubspec.yaml').readAsStringSync();
  });

  test('the plugin listens on the channel the Dart hand-off invokes', () {
    expect(
      swift,
      contains('name: "${windowForegroundChannel.name}"'),
      reason: 'the Swift channel name must equal windowForegroundChannel.name',
    );
  });

  test('it handles both methods the Dart hand-off sends, with their '
      'arguments', () {
    expect(swift, contains('case "yieldForeground":'));
    expect(swift, contains('args?["pid"]'));
    expect(swift, contains('case "takeForeground":'));
  });

  test('the same plugin answers the request-attention channel, with the '
      'kinds the Dart requester sends', () {
    expect(
      swift,
      contains('name: "${windowAttentionChannel.name}"'),
      reason: 'the Swift channel name must equal windowAttentionChannel.name',
    );
    expect(swift, contains('case "requestUserAttention":'));
    expect(swift, contains('args?["kind"]'));
    // The kind names the Dart side sends are the enum's own.
    expect(
      swift,
      contains('kind == "${WindowAttentionKind.critical.name}"'),
      reason: 'the critical kind maps to a persistent bounce',
    );
    expect(swift, contains('.criticalRequest'));
    expect(swift, contains('.informationalRequest'));
    // Both channels route to the one plugin instance the registrar owns.
    expect(
      RegExp(r'addMethodCallDelegate\(').allMatches(swift).length,
      2,
      reason: 'one delegate registration per channel',
    );
  });

  test('the plugin never raises or foregrounds a window for attention', () {
    final start = swift.indexOf('case "requestUserAttention":');
    final end = swift.indexOf('case "yieldForeground":');
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final attention = swift.substring(start, end);
    for (final steal in const <String>[
      'activate(',
      'makeKeyAndOrderFront',
      'orderFront',
    ]) {
      expect(
        attention,
        isNot(contains(steal)),
        reason: 'attention is a nudge: $steal would steal focus',
      );
    }
  });

  test('the pubspec registers the Swift class as the macOS plugin', () {
    final pluginClass = RegExp(
      r'^\s+macos:\n\s+pluginClass: (\w+)$',
      multiLine: true,
    ).firstMatch(pubspec)?.group(1);
    expect(pluginClass, isNotNull, reason: 'no macOS pluginClass in pubspec');
    expect(
      swift,
      contains('public class $pluginClass: NSObject, FlutterPlugin'),
    );
    expect(swift, contains('public static func register(with registrar:'));
  });

  test('it is a Swift package Flutter can link without CocoaPods', () {
    final package = File(
      'macos/crux_window_chrome/Package.swift',
    ).readAsStringSync();
    expect(package, startsWith('// swift-tools-version:'));
    expect(
      package,
      contains('.library(name: "crux-window-chrome"'),
      reason:
          "Flutter looks the plugin up by its name with '_' turned into '-'",
    );
    expect(package, contains('package: "FlutterFramework"'));
    expect(
      Directory('macos').listSync().whereType<File>().where(
        (f) => f.path.endsWith('.podspec'),
      ),
      isEmpty,
      reason: 'the suite builds macOS with Swift Package Manager only',
    );
  });
}
