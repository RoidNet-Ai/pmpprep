// RoidNet standard settings section (skills: flutter/reference/settings-page.md).
// Self-contained: needs only AppConfig, url_launcher, share_plus,
// in_app_review and package_info_plus. Locale comes from the app's Locale.
import 'package:material_ui/material_ui.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';

const Map<String, Map<String, String>> _roidnetStrings = {
  'en': {
    'rate': 'Rate the app',
    'feedback': 'Send feedback',
    'share': 'Share the app',
    'shareText': 'Try this app:',
    'apps': 'More apps from RoidNet',
    'channel': 'Our apps channel (WhatsApp)',
    'iqra': 'Iqra Academy courses',
    'privacy': 'Privacy Policy',
    'terms': 'Terms of Use',
    'dev': 'Developed by RoidNet',
    'contact': 'Contact us on WhatsApp',
    'website': 'Website',
    'version': 'Version',
  },
  'ar': {
    'rate': 'قيّم التطبيق',
    'feedback': 'أرسل ملاحظاتك',
    'share': 'شارك التطبيق',
    'shareText': 'جرّب هذا التطبيق:',
    'apps': 'المزيد من تطبيقات رويد نت',
    'channel': 'قناة تطبيقاتنا (واتساب)',
    'iqra': 'دورات أكاديمية إقرأ',
    'privacy': 'سياسة الخصوصية',
    'terms': 'شروط الاستخدام',
    'dev': 'تطوير RoidNet',
    'contact': 'تواصل معنا عبر واتساب',
    'website': 'الموقع الإلكتروني',
    'version': 'الإصدار',
  },
  'tr': {
    'rate': 'Uygulamayı değerlendir',
    'feedback': 'Geri bildirim gönder',
    'share': 'Uygulamayı paylaş',
    'shareText': 'Bu uygulamayı dene:',
    'apps': 'RoidNet uygulamaları',
    'channel': 'Uygulama kanalımız (WhatsApp)',
    'iqra': 'Iqra Academy kursları',
    'privacy': 'Gizlilik Politikası',
    'terms': 'Kullanım Koşulları',
    'dev': 'Geliştirici: RoidNet',
    'contact': 'WhatsApp ile bize ulaşın',
    'website': 'Web sitesi',
    'version': 'Sürüm',
  },
};

Future<void> _roidnetLaunch(String url) async {
  final uri = Uri.parse(url);
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

/// Standard RoidNet settings items. Items the page already has are skipped
/// through [skip] (keys: rate, feedback, share, apps, channel, privacy,
/// terms, developer).
class RoidnetSettingsSection extends StatelessWidget {
  const RoidnetSettingsSection({super.key, this.skip = const {}});

  final Set<String> skip;

  @override
  Widget build(BuildContext context) {
    final code = Localizations.localeOf(context).languageCode;
    final s = _roidnetStrings[code] ?? _roidnetStrings['en']!;
    String t(String k) => s[k] ?? _roidnetStrings['en']![k]!;
    final tiles = <Widget>[];
    void add(String key, IconData icon, String label, VoidCallback onTap) {
      if (skip.contains(key)) return;
      tiles.add(
        ListTile(leading: Icon(icon), title: Text(label), onTap: onTap),
      );
    }

    add('rate', Icons.star_rate_rounded, t('rate'), () async {
      final r = InAppReview.instance;
      try {
        if (await r.isAvailable()) {
          await r.requestReview();
          return;
        }
      } catch (_) {}
      await _roidnetLaunch(AppConfig.playStoreUrl);
    });
    add('feedback', Icons.feedback_outlined, t('feedback'), () {
      _roidnetLaunch(
        'mailto:${AppConfig.supportEmail}?subject=${Uri.encodeComponent('${AppConfig.packageName} feedback')}',
      );
    });
    if (!skip.contains('share')) {
      tiles.add(
        Builder(
          builder: (tileContext) => ListTile(
            leading: const Icon(Icons.ios_share),
            title: Text(t('share')),
            onTap: () {
              final box = tileContext.findRenderObject() as RenderBox?;
              SharePlus.instance.share(
                ShareParams(
                  text: '${t('shareText')} ${AppConfig.playStoreUrl}',
                  sharePositionOrigin: box != null
                      ? box.localToGlobal(Offset.zero) & box.size
                      : null,
                ),
              );
            },
          ),
        ),
      );
    }
    add(
      'apps',
      Icons.apps_rounded,
      t('apps'),
      () => _roidnetLaunch(AppConfig.ourAppsUrl),
    );
    add(
      'channel',
      Icons.campaign_outlined,
      t('channel'),
      () => _roidnetLaunch(AppConfig.whatsappChannelUrl),
    );
    if (AppConfig.isReligiousApp) {
      add(
        'iqra',
        Icons.school_outlined,
        t('iqra'),
        () => _roidnetLaunch(AppConfig.iqraUrl),
      );
    }
    add(
      'privacy',
      Icons.privacy_tip_outlined,
      t('privacy'),
      () => _roidnetLaunch(AppConfig.privacyPolicyUrl),
    );
    add(
      'terms',
      Icons.description_outlined,
      t('terms'),
      () => _roidnetLaunch(AppConfig.termsOfUseUrl),
    );
    if (!skip.contains('developer')) {
      tiles.add(const Divider(height: 1));
      tiles.add(
        ListTile(
          leading: const Icon(Icons.chat_outlined),
          title: Text(t('contact')),
          subtitle: Text(
            AppConfig.contactPhone,
            textDirection: TextDirection.ltr,
          ),
          onTap: () => _roidnetLaunch(AppConfig.getWhatsappUrl(code)),
        ),
      );
      tiles.add(
        ListTile(
          leading: const Icon(Icons.language),
          title: Text(t('website')),
          subtitle: const Text('roidnet.com'),
          onTap: () => _roidnetLaunch(AppConfig.roidnetUrl),
        ),
      );
      tiles.add(
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(t('dev')),
          subtitle: FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (c, snap) =>
                Text('${t('version')}: ${snap.data?.version ?? ''}'),
          ),
        ),
      );
    }
    if (tiles.isEmpty) return const SizedBox.shrink();
    return Card(child: Column(children: tiles));
  }
}
