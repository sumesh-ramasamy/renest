/// Build-time configuration. Everything here is safe to ship in the
/// binary (RevenueCat public SDK keys are designed to be embedded).
abstract final class RenestConfig {
  /// RevenueCat public SDK keys: dashboard -> Project -> API keys.
  /// Purchases stay disabled (paywall shows packs, buttons inert)
  /// until these are real.
  static const revenueCatAppleKey = 'REPLACE_WITH_APPLE_KEY';
  static const revenueCatGoogleKey = 'REPLACE_WITH_GOOGLE_KEY';

  static bool get purchasesConfigured =>
      !revenueCatAppleKey.contains('REPLACE') ||
      !revenueCatGoogleKey.contains('REPLACE');

  /// Credit packs. Product IDs must match App Store Connect /
  /// Play Console / RevenueCat exactly.
  static const packs = [
    (id: 'renest_credits_10', designs: 10, fallbackPrice: r'$2.99', tag: null),
    (
      id: 'renest_credits_30',
      designs: 30,
      fallbackPrice: r'$4.99',
      tag: 'Most popular'
    ),
    (
      id: 'renest_credits_100',
      designs: 100,
      fallbackPrice: r'$12.99',
      tag: 'Best value'
    ),
  ];

  static const supportEmail = 'sumesh.ramasamy@gmail.com';
  static const privacyPolicyUrl = 'https://example.com/privacy.html';
  static const termsUrl = 'https://example.com/terms.html';
}
