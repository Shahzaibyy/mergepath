import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Ad unit ids.
///
/// Release builds use Kingtile's real AdMob units. Debug and profile builds
/// use Google's public test units, so developing and QA never taps a live
/// ad (AdMob treats that as invalid traffic and can limit the account).
/// A `--dart-define=ADMOB_BANNER=...` (or _INTERSTITIAL / _REWARDED) still
/// overrides either.
///
/// The AdMob *app* id lives in android/gradle.properties (`admobAppId`).
abstract final class AdUnits {
  static const _rewarded = String.fromEnvironment('ADMOB_REWARDED');
  static const _interstitial = String.fromEnvironment('ADMOB_INTERSTITIAL');
  static const _banner = String.fromEnvironment('ADMOB_BANNER');

  /// Kingtile on AdMob (publisher pub-4247365943227107).
  static const realBanner = 'ca-app-pub-4247365943227107/9034382217';
  static const realInterstitial = 'ca-app-pub-4247365943227107/5247501243';
  static const realRewarded = 'ca-app-pub-4247365943227107/2576785079';

  /// Real units only when built with `--dart-define=ADS_LIVE=true`.
  /// Without it every build, release included, shows Google test ads, so
  /// closed-testing builds can't generate invalid traffic.
  static const _live = bool.fromEnvironment('ADS_LIVE');

  static bool get _ios => !kIsWeb && Platform.isIOS;

  static String _pick(
    String define,
    String real,
    String testAndroid,
    String testIos,
  ) {
    if (define.isNotEmpty) return define;
    if (_live && kReleaseMode && real.isNotEmpty && !_ios) return real;
    return _ios ? testIos : testAndroid;
  }

  static String get rewarded => _pick(
    _rewarded,
    realRewarded,
    'ca-app-pub-3940256099942544/5224354917',
    'ca-app-pub-3940256099942544/1712485313',
  );

  static String get interstitial => _pick(
    _interstitial,
    realInterstitial,
    'ca-app-pub-3940256099942544/1033173712',
    'ca-app-pub-3940256099942544/4411468910',
  );

  static String get banner => _pick(
    _banner,
    realBanner,
    'ca-app-pub-3940256099942544/9214589741',
    'ca-app-pub-3940256099942544/2934735716',
  );

  static bool get usingTestIds => [
    rewarded,
    interstitial,
    banner,
  ].any((id) => id.startsWith('ca-app-pub-3940256099942544'));
}

/// Result of asking the player to watch a rewarded ad.
enum RewardOutcome {
  /// The ad played to the end: give the reward.
  earned,

  /// The player closed the ad early.
  skipped,

  /// No ad could be loaded (offline, no fill, consent refused).
  unavailable,
}

/// Ads behind an interface so the game logic stays testable and the
/// gameplay code never touches the SDK directly.
abstract interface class AdService {
  /// Gathers consent (UMP) and starts the SDK. Safe to call more than once.
  Future<void> initialize();

  /// True when a rewarded ad is loaded and can be shown right now.
  bool get rewardedReady;

  /// Shows a rewarded ad. Completes when the ad closes.
  Future<RewardOutcome> showRewarded();

  /// Called when the player leaves a finished level (won or lost). Shows an
  /// interstitial if the frequency rules allow it; completes when it closes
  /// (or at once).
  Future<void> maybeShowInterstitial();

  /// Whether banner ads may be requested (SDK started and consent allows).
  bool get bannersAllowed;

  /// True where the law requires an in-app way to change ad consent
  /// (EEA, UK, Switzerland). Settings shows "Ad privacy choices" then.
  Future<bool> privacyOptionsRequired();

  /// Opens Google's consent form so the player can change their choice.
  Future<void> showPrivacyOptions();
}

/// AdMob implementation with pre-loading and simple frequency capping.
class AdMobAdService implements AdService {
  AdMobAdService({
    this.interstitialEvery = 3,
    this.minInterstitialGap = const Duration(seconds: 90),
    this.firstInterstitialAfter = 3,
    this.onFullScreen,
  });

