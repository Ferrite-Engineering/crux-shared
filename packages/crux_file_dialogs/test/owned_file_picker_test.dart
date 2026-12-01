// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// On Windows file_picker gives its dialog the app window as owner only when a
// call passes `lockParentWindow: true`; an unowned dialog can open behind the
// window, so File > Open seemed to do nothing. Products open dialogs from many
// screens, so one wrapper owns them all.

import 'package:crux_file_dialogs/crux_file_dialogs.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records the `lockParentWindow` each dialog was asked for, and the other
/// arguments of the last call.
class _Recorder extends FilePickerPlatform {
  final Map<String, bool> locked = <String, bool>{};
  final Map<String, Object?> last = <String, Object?>{};

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
    bool cancelUploadOnWindowBlur = true,
    AndroidSAFOptions? androidSafOptions,
  }) async {
    locked['pickFiles'] = lockParentWindow;
    last
      ..clear()
      ..addAll(<String, Object?>{
        'title': dialogTitle,
        'folder': initialDirectory,
        'type': type,
        'extensions': allowedExtensions,
        'multiple': allowMultiple,
        'withData': withData,
        'withReadStream': withReadStream,
      });
    return null;
  }

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    bool lockParentWindow = false,
    String? initialDirectory,
    AndroidSAFOptions? androidSafOptions,
  }) async {
    locked['getDirectoryPath'] = lockParentWindow;
    last
      ..clear()
      ..addAll(<String, Object?>{
        'title': dialogTitle,
        'folder': initialDirectory,
      });
    return r'C:\chosen';
  }

  @override
  Future<String?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileLoading,
    bool lockParentWindow = false,
  }) async {
    locked['saveFile'] = lockParentWindow;
    last
      ..clear()
      ..addAll(<String, Object?>{
        'name': fileName,
        'bytes': bytes,
        'title': dialogTitle,
        'folder': initialDirectory,
        'type': type,
        'extensions': allowedExtensions,
      });
    return r'C:\out\a.csv';
  }

  @override
  Future<List<String>?> pickFileAndDirectoryPaths({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async {
    last
      ..clear()
      ..addAll(<String, Object?>{
        'title': dialogTitle,
        'folder': initialDirectory,
        'type': type,
        'extensions': allowedExtensions,
      });
    return <String>[r'C:\a', r'C:\b'];
  }

  final List<String> calls = <String>[];

  @override
  Future<void> releaseSAFGrant(String uri) async => calls.add('release:$uri');

  @override
  Future<bool?> clearTemporaryFiles() async {
    calls.add('clear');
    return true;
  }

  @override
  Future<void> skipEntitlementsChecks() async => calls.add('skip');
}

void main() {
  test('every dialog is asked to be owned by the app window', () async {
    final inner = _Recorder();
    final picker = OwnedFilePicker(inner);

    await picker.pickFiles();
    await picker.getDirectoryPath();
    await picker.saveFile(fileName: 'a.csv', bytes: Uint8List(0));

    expect(inner.locked, {
      'pickFiles': true,
      'getDirectoryPath': true,
      'saveFile': true,
    });
  });

  test('the remaining calls are handed straight to the platform', () async {
    final inner = _Recorder();
    final picker = OwnedFilePicker(inner);

    expect(
      await picker.pickFileAndDirectoryPaths(
        dialogTitle: 'Open',
        initialDirectory: r'C:\proj',
        type: FileType.custom,
        allowedExtensions: const ['v'],
      ),
      [r'C:\a', r'C:\b'],
    );
    expect(inner.last, {
      'title': 'Open',
      'folder': r'C:\proj',
      'type': FileType.custom,
      'extensions': ['v'],
    });

    await picker.releaseSAFGrant('content://x');
    expect(await picker.clearTemporaryFiles(), isTrue);
    await picker.skipEntitlementsChecks();
    expect(inner.calls, ['release:content://x', 'clear', 'skip']);
  });

  test('the other arguments, and the answer, pass through unchanged', () async {
    final inner = _Recorder();
    final picker = OwnedFilePicker(inner);

    await picker.pickFiles(
      dialogTitle: 'Open waveform',
      initialDirectory: r'C:\sims',
      type: FileType.custom,
      allowedExtensions: const ['vcd', 'fst'],
      allowMultiple: true,
      withData: true,
    );
    expect(inner.last, {
      'title': 'Open waveform',
      'folder': r'C:\sims',
      'type': FileType.custom,
      'extensions': ['vcd', 'fst'],
      'multiple': true,
      'withData': true,
      'withReadStream': false,
    });

    expect(
      await picker.getDirectoryPath(
        dialogTitle: 'Choose a folder',
        initialDirectory: r'C:\proj',
      ),
      r'C:\chosen',
    );
    expect(inner.last, {'title': 'Choose a folder', 'folder': r'C:\proj'});

    final bytes = Uint8List.fromList([1, 2, 3]);
    expect(
      await picker.saveFile(
        fileName: 'a.csv',
        bytes: bytes,
        dialogTitle: 'Export',
        initialDirectory: r'C:\out',
        type: FileType.custom,
        allowedExtensions: const ['csv'],
      ),
      r'C:\out\a.csv',
    );
    expect(inner.last, {
      'name': 'a.csv',
      'bytes': same(bytes),
      'title': 'Export',
      'folder': r'C:\out',
      'type': FileType.custom,
      'extensions': ['csv'],
    });
  });

  group('installing', () {
    late FilePickerPlatform original;
    setUp(() {
      original = _Recorder();
      FilePickerPlatform.instance = original;
    });
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('useOwnedFileDialogsOnWindows installs it on Windows only, once', () {
      for (final other in [
        TargetPlatform.macOS,
        TargetPlatform.linux,
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.fuchsia,
      ]) {
        debugDefaultTargetPlatformOverride = other;
        useOwnedFileDialogsOnWindows();
        expect(FilePickerPlatform.instance, same(original), reason: '$other');
      }

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      useOwnedFileDialogsOnWindows();
      final installed = FilePickerPlatform.instance;
      expect(installed, isA<OwnedFilePicker>());
      expect((installed as OwnedFilePicker).inner, same(original));

      useOwnedFileDialogsOnWindows();
      expect(FilePickerPlatform.instance, same(installed));
    });

    test('useCruxFileDialogs: owned on Windows, once', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      useCruxFileDialogs();
      useCruxFileDialogs();
      final installed = FilePickerPlatform.instance;
      expect(installed, isA<OwnedFilePicker>());
      expect((installed as OwnedFilePicker).inner, same(original));
    });

    test('useCruxFileDialogs: GTK on Linux, once', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      useCruxFileDialogs();
      useCruxFileDialogs();
      final installed = FilePickerPlatform.instance;
      expect(installed, isA<GtkFilePicker>());
      expect((installed as GtkFilePicker).fallback, same(original));
    });

    test('useCruxFileDialogs: file_picker unchanged elsewhere', () {
      for (final other in [
        TargetPlatform.macOS,
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.fuchsia,
      ]) {
        debugDefaultTargetPlatformOverride = other;
        useCruxFileDialogs();
        expect(FilePickerPlatform.instance, same(original), reason: '$other');
      }
    });
  });
}
