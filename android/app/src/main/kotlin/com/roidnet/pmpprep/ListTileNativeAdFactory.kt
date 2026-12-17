package com.roidnet.pmpprep

import android.content.Context
import android.view.LayoutInflater
import android.view.View
import android.widget.Button
import android.widget.ImageView
import android.widget.TextView
import com.google.android.gms.ads.nativead.MediaView
import com.google.android.gms.ads.nativead.NativeAd
import com.google.android.gms.ads.nativead.NativeAdView
import io.flutter.plugins.googlemobileads.NativeAdFactory

/**
 * The app's own native-ad factory (id "listTile"). The main image/video
 * asset renders in a real MediaView bound to the ad's mediaContent, as
 * Google requires; the layout carries a visible "Ad" badge.
 */
class ListTileNativeAdFactory(private val context: Context) :
    NativeAdFactory {

    override fun createNativeAd(
        nativeAd: NativeAd,
        customOptions: MutableMap<String, Any>?
    ): NativeAdView {
        val adView = LayoutInflater.from(context)
            .inflate(R.layout.native_ad_list_tile, null) as NativeAdView

        val mediaView = adView.findViewById<MediaView>(R.id.ad_media)
        adView.mediaView = mediaView
        mediaView.mediaContent = nativeAd.mediaContent

        val headline = adView.findViewById<TextView>(R.id.ad_headline)
        adView.headlineView = headline
        headline.text = nativeAd.headline

        val body = adView.findViewById<TextView>(R.id.ad_body)
        adView.bodyView = body
        if (nativeAd.body == null) {
            body.visibility = View.GONE
        } else {
            body.visibility = View.VISIBLE
            body.text = nativeAd.body
        }

        val advertiser = adView.findViewById<TextView>(R.id.ad_advertiser)
        adView.advertiserView = advertiser
        if (nativeAd.advertiser == null) {
            advertiser.visibility = View.GONE
        } else {
            advertiser.visibility = View.VISIBLE
            advertiser.text = nativeAd.advertiser
        }

        val icon = adView.findViewById<ImageView>(R.id.ad_app_icon)
        adView.iconView = icon
        if (nativeAd.icon == null) {
            icon.visibility = View.GONE
        } else {
            icon.visibility = View.VISIBLE
            icon.setImageDrawable(nativeAd.icon?.drawable)
        }

        val cta = adView.findViewById<Button>(R.id.ad_call_to_action)
        adView.callToActionView = cta
        if (nativeAd.callToAction == null) {
            cta.visibility = View.GONE
        } else {
            cta.visibility = View.VISIBLE
            cta.text = nativeAd.callToAction
        }

        adView.setNativeAd(nativeAd)
        return adView
    }
}
