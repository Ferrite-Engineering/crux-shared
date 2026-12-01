// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

/// File dialogs that open where the user is looking, on every desktop.
///
/// `useCruxFileDialogs` is the one call a product's `bootstrap()` makes:
///
/// - **Windows.** `OwnedFilePicker` passes `lockParentWindow: true` on every
///   pick, save and folder dialog, so each one is owned by the app window and
///   cannot open behind it.
/// - **Linux.** `GtkFilePicker` replaces file_picker's Linux implementation,
///   which needs the XDG desktop portal over a DBus session bus, with GTK
///   file choosers the app's own runner draws in-process, so dialogs work on
///   a remote display. The runner half is the C++ in this package's
///   `native/linux/`, compiled by every product's Linux runner.
/// - **macOS, the web and mobile.** file_picker as it is.
library;

export 'src/gtk_file_picker.dart'
    show GtkFilePicker, kCruxFileDialogChannel, useGtkFileDialogsOnLinux;
export 'src/owned_file_picker.dart'
    show OwnedFilePicker, useCruxFileDialogs, useOwnedFileDialogsOnWindows;
