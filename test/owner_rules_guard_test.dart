import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pmpprep/core/config/app_config.dart';
import 'package:pmpprep/core/l10n/digits.dart';

/// Owner rules guard (2026-12-15/16): Latin digits in every language,
/// Syrian WhatsApp button only with no number shown as text and the
/// development-intent message, banner above a slim bottom bar, native
/// ads with a real MediaView on both platforms, discount offer after
/// closing the first paywall, no banned claim words.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('digits are Latin in Arabic too', () {
    expect(localizeDigits('0123456789', 'ar'), '0123456789');
    expect(localizeDigits('83%', 'ar'), '83%');
    expect(toLatinDigits('٨٣٪'), '83%');
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is File && f.path.endsWith('.dart')) {
        final text = f.readAsStringSync();
        // digits.dart holds the conversion table itself.
        if (f.path.endsWith('digits.dart')) continue;
        expect(
          RegExp(r'[٠-٩]').hasMatch(text),
          isFalse,
          reason: '${f.path} contains Arabic-Indic digits',
        );
      }
    }
  });

  test('WhatsApp is the Syrian number, button only, dev-intent message', () {
    expect(AppConfig.whatsappNumber, '+963933025098');
    final url = AppConfig.getWhatsappUrl('ar');
    expect(url, contains('wa.me/963933025098'));
    expect(
      Uri.decodeComponent(url),
      contains('أرغب في الاستفسار عن خدمات تطوير التطبيقات'),
    );
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is File && f.path.endsWith('.dart')) {
        final text = f.readAsStringSync();
        expect(
          text.contains('905510185488'),
          isFalse,
          reason: '${f.path} contains the Turkish number',
        );
        expect(
          text.contains('contactPhone'),
          isFalse,
          reason: '${f.path} shows a phone number as text',
        );
      }
    }
  });

  test('banner above a slim bottom bar, collapsing when unfilled', () {
    final app = read('lib/app.dart');
    expect(app.indexOf('BannerAdBar'), lessThan(app.indexOf('NavigationBar(')));
    expect(app, contains('height: 60'));
    final banner = read('lib/core/ads/banner_ad_bar.dart');
    expect(banner, contains('SizedBox.shrink()'));
  });

  test('native ad factory with real MediaView on Android and iOS', () {
    final android = read(
      'android/app/src/main/kotlin/com/roidnet/pmpprep/ListTileNativeAdFactory.kt',
    );
    expect(android, contains('MediaView'));
    expect(android, contains('mediaContent'));
    final layout = read(
      'android/app/src/main/res/layout/native_ad_list_tile.xml',
    );
    expect(layout, contains('com.google.android.gms.ads.nativead.MediaView'));
    expect(layout, contains('android:text="Ad"'));
    final ios = read('ios/Runner/AppDelegate.swift');
    expect(ios, contains('MediaView()'));
    expect(ios, contains('mediaContent'));
    expect(ios, contains('registerNativeAdFactory'));
    final tile = read('lib/core/ads/native_ad_tile.dart');
    expect(tile, contains("factoryId: 'listTile'"));
    expect(
      read('lib/features/practice/practice_page.dart'),
      contains('NativeAdTile'),
    );
  });

  test('closing first paywall shows discount, closing that goes home', () {
    final paywall = read('lib/features/paywall/paywall_page.dart');
    expect(paywall, contains('welcome: true'));
    expect(paywall, contains("context.go('/home')"));
    final billing = read('lib/core/billing/billing.dart');
    expect(billing, contains('pro_yearly_discount'));
    expect(billing, contains('pro_lifetime_discount'));
  });

  test('project-board identity: Gantt, kanban and task cards on Home', () {
    final home = read('lib/features/home/home_page.dart');
    expect(home, contains('GanttChart'));
    expect(home, contains('KanbanColumn'));
    expect(home, contains('TaskCard'));
    final board = read('lib/core/widgets/project_board.dart');
    expect(board, contains('MilestoneSteps'));
    expect(
      read('lib/features/onboarding/onboarding_page.dart'),
      contains('MilestoneSteps'),
    );
    expect(
      read('lib/features/paywall/paywall_page.dart'),
      contains('GanttChart'),
    );
  });

  test('rewarded entry visible on Home before free quota ends', () {
    expect(read('lib/features/home/home_page.dart'), contains('_RewardedCard'));
  });

  test('no banned claim words in user strings', () {
    final strings = read('lib/core/l10n/strings.dart').toLowerCase();
    for (final w in ['guaranteed', 'ad-free', 'ad free', '#1']) {
      expect(strings.contains(w), isFalse, reason: 'banned word: $w');
    }
  });

  test('adaptive icon exists with the purple shield foreground', () {
    expect(
      File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml')
          .existsSync(),
      isTrue,
    );
    for (final d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      expect(
        File('android/app/src/main/res/mipmap-$d/ic_launcher_foreground.png')
            .existsSync(),
        isTrue,
      );
      expect(
        File('android/app/src/main/res/mipmap-$d/ic_launcher.png').existsSync(),
        isTrue,
      );
    }
  });
}
