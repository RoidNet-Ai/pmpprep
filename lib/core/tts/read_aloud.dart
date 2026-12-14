import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../billing/billing.dart';
import '../l10n/strings.dart';
import '../../features/paywall/paywall_page.dart';

/// Read-aloud button (Pro). Free users who tap it see the paywall.
/// Uses the device text-to-speech engine, so it works offline when the
/// device has the voice installed. [language] is a BCP-47 tag such as en-US.
class ReadAloudButton extends ConsumerStatefulWidget {
  const ReadAloudButton({
    super.key,
    required this.text,
    this.language = 'en-US',
  });
  final String text;
  final String language;

  @override
  ConsumerState<ReadAloudButton> createState() => _ReadAloudButtonState();
}

class _ReadAloudButtonState extends ConsumerState<ReadAloudButton> {
  FlutterTts? _tts;
  bool _speaking = false;

  Future<void> _toggle() async {
    final billing = ref.read(billingProvider);
    if (billing.gating) {
      context.push('/paywall', extra: const PaywallArgs());
      return;
    }
    if (kIsWeb) return;
    final tts = _tts ??= FlutterTts();
    if (_speaking) {
      await tts.stop();
      if (mounted) setState(() => _speaking = false);
      return;
    }
    tts.setCompletionHandler(() {
      if (mounted) setState(() => _speaking = false);
    });
    tts.setCancelHandler(() {
      if (mounted) setState(() => _speaking = false);
    });
    tts.setErrorHandler((_) {
      if (mounted) setState(() => _speaking = false);
    });
    try {
      await tts.setLanguage(widget.language);
      await tts.speak(widget.text);
      if (mounted) setState(() => _speaking = true);
    } catch (_) {
      if (mounted) setState(() => _speaking = false);
    }
  }

  @override
  void dispose() {
    _tts?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: context.tr('readAloud'),
      icon: Icon(
        _speaking ? Icons.stop_circle_outlined : Icons.volume_up_outlined,
      ),
      onPressed: _toggle,
    );
  }
}
