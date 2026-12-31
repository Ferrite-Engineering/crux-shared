// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:meta/meta.dart';

/// One `//` or `///` comment holding a guard's marker text.
///
/// Shared by the guards that exempt a call site by a marker comment with a
/// reason (`// crux-desktop: phone-only, <why>`,
/// `// crux-hc: guarded, <why>`): the marker covers the statement or
/// expression it sits above, up to its class member or top-level
/// declaration, never a whole file or class.
@immutable
final class MarkerComment {
  /// Creates a marker found at [offset].
  const MarkerComment(this.offset, {required this.hasReason});

  /// The comment's offset in the source.
  final int offset;

  /// Whether text follows the marker on the comment's line.
  final bool hasReason;
}

/// Every `//` or `///` comment in [unit] holding [marker], by offset.
///
/// The reason is whatever follows the marker on the same comment line, after
/// any leading spaces or `,;:.-`.
Map<int, MarkerComment> markerCommentsIn(CompilationUnit unit, String marker) {
  final out = <int, MarkerComment>{};
  Token? token = unit.beginToken;
  while (token != null) {
    Token? comment = token.precedingComments;
    while (comment is CommentToken) {
      final text = comment.lexeme;
      final at = text.indexOf(marker);
      if (text.startsWith('//') && at >= 0) {
        final rest = text
            .substring(at + marker.length)
            .replaceFirst(RegExp(r'^[\s,;:.\-]+'), '')
            .trim();
        out[comment.offset] = MarkerComment(
          comment.offset,
          hasReason: rest.isNotEmpty,
        );
      }
      comment = comment.next;
    }
    if (token.type == TokenType.EOF) break;
    token = token.next;
  }
  return out;
}

/// The nearest marker in [markers] above [node] or one of its ancestors, up
/// to and including the enclosing class member or top-level declaration.
MarkerComment? coveringMarkerComment(
  AstNode node,
  Map<int, MarkerComment> markers,
) {
  if (markers.isEmpty) return null;
  for (AstNode? n = node; n != null; n = n.parent) {
    for (final token in _leadingTokens(n)) {
      Token? comment = token.precedingComments;
      while (comment is CommentToken) {
        final marker = markers[comment.offset];
        if (marker != null) return marker;
        comment = comment.next;
      }
    }
    if (n is ClassMember ||
        (n is CompilationUnitMember && n.parent is CompilationUnit)) {
      return null;
    }
  }
  return null;
}

/// The tokens whose preceding comments sit above [node]: its first token,
/// or for a declaration each annotation and the first token after them
/// (where the doc comment and any line comments are attached).
Iterable<Token> _leadingTokens(AstNode node) sync* {
  if (node is AnnotatedNode) {
    for (final annotation in node.metadata) {
      yield annotation.beginToken;
    }
    yield node.firstTokenAfterCommentAndMetadata;
  } else {
    yield node.beginToken;
  }
}
