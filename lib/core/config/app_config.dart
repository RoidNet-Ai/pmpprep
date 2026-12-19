import '../ads/ad_config.dart';

/// Central app configuration. All app-wide values flow through here;
/// nothing is hardcoded in widgets.
class AppConfig {
  AppConfig._();

  // Identity
  static const String packageName = 'com.roidnet.pmpprep';
  static const String packageSuffix = 'pmpprep';
  static const String appName = 'PMP Prep';
  static const String storeTitle = 'PMP Practice Test Prep 2027';
  static const String developerName = 'RoidNet';

  // Monetization: free tier + Pro (RevenueCat) + AdMob (5 formats).
  /// Free tier: 35% of every domain, capped at 100 questions per domain
  /// (first in bank order). Bank 559/681/386/374 -> free 100/100/100/100
  /// = 400 of 2,000; a rewarded ad unlocks 10 more in one domain.
  /// Fail-closed: no RevenueCat key / failure / offline keeps paid
  /// content locked and the free tier open; cached Pro unlocks all.
  static const double freeFractionPerDomain = 0.35;
  static const int freeCapPerDomain = 100;
  static const int rewardedUnlockCount = 10;

  /// Free tier: full mock exams per day, drawn from the unlocked pool.
  static const int freeMocksPerDay = 1;
  static bool get adsEnabled => AdConfig.isConfigured;
  static const bool iapEnabled = true;

  /// Full mock: the real paper shape, 180 questions. Domain weights of
  /// the July 2026 exam outline: People 33%, Process 41%, Business
  /// Environment 26%; Agile & Hybrid questions ride inside those domains
  /// in the real paper, here they are their own practice domain and join
  /// the mock through the Process share.
  static const int fullMockQuestionCount = 180;
  static const int fullMockDurationSec = 240 * 60;
  static int? debugExamClockSec;
  static const Map<String, double> domainWeights = {
    'people': 0.33,
    'process': 0.41,
    'business': 0.26,
  };

  // Links (all external links carry UTM tracking).
  static const String website =
      'https://roidnet.com/?utm_source=$packageSuffix';
  static const String whatsapp =
      'https://wa.me/963933025098?utm_source=$packageSuffix';
  static const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=$packageName&utm_source=$packageSuffix';

  // Exam rules
  static const double passScore =
      0.7; // study bar; PMI does not publish a passing percentage
  static const int examTimePerQuestionSec = 77;

  // Daily goal options (questions/day)
  static const List<int> dailyGoalOptions = [10, 20, 30];
  static const int defaultDailyGoal = 20;

  // Standard RoidNet settings/contact config (skills: roidnet-standards)
  static const bool isReligiousApp = false;
  static const String feedbackCollection = 'feedback';
  static String get privacyPolicyUrl =>
      'https://roidnet.com/links/app-privacy.html?utm_source=$packageSuffix';
  static String get termsOfUseUrl =>
      'https://roidnet.com/links/app-terms.html?utm_source=$packageSuffix';
  static String get iqraUrl =>
      'https://roidnet.com/links/iqra.html?utm_source=$packageSuffix';
  static String get ourAppsUrl =>
      'https://roidnet.com/links/apps.html?utm_source=$packageSuffix';
  static String get whatsappChannelUrl =>
      'https://roidnet.com/l/wa-channel/?utm_source=$packageSuffix';
  static const String roidnetUrl = 'https://roidnet.com/';
  static const String supportEmail = 'info@roidnet.com';
  static const String whatsappNumber = '+963933025098';
  static String getWhatsappUrl(String languageCode) {
    final isArabic = languageCode == 'ar';
    final waName = appName;
    final message = isArabic
        ? 'السلام عليكم، أنا قادم من تطبيق ($waName) وأرغب في الاستفسار عن خدمات تطوير التطبيقات مخصصة.'
        : 'Hello, I am coming from ($waName) app and I want to inquire about custom app development services.';
    return 'https://wa.me/${whatsappNumber.replaceAll('+', '').replaceAll(' ', '')}?text=${Uri.encodeComponent(message)}';
  }
}
