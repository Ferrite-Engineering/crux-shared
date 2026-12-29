// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// Why [SingleInstanceFilePolicy.check] refused a list of paths.
enum SingleInstanceFileRejection {
  /// The list is empty.
  noFiles,

  /// More paths than [SingleInstanceFilePolicy.maxFiles].
  tooMany,

  /// A path is empty, or longer than [SingleInstanceFilePolicy.maxPathBytes]
  /// in UTF-8.
  badLength,

  /// A path carries a control character, a line or paragraph separator, or a
  /// bidirectional formatting character.
  forbiddenCharacter,

  /// A path is not absolute: on Windows it starts with a drive letter and a
  /// separator, or is a UNC path; elsewhere it starts with `/`.
  notAbsolute,

  /// A path's name does not end in a declared extension.
  extensionNotDeclared,

  /// Nothing exists at a path, or what is there cannot be examined.
  notFound,

  /// What a path names is a directory, a socket, a pipe or a device, not a
  /// regular file.
  notAFile,
}

final RegExp _extensionPattern = RegExp(
  r'^[a-z0-9][a-z0-9_+\-]*(\.[a-z0-9][a-z0-9_+\-]*)*$',
);

/// What a running instance accepts as files from another process: one to
/// [maxFiles] paths, each absolute, at most [maxPathBytes] in UTF-8, free of
/// control characters, naming an existing regular file whose name ends in one
/// of [extensions].
///
/// The same policy runs on both sides. The launching process checks its paths
/// before it connects, so files the running instance would refuse are opened
/// by the process that received them; the running instance checks again,
/// because what arrives on a socket is never trusted, and its answer decides.
///
/// Passing the policy says nothing about what is in the files. The
/// application still reads each one as it reads a file the user opened.
@immutable
class SingleInstanceFilePolicy {
  /// Creates a policy accepting files named with one of [extensions].
  ///
  /// Each extension is lowercase, without the leading `.`, for example `txt`
  /// or `tar.gz`; names are matched without regard to case. Throws
  /// [ArgumentError] when [extensions] is empty, when an extension is
  /// malformed, or when [maxFiles] or [maxPathBytes] is not positive.
  SingleInstanceFilePolicy({
    required Iterable<String> extensions,
    this.maxFiles = defaultMaxFiles,
    this.maxPathBytes = defaultMaxPathBytes,
  }) : extensions = Set.unmodifiable(extensions) {
    if (this.extensions.isEmpty) {
      throw ArgumentError.value(
        extensions,
        'extensions',
        'declare at least one',
      );
    }
    for (final extension in this.extensions) {
      if (!_extensionPattern.hasMatch(extension)) {
        throw ArgumentError.value(
          extension,
          'extensions',
          'an extension is lowercase letters, digits, "_", "+" or "-", in '
              'parts joined by "." and without a leading "."',
        );
      }
    }
    if (maxFiles <= 0) {
      throw ArgumentError.value(maxFiles, 'maxFiles', 'must be > 0');
    }
    if (maxPathBytes <= 0) {
      throw ArgumentError.value(maxPathBytes, 'maxPathBytes', 'must be > 0');
    }
  }

  /// The default bound on the number of paths in one delivery.
  static const int defaultMaxFiles = 64;

  /// The default bound on one path, in UTF-8 bytes.
  static const int defaultMaxPathBytes = 4096;

  /// The extensions accepted, lowercase, without the leading `.`.
  final Set<String> extensions;

  /// The most paths accepted in one delivery.
  final int maxFiles;

  /// The longest path accepted, in UTF-8 bytes.
  final int maxPathBytes;

  /// Null when every one of [paths] is acceptable; otherwise why the first
  /// that is not was refused. The list is refused as a whole.
  SingleInstanceFileRejection? check(List<String> paths) => _check(paths, null);

  /// Whether [paths] pass [check].
  bool accepts(List<String> paths) => check(paths) == null;

  /// [check] with the rule that yields [skipped] switched off: a deliberately
  /// broken variant, which the mutation tests show the oracle cases catch.
  @visibleForTesting
  SingleInstanceFileRejection? checkWithout(
    List<String> paths,
    SingleInstanceFileRejection skipped,
  ) => _check(paths, skipped);

