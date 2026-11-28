/// Canonical feature keys for MELSAVA Pay & Use passes and MELSAVA+ membership.
class FeatureGateKeys {
  FeatureGateKeys._();

  static const String ghostMode = 'ghost_mode';
  static const String passportCity = 'passport_city';
  static const String priorityWaitlist = 'priority_waitlist';
  static const String circleBoost = 'circle_boost';
  static const String recurringCircles = 'recurring_circles';
  static const String friendPlusOne = 'friend_plus_one';
  static const String unlimitedRsvps = 'unlimited_rsvps';
  static const String unlimitedSparks = 'unlimited_sparks';
  static const String seeWhoSparked = 'see_who_sparked';
}

/// Server-configured gate metadata for a monetizable feature.
class FeatureGateConfig {
  final String featureKey;
  final String title;
  final String description;
  final String gateType; // 'free' | 'plus' | 'pass'
  final String betaMode; // 'free' | 'beta_free_claim' | 'locked'
  final int passPriceInr;
  final double passPriceUsd;
  final bool plusIncluded;

  const FeatureGateConfig({
    required this.featureKey,
    required this.title,
    required this.description,
    required this.gateType,
    this.betaMode = 'beta_free_claim',
    this.passPriceInr = 49,
    this.passPriceUsd = 0.99,
    this.plusIncluded = true,
  });

