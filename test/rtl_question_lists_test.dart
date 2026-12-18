import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pmpprep/core/data/question_repository.dart';
import 'package:pmpprep/core/l10n/strings.dart';
import 'package:pmpprep/core/state/app_state.dart';
import 'package:pmpprep/features/review/review_page.dart';
import 'package:pmpprep/features/search/search_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('English question text stays LTR in Arabic question lists', (
    tester,
  ) async {
    final repository = QuestionRepository(shuffleSeed: 7);
    final questions = (await tester.runAsync(repository.allQuestions))!;
    final bookmark = questions.firstWhere((q) => q.question.endsWith('?'));
    SharedPreferences.setMockInitialValues({
      'progress_v1': jsonEncode({
        'bookmarks': [bookmark.id],
      }),
    });
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;

    Future<void> mount(Widget screen) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            questionRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: screen,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    void checkQuestions() {
      final tiles = tester.widgetList<ListTile>(find.byType(ListTile));
      expect(tiles, isNotEmpty);
      for (final tile in tiles) {
        final title = tile.title! as Text;
        expect(title.textDirection, TextDirection.ltr);
        expect(title.textAlign, TextAlign.left);
      }
      expect(
        Directionality.of(tester.element(find.byType(ListTile).first)),
        TextDirection.rtl,
        reason:
            'Only the English text, not the surrounding UI, changes direction',
      );
    }

    await mount(const ReviewPage());
    await tester.tap(find.textContaining(Strings('ar').t('reviewBookmarks')));
    await tester.pumpAndSettle();
    expect(find.text(bookmark.question), findsOneWidget);
    checkQuestions();

    await mount(const SearchPage());
    final searchField = tester.widget<TextField>(find.byType(TextField));
    expect(searchField.decoration!.enabledBorder, isA<OutlineInputBorder>());
    expect(searchField.decoration!.prefixIcon, isA<Icon>());
    await tester.enterText(find.byType(TextField), 'project');
    await tester.runAsync(repository.allQuestions);
    await tester.pumpAndSettle();
    checkQuestions();
  });
}
