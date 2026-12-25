import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/question_repository.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/monetization/gate_provider.dart';
import '../quiz/session.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  String _query = '';
  List<Question> _results = const [];
  bool _searching = false;

  Future<void> _run(String q) async {
    setState(() {
      _query = q;
      _searching = true;
    });
    final found = await ref.read(questionRepositoryProvider).search(q);
    final gate = ref.read(freeTierGateProvider);
    // Locked questions are not readable through search: they are left
    // out entirely, so search cannot leak paid content.
    final results = gate?.unlockedOnly(found) ?? found;
    if (mounted) {
      setState(() {
        _results = results;
        _searching = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: colors.outline),
    );
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: TextField(
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: context.tr('searchHint'),
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: colors.surfaceContainerLow,
                isDense: true,
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  12,
                  9,
                  16,
                  9,
                ),
                border: border,
                enabledBorder: border,
              ),
              onChanged: _run,
            ),
          ),
        ),
      ),
      body: _searching
          ? const Center(child: CircularProgressIndicator())
          : _results.isEmpty
          ? Center(
              child: Text(_query.length < 2 ? '' : context.tr('searchEmpty')),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: Text(
                    '${context.tr('practiceStart')} (${_results.length})',
                  ),
                  onPressed: () => context.push(
                    '/quiz',
                    extra: QuizConfig(
                      title: '"$_query"',
                      questions: List.of(_results)..shuffle(),
                      mode: QuizMode.practice,
                      categoryId: 'search',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                for (final q in _results)
                  Card(
                    child: ListTile(
                      title: Text(
                        q.question,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.left,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          q.source,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