  /// Called with true when a full-screen ad opens and false when it closes,
  /// so the game can pause its music under the ad.
  final void Function(bool showing)? onFullScreen;

  /// A loaded ad is only valid for an hour; older ones are thrown away and
  /// reloaded instead of failing to show.
  static const _maxAdAge = Duration(minutes: 55);

  /// Show an interstitial at most once every [interstitialEvery] levels...
  final int interstitialEvery;

  /// ...and never twice within [minInterstitialGap].
  final Duration minInterstitialGap;

  /// No interstitial until the player has finished this many levels.
  final int firstInterstitialAfter;

  bool _started = false;
  bool _canRequest = false;
  Completer<void>? _init;
  RewardedAd? _rewarded;
  InterstitialAd? _interstitial;
  bool _loadingRewarded = false;
  bool _loadingInterstitial = false;
  int _rewardedRetry = 0;
  DateTime? _lastInterstitial;
  DateTime? _rewardedLoadedAt;
  DateTime? _interstitialLoadedAt;

  /// Last time any full-screen ad closed: no interstitial right after the
  /// player chose to watch a rewarded one.
  DateTime? _lastFullScreen;
  int _interstitialRetry = 0;
  int _levelsFinished = 0;

  static bool _stale(DateTime? loadedAt) =>
      loadedAt == null || DateTime.now().difference(loadedAt) > _maxAdAge;

  @override
  bool get rewardedReady => _rewarded != null;

  @override
  bool get bannersAllowed => _started && _canRequest;

  @override
  Future<void> initialize() {
    final existing = _init;
    if (existing != null) return existing.future;
    final c = _init = Completer<void>();
    unawaited(_doInit().whenComplete(c.complete));
    return c.future;
  }

  Future<void> _doInit() async {
    try {
      await _gatherConsent();
      _canRequest = await ConsentInformation.instance.canRequestAds();
      if (!_canRequest) return;
      await MobileAds.instance.initialize();
      await MobileAds.instance.updateRequestConfiguration(
        RequestConfiguration(
          // Puzzle game for everyone: keep ads family-friendly.
          maxAdContentRating: MaxAdContentRating.pg,
        ),
      );
      _started = true;
      _loadRewarded();
      _loadInterstitial();
    } on Object catch (e) {
      debugPrint('Ads disabled: $e');
    }
  }

