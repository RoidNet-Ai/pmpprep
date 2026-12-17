import 'dart:math';

/// Question bank data models. The bank ships as offline JSON assets:
/// a manifest listing categories, and one JSON file per category.
class Question {
  const Question({
    required this.id,
    required this.categoryId,
    required this.question,
    required this.choices,
    required this.answerIndex,
    required this.explanation,
    required this.source,
    this.why = const [],
    this.sample = false,
  });

  final String id;
  final String categoryId;
  final String question;
  final List<String> choices;
  final int answerIndex;
  final String explanation;

  /// Human-readable source reference, e.g. "49 CFR §395.3(a)".
  final String source;

  /// Per-choice rationale aligned with [choices]: why the best answer
  /// wins and why each other choice is weaker. Empty on older items.
  final List<String> why;

  /// True for the small dev fixture shipped before the full bank is ready.
  final bool sample;

  /// Copy with the answer choices in random order (answerIndex remapped).
  /// Questions whose choices refer to each other ("all of the above",
  /// "both", "none of these") keep their authored order.
  Question shuffled(Random rnd) {
    final linked = RegExp(
      r'\b(above|both|none of|all of|neither)\b',
      caseSensitive: false,
    );
    if (choices.any((c) => linked.hasMatch(c))) return this;
    final order = List<int>.generate(choices.length, (i) => i)..shuffle(rnd);
    return Question(
      id: id,
      categoryId: categoryId,
      question: question,
      choices: [for (final i in order) choices[i]],
      why: why.length == choices.length
          ? [for (final i in order) why[i]]
          : why,
      answerIndex: order.indexOf(answerIndex),
      explanation: explanation,
      source: source,
      sample: sample,
    );
  }

  factory Question.fromJson(String categoryId, Map<String, dynamic> json) {
    return Question(
      id: json['id'] as String,
      categoryId: categoryId,
      question: json['q'] as String,
      choices: (json['choices'] as List<dynamic>).cast<String>(),
      answerIndex: json['answer'] as int,
      explanation: json['explanation'] as String,
      source: json['source'] as String,
      why: (json['why'] as List<dynamic>? ?? const []).cast<String>(),
      sample: json['sample'] as bool? ?? false,
    );
  }
}

class QuizCategory {
  const QuizCategory({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.endorsement = false,
  });

  final String id;
  final String title;
  final String subtitle;

  /// Material icon name, mapped in the UI layer.
  final String icon;

  /// True for endorsement categories (Air Brakes is a restriction removal,
  /// the rest are endorsements); false for the core required tests.
  final bool endorsement;

  factory QuizCategory.fromJson(Map<String, dynamic> json) {
    return QuizCategory(
      id: json['id'] as String,
      title: json['title'] as String,
      subtitle: json['subtitle'] as String,
      icon: json['icon'] as String? ?? 'school',
      endorsement: json['endorsement'] as bool? ?? false,
    );
  }
}
