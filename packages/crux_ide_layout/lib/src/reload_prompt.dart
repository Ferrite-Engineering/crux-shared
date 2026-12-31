// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:crux_ide_layout/src/crux_button.dart';
import 'package:crux_ide_layout/src/feedback.dart';
import 'package:crux_material/crux_material.dart';

/// Key on the [MaterialBanner] that [showCruxReloadPrompt] shows.
const Key kCruxReloadPromptKey = ValueKey<String>('cruxReloadPrompt');

/// Key on the prompt's Ignore button.
const Key kCruxReloadPromptIgnoreKey = ValueKey<String>(
  'cruxReloadPromptIgnore',
);

/// Key on the prompt's reload button.
const Key kCruxReloadPromptReloadKey = ValueKey<String>(
  'cruxReloadPromptReload',
);

/// One prompt a messenger was asked to show.
///
/// A [ScaffoldMessenger] shows one banner at a time and queues the rest, and
/// exposes neither the queue nor a way to leave it: closing a controller
/// asserts it is the current banner and otherwise hides whatever is. The
/// scaffold builds only the current banner, so [mounted] says whether this
/// prompt is the current one.
class _Prompt {
  /// Set once the messenger has accepted the banner.
  late final ScaffoldFeatureController<
    MaterialBanner,
    MaterialBannerClosedReason
  >
  controller;

  /// How many scaffolds are building the prompt's banner right now.
  int mounted = 0;

  /// Closed while queued behind another banner: it removes itself the moment
  /// it becomes current instead of asking.
  bool cancelled = false;

  /// Set once a cancelled prompt has scheduled its removal. Every scaffold
  /// registered with the messenger builds the banner (two during a route
  /// transition), and each would otherwise remove a banner: the second removal
  /// would take the next queued banner, someone else's.
  bool removing = false;
}

/// The prompt each messenger is showing, so a second change while one is up
/// does not stack a second banner, and [hideCruxReloadPrompt] closes this
/// prompt and never someone else's banner.
final Expando<_Prompt> _shown = Expando<_Prompt>('cruxReloadPrompt');

/// The banner's content. Tells its [_Prompt] when the scaffold builds it (the
/// prompt became the current banner) and, for a prompt closed while queued,
/// removes the banner as soon as it does.
class _PromptContent extends StatefulWidget {
  const _PromptContent({
    super.key,
    required this.prompt,
    required this.messenger,
    required this.message,
  });

  final _Prompt prompt;
  final ScaffoldMessengerState messenger;
  final String message;

  @override
  State<_PromptContent> createState() => _PromptContentState();
}

class _PromptContentState extends State<_PromptContent> {
  @override
  void initState() {
    super.initState();
    widget.prompt.mounted++;
    if (widget.prompt.cancelled && !widget.prompt.removing) {
      widget.prompt.removing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.messenger.removeCurrentMaterialBanner();
      });
    }
  }

  @override
  void dispose() {
    widget.prompt.mounted--;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(widget.message);
}

/// Shows the suite's source-changed prompt: a [MaterialBanner] with
/// [message] and two buttons, [ignoreLabel] then [reloadLabel] (the reload
/// in the default-action position).
///
/// Every product asks the same question the same way when a watched file
/// changes and auto-reload is set to prompt. The banner stays until the user
/// chooses, because it holds an action, and it can always be declined:
/// [onIgnore] runs when Ignore is pressed, [onReload] when the reload button
/// is, and either hides the banner first. While a prompt is already showing,
/// a second call does nothing, so a burst of changes asks once.
///
/// [message] is also spoken through the screen reader when the banner
/// appears, because the desktop accessibility bridges do not announce live
/// regions. All labels are caller-supplied and already localized.
///
/// A no-op when no [ScaffoldMessenger] is in scope.
///
/// Returns whether this call raised the prompt: false when a prompt was
/// already showing (another caller's, which the caller then does not own and
/// must not hide) or no messenger is in scope.
bool showCruxReloadPrompt(
  BuildContext context, {
  required String message,
  required String reloadLabel,
  required String ignoreLabel,
  required VoidCallback onReload,
  required VoidCallback onIgnore,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return false;
  if (_shown[messenger] != null) return false;
  void choose(VoidCallback callback) {
    _close(messenger);
    callback();
  }

  announceCrux(context, message);
  final prompt = _Prompt();
  final controller = messenger.showMaterialBanner(
    MaterialBanner(
      key: kCruxReloadPromptKey,
      content: _PromptContent(
        // Every prompt's banner carries [kCruxReloadPromptKey], so a prompt
        // that follows another straight out of the queue reuses the banner
        // the scaffold was building. Keyed by its prompt, the content is
        // built afresh, and each prompt counts its own [_Prompt.mounted].
        key: ObjectKey(prompt),
        prompt: prompt,
        messenger: messenger,
        message: message,
      ),
      actions: <Widget>[
        CruxButton(
          key: kCruxReloadPromptIgnoreKey,
          variant: CruxButtonVariant.tertiary,
          onPressed: () => choose(onIgnore),
          label: ignoreLabel,
        ),
        CruxButton(
          key: kCruxReloadPromptReloadKey,
          variant: CruxButtonVariant.tertiary,
          onPressed: () => choose(onReload),
          label: reloadLabel,
        ),
      ],
    ),
  );
  prompt.controller = controller;
  _shown[messenger] = prompt;
  // However the banner goes (a choice, [hideCruxReloadPrompt], or the
  // messenger clearing it), the next change may ask again.
  unawaited(
    controller.closed.whenComplete(() {
      if (identical(_shown[messenger], prompt)) _shown[messenger] = null;
    }),
  );
  return true;
}

/// Hides the prompt [showCruxReloadPrompt] is showing in [context]'s
/// messenger, without running either callback. Leaves any other banner
/// alone. A no-op when no prompt is showing.
///
/// For a product whose pending change was settled elsewhere (a reload from
/// the menu, the file deleted, the project closed).
void hideCruxReloadPrompt(BuildContext context) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  _close(messenger);
}

/// [hideCruxReloadPrompt] for a caller that holds the messenger rather than a
/// live context: a widget that captured it earlier and is now being disposed,
/// where looking one up from its context is no longer allowed.
///
/// The widget's dispose runs while the framework has the tree locked, and
/// with accessible navigation on the messenger closes a banner without
/// animating, which rebuilds the scaffolds on the spot. So the ownership
/// bookkeeping happens now and the close is deferred to the end of the frame.
void hideCruxReloadPromptOn(ScaffoldMessengerState messenger) =>
    _close(messenger, deferred: true);

/// Closes the messenger's prompt, and only that. A prompt that is the current
/// banner closes through its controller; one still queued behind another
/// banner (WaveCrux Pro's collab join-request banner, say) is left in the
/// queue and removes itself unseen when its turn comes, so the banner that is
/// current stays.
void _close(ScaffoldMessengerState messenger, {bool deferred = false}) {
  final prompt = _shown[messenger];
  if (prompt == null) return;
  _shown[messenger] = null;
  if (prompt.mounted <= 0) {
    prompt.cancelled = true;
  } else if (deferred) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The banner may have gone, or the messenger with it, since.
      if (messenger.mounted && prompt.mounted > 0) {
        prompt.controller.close();
      } else {
        prompt.cancelled = true;
      }
    });
    // Outside a frame (a caller that is not disposing) nothing else asks for
    // one.
    WidgetsBinding.instance.ensureVisualUpdate();
  } else {
    prompt.controller.close();
  }
}