  Future<void> _gatherConsent() {
    final done = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
        if (!done.isCompleted) done.complete();
      },
      (_) {
        // Offline or misconfigured: fall back to whatever was stored.
        if (!done.isCompleted) done.complete();
      },
    );
    return done.future.timeout(const Duration(seconds: 8), onTimeout: () {});
  }

  void _loadRewarded() {
    if (!_started || _loadingRewarded || _rewarded != null) return;
    _loadingRewarded = true;
    RewardedAd.load(
      adUnitId: AdUnits.rewarded,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingRewarded = false;
          _rewardedRetry = 0;
          _rewarded = ad;
          _rewardedLoadedAt = DateTime.now();
        },
        onAdFailedToLoad: (e) {
          _loadingRewarded = false;
          // Exponential back-off: 2s, 4s, 8s ... capped at 64s.
          final wait = Duration(seconds: 1 << (++_rewardedRetry).clamp(1, 6));
          Timer(wait, _loadRewarded);
        },
      ),
    );
  }

  void _loadInterstitial() {
    if (!_started || _loadingInterstitial || _interstitial != null) return;
    _loadingInterstitial = true;
    InterstitialAd.load(
      adUnitId: AdUnits.interstitial,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingInterstitial = false;
          _interstitialRetry = 0;
          _interstitial = ad;
          _interstitialLoadedAt = DateTime.now();
        },
        onAdFailedToLoad: (_) {
          _loadingInterstitial = false;
          // Same back-off as rewarded: 2s, 4s ... 64s.
          final wait = Duration(
            seconds: 1 << (++_interstitialRetry).clamp(1, 6),
          );
          Timer(wait, _loadInterstitial);
        },
      ),
    );
  }

  @override
  Future<bool> privacyOptionsRequired() async {
    try {
      await initialize();
      return await ConsentInformation.instance
              .getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> showPrivacyOptions() async {
    final done = Completer<void>();
    try {
      await ConsentForm.showPrivacyOptionsForm((_) {
        if (!done.isCompleted) done.complete();
      });
    } on Object catch (e) {
      debugPrint('Privacy options failed: $e');
      if (!done.isCompleted) done.complete();
    }
    await done.future;
    _canRequest = await ConsentInformation.instance.canRequestAds();
    if (_canRequest && !_started) {
      _init = null;
      await initialize();
    }
  }

  @override
  Future<RewardOutcome> showRewarded() async {
    if (_rewarded != null && _stale(_rewardedLoadedAt)) {
      unawaited(_rewarded!.dispose());
      _rewarded = null;
    }
    final ad = _rewarded;
    if (ad == null) {
      _loadRewarded();
      return RewardOutcome.unavailable;
    }
    _rewarded = null;
    final result = Completer<RewardOutcome>();
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) => onFullScreen?.call(true),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _loadRewarded();
        _closed();
        if (!result.isCompleted) {
          result.complete(
            earned ? RewardOutcome.earned : RewardOutcome.skipped,
          );
        }
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _loadRewarded();
        _closed();
        if (!result.isCompleted) result.complete(RewardOutcome.unavailable);
      },
    );
    await ad.show(onUserEarnedReward: (_, _) => earned = true);
    return result.future;
  }

  void _closed() {
    _lastFullScreen = DateTime.now();
    onFullScreen?.call(false);
  }

  /// Interstitials only at a natural break (leaving a finished level), not
  /// in the first [firstInterstitialAfter] levels, at most every
  /// [interstitialEvery] levels, never within [minInterstitialGap] of the
  /// last one, and never within a minute of any full-screen ad.
  @override
  Future<void> maybeShowInterstitial() async {
    final levelsCompleted = ++_levelsFinished;
    if (_interstitial != null && _stale(_interstitialLoadedAt)) {
      unawaited(_interstitial!.dispose());
      _interstitial = null;
    }
    final ad = _interstitial;
    if (ad == null) {
      _loadInterstitial();
      return;
    }
    if (levelsCompleted < firstInterstitialAfter) return;
    if (levelsCompleted % interstitialEvery != 0) return;
    final last = _lastInterstitial;
    if (last != null && DateTime.now().difference(last) < minInterstitialGap) {
      return;
    }
    final anyAd = _lastFullScreen;
    if (anyAd != null &&
        DateTime.now().difference(anyAd) < const Duration(seconds: 60)) {
      return;
    }
    _interstitial = null;
    _lastInterstitial = DateTime.now();
    final closed = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) => onFullScreen?.call(true),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _loadInterstitial();
        _closed();
        if (!closed.isCompleted) closed.complete();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _loadInterstitial();
        _closed();
        if (!closed.isCompleted) closed.complete();
      },
    );
    await ad.show();
    return closed.future;
  }
}

/// No ads: used by tests and as a fallback. Rewarded ads can be scripted.
class FakeAdService implements AdService {
  FakeAdService({this.outcome = RewardOutcome.earned});

  RewardOutcome outcome;
  int rewardedShown = 0;
  int interstitialsShown = 0;

  @override
  Future<void> initialize() async {}

  @override
  bool get rewardedReady => outcome != RewardOutcome.unavailable;

  @override
  bool get bannersAllowed => false;

  bool privacyRequired = false;
  int privacyShown = 0;

  @override
  Future<bool> privacyOptionsRequired() async => privacyRequired;

  @override
  Future<void> showPrivacyOptions() async => privacyShown++;

  @override
  Future<RewardOutcome> showRewarded() async {
    rewardedShown++;
    return outcome;
  }

  @override
  Future<void> maybeShowInterstitial() async {
    interstitialsShown++;
  }
}
