/// RevenueCat public SDK keys, one per platform.
///
/// Committed on purpose, like `SupabaseConfig`: public keys ship inside every
/// binary and can only read the signed-in customer's own entitlements. The
/// secret API key lives in Supabase secrets only (#106).
///
/// An empty key turns billing off on that platform: access stays unchecked,
/// so everything is open.
abstract final class BillingConfig {
  static const String android = 'goog_ZLZgoWBtzvjnNvTFRKqXaQbBwWY';
  static const String ios = 'appl_kSoNcifRXbsCpayUgPGlAfdJKxP';

  /// A web config (RevenueCat Billing, Stripe or Paddle) in the project.
  static const String web = '';
}
