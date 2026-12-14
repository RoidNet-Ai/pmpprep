import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/reminders/reminders.dart';
import '../../core/state/app_state.dart';

/// Settings row for the opt-in daily study reminder.
class ReminderTile extends ConsumerStatefulWidget {
  const ReminderTile({super.key});

  @override
  ConsumerState<ReminderTile> createState() => _ReminderTileState();
}

class _ReminderTileState extends ConsumerState<ReminderTile> {
  late bool _on;
  late int _minutes;

  @override
  void initState() {
    super.initState();
    final p = ref.read(prefsProvider);
    _on = Reminders.isOn(p);
    _minutes = Reminders.minutes(p);
  }

  String _fmt(BuildContext context) =>
      TimeOfDay(hour: _minutes ~/ 60, minute: _minutes % 60).format(context);

  Future<void> _apply(bool on, int minutes) async {
    final prefs = ref.read(prefsProvider);
    final title = context.tr('reminderTitle');
    final body = context.tr('reminderBody');
    final denied = context.tr('reminderDenied');
    final messenger = ScaffoldMessenger.of(context);
    if (on) {
      final ok = await Reminders.enable(
        prefs,
        minutes,
        title: title,
        body: body,
      );
      if (!mounted) return;
      if (!ok) {
        setState(() => _on = false);
        messenger.showSnackBar(SnackBar(content: Text(denied)));
        return;
      }
    } else {
      await Reminders.disable(prefs);
    }
    if (!mounted) return;
    setState(() {
      _on = on;
      _minutes = minutes;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!Reminders.supported) return const SizedBox.shrink();
    return ListTile(
      leading: const Icon(Icons.notifications_outlined),
      title: Text(context.tr('reminderSetting')),
      subtitle: Text(
        _on
            ? context.tr('reminderAt', {'t': _fmt(context)})
            : context.tr('reminderOff'),
      ),
      onTap: !_on
          ? null
          : () async {
              final t = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(
                  hour: _minutes ~/ 60,
                  minute: _minutes % 60,
                ),
              );
              if (t != null) await _apply(true, t.hour * 60 + t.minute);
            },
      trailing: Switch(value: _on, onChanged: (v) => _apply(v, _minutes)),
    );
  }
}
