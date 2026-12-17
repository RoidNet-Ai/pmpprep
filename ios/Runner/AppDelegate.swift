import Flutter
import GoogleMobileAds
import UIKit
import google_mobile_ads
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Let the app delegate carry notification-centre callbacks so a local
    // notification still shows while the app is open; FlutterAppDelegate
    // forwards them to the plugin that scheduled it.
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private static let nativeAdFactory = ListTileNativeAdFactory()

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    FLTGoogleMobileAdsPlugin.registerNativeAdFactory(
      engineBridge.pluginRegistry,
      factoryId: "listTile",
      nativeAdFactory: AppDelegate.nativeAdFactory)
  }
}


/// The app's own native-ad factory (id "listTile"). The main image/video
/// asset renders in a real MediaView bound to the ad's mediaContent, as
/// Google requires; the layout carries a visible "Ad" badge.
class ListTileNativeAdFactory: NSObject, FLTNativeAdFactory {
  func createNativeAd(
    _ nativeAd: NativeAd,
    customOptions: [AnyHashable: Any]? = nil
  ) -> NativeAdView? {
    let adView = NativeAdView()
    adView.translatesAutoresizingMaskIntoConstraints = false

    let badge = UILabel()
    badge.text = "Ad"
    badge.font = .boldSystemFont(ofSize: 12)
    badge.backgroundColor = UIColor(red: 0.98, green: 0.67, blue: 0.0, alpha: 1)
    badge.textColor = .black
    badge.textAlignment = .center

    let iconView = UIImageView()
    iconView.contentMode = .scaleAspectFit
    adView.iconView = iconView
    iconView.image = nativeAd.icon?.image
    iconView.isHidden = nativeAd.icon == nil

    let headline = UILabel()
    headline.font = .boldSystemFont(ofSize: 16)
    headline.numberOfLines = 2
    adView.headlineView = headline
    headline.text = nativeAd.headline

    let advertiser = UILabel()
    advertiser.font = .systemFont(ofSize: 12)
    adView.advertiserView = advertiser
    advertiser.text = nativeAd.advertiser
    advertiser.isHidden = nativeAd.advertiser == nil

    let mediaView = MediaView()
    adView.mediaView = mediaView
    mediaView.mediaContent = nativeAd.mediaContent

    let body = UILabel()
    body.font = .systemFont(ofSize: 14)
    body.numberOfLines = 2
    adView.bodyView = body
    body.text = nativeAd.body
    body.isHidden = nativeAd.body == nil

    let cta = UIButton(type: .system)
    adView.callToActionView = cta
    cta.setTitle(nativeAd.callToAction, for: .normal)
    cta.isHidden = nativeAd.callToAction == nil
    cta.isUserInteractionEnabled = false

    let header = UIStackView(arrangedSubviews: [badge, iconView, headline])
    header.axis = .horizontal
    header.spacing = 10
    header.alignment = .center

    let stack = UIStackView(arrangedSubviews: [header, advertiser, mediaView, body, cta])
    stack.axis = .vertical
    stack.spacing = 8
    stack.translatesAutoresizingMaskIntoConstraints = false
    adView.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: adView.leadingAnchor, constant: 12),
      stack.trailingAnchor.constraint(equalTo: adView.trailingAnchor, constant: -12),
      stack.topAnchor.constraint(equalTo: adView.topAnchor, constant: 12),
      stack.bottomAnchor.constraint(equalTo: adView.bottomAnchor, constant: -12),
      iconView.widthAnchor.constraint(equalToConstant: 40),
      iconView.heightAnchor.constraint(equalToConstant: 40),
      mediaView.heightAnchor.constraint(greaterThanOrEqualToConstant: 120),
    ])

    adView.nativeAd = nativeAd
    return adView
  }
}
