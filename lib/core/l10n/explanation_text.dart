import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/question.dart';

/// Translated explanations by question id, per language. English is the
/// source text stored in the question itself.
final explanationsProvider = FutureProvider.family<Map<String, String>, String>(
  (ref, lang) async {
    if (lang != 'es' && lang != 'ar') return const {};
    try {
      final raw = await rootBundle.loadString(
        'assets/questions/i18n/$lang.json',
      );
      return (jsonDecode(raw) as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, v as String),
      );
    } on Exception {
      return const {};
    }
  },
);

/// The explanation in the app language when a translation exists, else English.
class ExplanationText extends ConsumerWidget {
  const ExplanationText(this.question, {super.key, this.style});
  final Question question;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = Localizations.localeOf(context).languageCode;
    final map = ref.watch(explanationsProvider(lang)).value ?? const {};
    return Text(map[question.id] ?? question.explanation, style: style);
  }
}
