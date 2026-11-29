import '../../core/models/question.dart';

enum QuizMode { practice, exam }

/// Everything a quiz run needs, passed as router extra.
class QuizConfig {
  const QuizConfig({
    required this.title,
    required this.questions,
    required this.mode,
    this.categoryId = '',
    this.timeLimitSec,
    this.proOnly = false,
  });

  final String title;
  final List<Question> questions;
  final QuizMode mode;
  final String categoryId;

  /// Null for untimed practice.
  final int? timeLimitSec;

  /// Weak-area drills: free users see the paywall instead.
  final bool proOnly;
}

class QuizOutcome {
  const QuizOutcome({
    required this.config,
    required this.answers,
    required this.secondsUsed,
  });

  final QuizConfig config;

  /// question index -> chosen choice index
  final Map<int, int> answers;
  final int secondsUsed;

  int get correctCount {
    var n = 0;
    answers.forEach((i, choice) {
      if (config.questions[i].answerIndex == choice) n++;
    });
    return n;
  }

  List<int> get missedIndexes {
    final out = <int>[];
    answers.forEach((i, choice) {
      if (config.questions[i].answerIndex != choice) out.add(i);
    });
    return out;
  }
}
