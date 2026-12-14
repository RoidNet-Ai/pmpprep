import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'reminder_tile.dart';

import 'package:in_app_review/in_app_review.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/billing/billing.dart';
import '../../core/l10n/strings.dart';
import '../paywall/paywall_page.dart';
import '../../core/state/app_state.dart';

import '../../core/widgets/roidnet_settings_section.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // No handler available; ignore.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(progressProvider);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('settingsTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.brightness_6_outlined),
                  title: Text(context.tr('settingsTheme')),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: 'system',
                          label: Text(context.tr('themeSystem')),
                        ),
                        ButtonSegment(
                          value: 'light',
                          label: Text(context.tr('themeLight')),
                        ),
                        ButtonSegment(
                          value: 'dark',
                          label: Text(context.tr('themeDark')),
                        ),
                      ],
                      selected: {progress.themeCode},
                      onSelectionChanged: (s) =>
                          ref.read(progressProvider.notifier).setTheme(s.first),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.language),
                  title: Text(context.tr('settingsLanguage')),
                  trailing: DropdownButton<String>(
                    value: progress.localeCode,
                    underline: const SizedBox.shrink(),
                    items: [
                      DropdownMenuItem(
                        value: 'system',
                        child: Text(context.tr('langSystem')),
                      ),
                      const DropdownMenuItem(
                        value: 'en',
                        child: Text('English'),
                      ),
                      const DropdownMenuItem(
                        value: 'es',
                        child: Text('Español'),
                      ),
                      const DropdownMenuItem(
                        value: 'ar',
                        child: Text('العربية'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        ref.read(progressProvider.notifier).setLocale(v);
                      }
                    },
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.flag_outlined),
                  title: Text(context.tr('settingsDailyGoal')),
                  subtitle: Text(
                    context.tr('settingsDailyGoalSub', {
                      'n': '${progress.dailyGoal}',
                    }),
                  ),
                  trailing: DropdownButton<int>(
                    value: progress.dailyGoal,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final n in AppConfig.dailyGoalOptions)
                        DropdownMenuItem(value: n, child: Text('$n')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        ref.read(progressProvider.notifier).setDailyGoal(v);
                      }
                    },
                  ),
                ),
                const ReminderTile(),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: Text(context.tr('settingsShare')),
                  onTap: () => SharePlus.instance.share(
                    ShareParams(text: AppConfig.playStoreUrl),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.star_outline),
                  title: Text(context.tr('settingsRate')),
                  onTap: () async {
                    try {
                      final r = InAppReview.instance;
                      if (await r.isAvailable()) {
                        await r.requestReview();
                      } else {
                        await r.openStoreListing(
                          appStoreId: '',
                          microsoftStoreId: '',
                        );
                      }
                    } catch (_) {
                      // Store not available yet.
                    }
                  },
                ),
                if (ref.watch(billingProvider).configured) ...[
                  ListTile(
                    leading: const Icon(Icons.workspace_premium_outlined),
                    title: Text(
                      ref.watch(billingProvider).pro
                          ? context.tr('proActive')
                          : context.tr('proUpgrade'),
                    ),
                    onTap: ref.watch(billingProvider).pro
                        ? null
                        : () => context.push(
                            '/paywall',
                            extra: const PaywallArgs(),
                          ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.restore),
                    title: Text(context.tr('restorePurchases')),
                    onTap: () async {
                      final ok = await ref
                          .read(billingProvider.notifier)
                          .restore();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            context.tr(ok ? 'restoreOk' : 'restoreNone'),
                          ),
                        ),
                      );
                    },
                  ),
                ],
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: Text(context.tr('settingsAbout')),
                  onTap: () => context.push('/disclaimer'),
                ),
                ListTile(
                  leading: const Icon(Icons.new_releases_outlined),
                  title: Text(context.tr('settingsWhatsNew')),
                  onTap: () => context.push('/whatsnew'),
                ),
                ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(context.tr('settingsGuides')),
                  onTap: () => context.push('/guides'),
                ),
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: Text(context.tr('settingsPrivacy')),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(ctx.tr('settingsPrivacy')),
                      content: Text(ctx.tr('settingsPrivacyBody')),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(ctx.tr('ok')),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.code),
                  title: Text(context.tr('developedBy')),
                  subtitle: Text(context.tr('customAppPitch')),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.chat),
                      label: Text(context.tr('contactWhatsapp')),
                      onPressed: () => _openUrl(AppConfig.whatsapp),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.language),
                      label: Text(context.tr('website')),
                      onPressed: () => _openUrl(AppConfig.website),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: Icon(
                Icons.delete_forever,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(context.tr('settingsReset')),
              onTap: () async {
                final sure = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(ctx.tr('settingsReset')),
                    content: Text(ctx.tr('settingsResetConfirm')),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(ctx.tr('cancel')),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(ctx.tr('settingsResetYes')),
                      ),
                    ],
                  ),
                );
                if (sure == true) {
                  await ref.read(progressProvider.notifier).resetAll();
                }
              },
            ),
          ),
          const SizedBox(height: 16),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snap) => Center(
              child: Text(
                context.tr('version', {'v': snap.data?.version ?? ''}),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          const SizedBox(height: 12),
          RoidnetSettingsSection(skip: {'developer', 'rate', 'share'}),
        ],
      ),
    );
  }
}
