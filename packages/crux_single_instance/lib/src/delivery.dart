// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:meta/meta.dart';

/// What a later launch handed to the running instance, on
/// `SingleInstancePrimary.deliveries`. Each one has passed the running
/// instance's policy for its kind.
@immutable
sealed class SingleInstanceDelivery {
  const SingleInstanceDelivery();
}

/// A link to open, accepted by the `SingleInstanceLinkPolicy`.
final class SingleInstanceLink extends SingleInstanceDelivery {
  /// A delivery of [link].
  const SingleInstanceLink(this.link);

  /// The link.
  final String link;

  @override
  bool operator ==(Object other) =>
      other is SingleInstanceLink && other.link == link;

  @override
  int get hashCode => Object.hash(SingleInstanceLink, link);

  @override
  String toString() => 'SingleInstanceLink($link)';
}

/// Files to open, accepted by the `SingleInstanceFilePolicy`: absolute paths
/// of regular files, in the order the launch was given them.
final class SingleInstanceFiles extends SingleInstanceDelivery {
  /// A delivery of [paths], copied.
  SingleInstanceFiles(Iterable<String> paths)
    : paths = List.unmodifiable(paths);

  /// The paths.
  final List<String> paths;

  @override
  bool operator ==(Object other) {
    if (other is! SingleInstanceFiles) return false;
    if (other.paths.length != paths.length) return false;
    for (var i = 0; i < paths.length; i++) {
      if (other.paths[i] != paths[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(SingleInstanceFiles, Object.hashAll(paths));

  @override
  String toString() => 'SingleInstanceFiles($paths)';
}

/// A launch with nothing to open asked the running instance to come to the
/// front instead of opening a second window.
final class SingleInstanceActivate extends SingleInstanceDelivery {
  /// The activation request.
  const SingleInstanceActivate();

  @override
  bool operator ==(Object other) => other is SingleInstanceActivate;

  @override
  int get hashCode => (SingleInstanceActivate).hashCode;

  @override
  String toString() => 'SingleInstanceActivate()';
}