  SingleInstanceFileRejection? _check(
    List<String> paths,
    SingleInstanceFileRejection? skipped,
  ) {
    bool rule(SingleInstanceFileRejection r) => r != skipped;
    if (rule(SingleInstanceFileRejection.noFiles) && paths.isEmpty) {
      return SingleInstanceFileRejection.noFiles;
    }
    if (rule(SingleInstanceFileRejection.tooMany) && paths.length > maxFiles) {
      return SingleInstanceFileRejection.tooMany;
    }
    for (final path in paths) {
      if (rule(SingleInstanceFileRejection.badLength) &&
          (path.isEmpty || utf8.encode(path).length > maxPathBytes)) {
        return SingleInstanceFileRejection.badLength;
      }
      if (rule(SingleInstanceFileRejection.forbiddenCharacter) &&
          path.runes.any(isForbiddenSingleInstancePathRune)) {
        return SingleInstanceFileRejection.forbiddenCharacter;
      }
      if (rule(SingleInstanceFileRejection.notAbsolute) &&
          !isSingleInstanceAbsolutePath(path, windows: Platform.isWindows)) {
        return SingleInstanceFileRejection.notAbsolute;
      }
      if (rule(SingleInstanceFileRejection.extensionNotDeclared) &&
          !_hasDeclaredExtension(path)) {
        return SingleInstanceFileRejection.extensionNotDeclared;
      }
      final type = _typeOf(path);
      if (rule(SingleInstanceFileRejection.notFound) &&
          type == FileSystemEntityType.notFound) {
        return SingleInstanceFileRejection.notFound;
      }
      if (rule(SingleInstanceFileRejection.notAFile) &&
          type != FileSystemEntityType.file) {
        return SingleInstanceFileRejection.notAFile;
      }
    }
    return null;
  }

  bool _hasDeclaredExtension(String path) {
    final name = (Platform.isWindows ? p.windows : p.posix)
        .basename(path)
        .toLowerCase();
    for (final extension in extensions) {
      final suffix = '.$extension';
      if (name.length > suffix.length && name.endsWith(suffix)) return true;
    }
    return false;
  }

  /// The type of what [path] names, following links, as `stat` reports it:
  /// [FileSystemEntityType.file] only for a regular file.
  static FileSystemEntityType _typeOf(String path) {
    try {
      return FileStat.statSync(path).type;
    } on FileSystemException {
      return FileSystemEntityType.notFound;
    }
  }
}

/// Whether [path] is absolute in the [windows] or the POSIX sense: on Windows a
/// drive letter followed by a separator, or a UNC path (`\\server\share`), and
/// never a path relative to the current drive's root (`\dir`), to a drive's
/// current directory (`C:dir`), or in the device namespace (`\\.\pipe\x`);
/// elsewhere a path starting with `/`.
@visibleForTesting
bool isSingleInstanceAbsolutePath(String path, {required bool windows}) {
  if (!windows) return p.posix.isAbsolute(path);
  if (path.length >= 4 &&
      _isWindowsSeparator(path.codeUnitAt(0)) &&
      _isWindowsSeparator(path.codeUnitAt(1)) &&
      path.codeUnitAt(2) == 0x2E && // .
      _isWindowsSeparator(path.codeUnitAt(3))) {
    return false;
  }
  return p.windows.isAbsolute(path) && !p.windows.isRootRelative(path);
}

bool _isWindowsSeparator(int unit) => unit == 0x5C || unit == 0x2F;

/// Whether [rune] may not appear in a delivered path: a C0 or C1 control
/// character or DEL, a line or paragraph separator, or a character that
/// changes the direction text is shown in, which could make one name read as
/// another.
@visibleForTesting
bool isForbiddenSingleInstancePathRune(int rune) {
  if (rune < 0x20 || rune == 0x7F) return true;
  if (rune >= 0x80 && rune <= 0x9F) return true;
  if (rune == 0x061C || rune == 0x200E || rune == 0x200F) return true;
  if (rune >= 0x2028 && rune <= 0x202E) return true;
  if (rune >= 0x2066 && rune <= 0x2069) return true;
  return false;
}