  factory FeatureGateConfig.fromJson(Map<String, dynamic> json) {
    return FeatureGateConfig(
      featureKey: json['feature_key']?.toString() ?? '',
      title: json['title']?.toString() ?? 'MELSAVA Perk',
      description: json['description']?.toString() ?? '',
      gateType: json['gate_type']?.toString() ?? 'pass',
      betaMode: json['beta_mode']?.toString() ?? 'beta_free_claim',
      passPriceInr: (json['pass_price_inr'] as num?)?.toInt() ?? 49,
      passPriceUsd: (json['pass_price_usd'] as num?)?.toDouble() ?? 0.99,
      plusIncluded: (json['plus_included'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'feature_key': featureKey,
    'title': title,
    'description': description,
    'gate_type': gateType,
    'beta_mode': betaMode,
    'pass_price_inr': passPriceInr,
    'pass_price_usd': passPriceUsd,
    'plus_included': plusIncluded,
  };

  static const Map<String, FeatureGateConfig> defaults = {
    FeatureGateKeys.ghostMode: FeatureGateConfig(
      featureKey: FeatureGateKeys.ghostMode,
      title: 'Incognito Ghost Mode',
      description:
          'Browse experiences privately without appearing on local activity radars.',
      gateType: 'plus',
      betaMode: 'beta_free_claim',
      passPriceInr: 99,
      passPriceUsd: 1.99,
      plusIncluded: true,
    ),
    FeatureGateKeys.passportCity: FeatureGateConfig(
      featureKey: FeatureGateKeys.passportCity,
      title: 'Worldwide Passport',
      description:
          'Switch your discovery city to any destination worldwide before traveling.',
      gateType: 'plus',
      betaMode: 'beta_free_claim',
      passPriceInr: 99,
      passPriceUsd: 1.99,
      plusIncluded: true,
    ),
    FeatureGateKeys.priorityWaitlist: FeatureGateConfig(
      featureKey: FeatureGateKeys.priorityWaitlist,
      title: 'Priority Waitlist Jump',
      description:
          'Move ahead in full-circle waitlists and receive instant spot alerts.',
      gateType: 'pass',
      betaMode: 'beta_free_claim',
      passPriceInr: 49,
      passPriceUsd: 0.99,
      plusIncluded: true,
    ),
    FeatureGateKeys.circleBoost: FeatureGateConfig(
      featureKey: FeatureGateKeys.circleBoost,
      title: 'Boost Your Circle',
      description:
          'Feature your hosted circle in Trending and notify matching locals.',
      gateType: 'pass',
      betaMode: 'beta_free_claim',
      passPriceInr: 79,
      passPriceUsd: 1.49,
      plusIncluded: true,
    ),
    FeatureGateKeys.recurringCircles: FeatureGateConfig(
      featureKey: FeatureGateKeys.recurringCircles,
      title: 'Recurring Weekly Circles',
      description:
          'Schedule automatic weekly or bi-weekly recurring community meetups.',
      gateType: 'plus',
      betaMode: 'beta_free_claim',
      passPriceInr: 149,
      passPriceUsd: 2.99,
      plusIncluded: true,
    ),
    FeatureGateKeys.friendPlusOne: FeatureGateConfig(
      featureKey: FeatureGateKeys.friendPlusOne,
      title: '+1 Bring a Friend Pass',
      description:
          'Reserve two adjacent spots and invite a friend with one shared link.',
      gateType: 'pass',
      betaMode: 'beta_free_claim',
      passPriceInr: 49,
      passPriceUsd: 0.99,
      plusIncluded: true,
    ),
    FeatureGateKeys.unlimitedRsvps: FeatureGateConfig(
      featureKey: FeatureGateKeys.unlimitedRsvps,
      title: 'Unlimited Active RSVPs',
      description:
          'Hold more than 2 upcoming circle reservations at the same time.',
      gateType: 'plus',
      betaMode: 'beta_free_claim',
      passPriceInr: 79,
      passPriceUsd: 1.49,
      plusIncluded: true,
    ),
    FeatureGateKeys.unlimitedSparks: FeatureGateConfig(
      featureKey: FeatureGateKeys.unlimitedSparks,
      title: 'Unlimited Daily Sparks',
      description:
          'Send unlimited Sparks and meetup invites every day without the 5/day limit.',
      gateType: 'plus',
      betaMode: 'beta_free_claim',
      passPriceInr: 99,
      passPriceUsd: 1.99,
      plusIncluded: true,
    ),
    FeatureGateKeys.seeWhoSparked: FeatureGateConfig(
      featureKey: FeatureGateKeys.seeWhoSparked,
      title: 'See Who Sparked You',
      description:
          'Reveal everyone nearby who already sent you a Spark and match instantly.',
      gateType: 'plus',
      betaMode: 'beta_free_claim',
      passPriceInr: 149,
      passPriceUsd: 2.99,
      plusIncluded: true,
    ),
  };
}

/// Active entitlement state for the signed-in user.
class UserEntitlements {
  final String planTier; // 'free' | 'plus'
  final bool plusActive;
  final bool betaFounderGranted;
  final Map<String, int> passCredits;
  final Map<String, FeatureGateConfig> gates;

  const UserEntitlements({
    this.planTier = 'free',
    this.plusActive = false,
    this.betaFounderGranted = false,
    this.passCredits = const {},
    this.gates = FeatureGateConfig.defaults,
  });

  int creditsFor(String featureKey) => passCredits[featureKey] ?? 0;

  bool hasAccess(String featureKey) {
    final gate = gates[featureKey] ?? FeatureGateConfig.defaults[featureKey];
    if (gate != null && gate.betaMode == 'free') return true;
    if (plusActive && (gate?.plusIncluded ?? true)) return true;
    return creditsFor(featureKey) > 0;
  }

  FeatureGateConfig gateFor(String featureKey) {
    return gates[featureKey] ??
        FeatureGateConfig.defaults[featureKey] ??
        FeatureGateConfig(
          featureKey: featureKey,
          title: 'Premium Feature',
          description: 'Unlock this feature with a Pay & Use Pass or MELSAVA+.',
          gateType: 'pass',
        );
  }

  UserEntitlements copyWith({
    String? planTier,
    bool? plusActive,
    bool? betaFounderGranted,
    Map<String, int>? passCredits,
    Map<String, FeatureGateConfig>? gates,
  }) {
    return UserEntitlements(
      planTier: planTier ?? this.planTier,
      plusActive: plusActive ?? this.plusActive,
      betaFounderGranted: betaFounderGranted ?? this.betaFounderGranted,
      passCredits: passCredits ?? this.passCredits,
      gates: gates ?? this.gates,
    );
  }

  factory UserEntitlements.fromJson(Map<String, dynamic> json) {
    final gatesMap = Map<String, FeatureGateConfig>.from(
      FeatureGateConfig.defaults,
    );
    final rawGates = json['feature_gates'];
    if (rawGates is List) {
      for (final item in rawGates.whereType<Map>()) {
        final cfg = FeatureGateConfig.fromJson(Map<String, dynamic>.from(item));
        if (cfg.featureKey.isNotEmpty) {
          gatesMap[cfg.featureKey] = cfg;
        }
      }
    }

    final creditsMap = <String, int>{};
    final rawCredits = json['pass_credits'];
    if (rawCredits is Map) {
      rawCredits.forEach((k, v) {
        creditsMap[k.toString()] = (v as num?)?.toInt() ?? 0;
      });
    }

    return UserEntitlements(
      planTier: json['plan_tier']?.toString() ?? 'free',
      plusActive: json['plus_active'] == true,
      betaFounderGranted: json['beta_founder_granted'] == true,
      passCredits: creditsMap,
      gates: gatesMap,
    );
  }
}
