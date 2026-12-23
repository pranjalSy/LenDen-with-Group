import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../core/theme/app_theme.dart';
import '../online/online_providers.dart';

/// The banner's AdMob unit. Google's test unit unless the build passes
/// `--dart-define=ADMOB_BANNER_ID=...` (the App ID is in build.gradle.kts).
const String kBannerUnitId = String.fromEnvironment(
  'ADMOB_BANNER_ID',
  defaultValue: 'ca-app-pub-3940256099942544/9214589741',
);

/// Off unless bootstrap.dart turns it on, so tests never touch the ads SDK.
final adsEnabledProvider = Provider<bool>((ref) => false);

/// Consent first (Google's own form, only where the law asks for it), then
/// the SDK. True when ads may be requested. Started by the first [AdBanner]
/// that is built, so it never slows down opening or unlocking the app.
final adsReadyProvider = FutureProvider<bool>((ref) async {
  if (!ref.watch(adsEnabledProvider)) return false;
  // Asked again when the internet comes back.
  if (!ref.watch(onlineProvider)) return false;
  try {
    final asked = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      asked.complete,
      (_) => asked.complete(), // offline: the last answer still counts
    );
    await asked.future;
    await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
    if (!await ConsentInformation.instance.canRequestAds()) return false;
    await MobileAds.instance.initialize();
    return true;
  } on Object {
    return false; // ads must never break the ledger
  }
}, retry: (_, _) => null);

/// True where the user must be able to change their ad choice in Settings.
final adChoicesNeededProvider = FutureProvider<bool>((ref) async {
  if (!await ref.watch(adsReadyProvider.future)) return false;
  return await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;
}, retry: (_, _) => null);

/// Opens Google's ad choices form again.
Future<void> showAdChoices() => ConsentForm.showPrivacyOptionsForm((_) {});

/// One banner at the end of a list (Home, Groups). Never on the lock screen,
/// a form, or a friend's ledger. Takes no room until an ad has loaded, so
/// offline there is no gap. The request carries nothing from the ledger, and
/// asks for ads that are not based on the user's activity.
class AdBanner extends ConsumerStatefulWidget {
  const AdBanner({super.key});

  @override
  ConsumerState<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends ConsumerState<AdBanner> with AutomaticKeepAliveClientMixin {
  BannerAd? _ad;
  AdSize? _size;
  bool _asked = false;

  // Scrolling away and back shows the same ad instead of loading another.
  @override
  bool get wantKeepAlive => _ad != null;

  Future<void> _load(int width) async {
    _asked = true;
    final ad = BannerAd(
      adUnitId: kBannerUnitId,
      size: AdSize.getInlineAdaptiveBannerAdSize(width, 100),
      request: const AdRequest(nonPersonalizedAds: true),
      listener: BannerAdListener(
        onAdLoaded: (ad) async {
          final size = await (ad as BannerAd).getPlatformAdSize();
          if (mounted) setState(() => _size = size);
        },
        onAdFailedToLoad: (ad, error) {
          if (kDebugMode) debugPrint('Ad failed: $error');
          ad.dispose();
          _ad = null;
          if (mounted) updateKeepAlive();
        },
      ),
    );
    _ad = ad;
    updateKeepAlive();
    await ad.load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final ready = ref.watch(adsReadyProvider).value ?? false;
    // One that failed for want of internet gets another go.
    ref.listen(onlineProvider, (_, on) {
      if (on && _ad == null) setState(() => _asked = false);
    });
    return LayoutBuilder(
      builder: (context, box) {
        if (ready && !_asked) {
          _asked = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _load(box.maxWidth.truncate());
          });
        }
        final ad = _ad, size = _size;
        if (ad == null || size == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: Ld.space6),
          child: Center(
            child: SizedBox(width: size.width.toDouble(), height: size.height.toDouble(), child: AdWidget(ad: ad)),
          ),
        );
      },
    );
  }
}
