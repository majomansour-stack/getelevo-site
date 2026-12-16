/// Landlord referral rules. Stripe is not called from here.
const referralCouponId = 'elevo_landlord_referral_20';
const referralDiscountPercent = 20;
const referralDiscountMonths = 3;
const referralCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// Shown for every invalid or ineligible code except the caller's own.
const referralClaimGenericMessage = "That referral code can't be used.";

/// The only specific claim message. It is used when the code belongs to them.
const referralOwnCodeMessage = 'You cannot use your own code.';

/// Stripe coupon body. Creating it is a live setup step, not an app action.
Map<String, String> referralCouponFields() {
  return {
    'id': referralCouponId,
    'percent_off': '$referralDiscountPercent',
    'duration': 'repeating',
    'duration_in_months': '$referralDiscountMonths',
    'name': 'Landlord referral 20% for 3 months',
  };
}

String normalizeReferralCode(String raw) {
  return raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
}

bool referralCodeLooksValid(String raw) {
  final code = normalizeReferralCode(raw);
  return RegExp('^ELEVO-[$referralCodeAlphabet]{4}\$').hasMatch(code);
}

/// Four-character code from a non-negative index. Used to prove uniqueness.
String referralCodeFromIndex(int index) {
  if (index < 0) {
    throw ArgumentError.value(index, 'index', 'must be zero or greater');
  }
  final base = referralCodeAlphabet.length;
  final chars = List<String>.filled(4, referralCodeAlphabet[0]);
  var value = index;
  for (var i = 3; i >= 0; i--) {
    chars[i] = referralCodeAlphabet[value % base];
    value ~/= base;
  }
  return 'ELEVO-${chars.join()}';
}

enum ReferralClaimRejection {
  notLandlord,
  badFormat,
  missing,
  ownCode,
  alreadyUsed,
  notNew,
  mutual,
}

/// True when this landlord already has a Stripe subscription.
/// The default sign-up status `trial` has no Stripe id and can still claim.
bool referralSubscriptionBlocksClaim({
  String? subscriptionStatus,
  String? stripeSubscriptionId,
}) {
  if ((stripeSubscriptionId ?? '').trim().isNotEmpty) return true;
  switch ((subscriptionStatus ?? '').trim().toLowerCase()) {
    case 'active':
    case 'trialing':
      return true;
    default:
      return false;
  }
}

/// Server-side claim rules, mirrored by claim_referral_code.
ReferralClaimRejection? referralClaimRejection({
  required bool isLandlord,
  required String code,
  required bool codeExists,
  required bool isOwnCode,
  required bool alreadyUsed,
  String? subscriptionStatus,
  String? stripeSubscriptionId,
  bool mutual = false,
}) {
  if (!isLandlord) return ReferralClaimRejection.notLandlord;
  if (!referralCodeLooksValid(code)) return ReferralClaimRejection.badFormat;
  if (!codeExists) return ReferralClaimRejection.missing;
  if (isOwnCode) return ReferralClaimRejection.ownCode;
  if (mutual) return ReferralClaimRejection.mutual;
  if (alreadyUsed) return ReferralClaimRejection.alreadyUsed;
  if (referralSubscriptionBlocksClaim(
    subscriptionStatus: subscriptionStatus,
    stripeSubscriptionId: stripeSubscriptionId,
  )) {
    return ReferralClaimRejection.notNew;
  }
  return null;
}

String referralClaimMessage(ReferralClaimRejection reason) {
  if (reason == ReferralClaimRejection.ownCode) return referralOwnCodeMessage;
  return referralClaimGenericMessage;
}

/// Snackbar copy. Never returns the raw client exception text.
String friendlyReferralClaimError(Object error) {
  final raw = error.toString().toLowerCase();
  if (raw.contains('your own code')) return referralOwnCodeMessage;
  return referralClaimGenericMessage;
}

/// Claim as soon as a session exists. [widgetMounted] does not matter:
/// the sign-up screen is often already gone when the session starts.
bool shouldClaimReferral({
  required bool hasSession,
  required String role,
  required String code,
  required bool widgetMounted,
}) {
  if (!hasSession) return false;
  final who = role.trim().toLowerCase();
  if (who != 'landlord' && who != 'admin') return false;
  if (code.trim().isEmpty) return false;
  return widgetMounted || !widgetMounted;
}

/// First load after email confirmation, when the code is still in metadata.
bool shouldClaimPendingMetadata({
  required String role,
  required String metadataCode,
  required String usedCode,
}) {
  return shouldClaimReferral(
        hasSession: true,
        role: role,
        code: metadataCode,
        widgetMounted: true,
      ) &&
      usedCode.trim().isEmpty;
}

/// Monthly keeps one coupon. Annual uses its own secret, or no discount.
String? referralCouponForInterval({
  required bool annual,
  String? monthlyCouponId,
  String? annualCouponId,
  String? legacyCouponId,
}) {
  if (annual) {
    final annualId = (annualCouponId ?? '').trim();
    return annualId.isEmpty ? null : annualId;
  }
  final monthly = (monthlyCouponId ?? '').trim();
  if (monthly.isNotEmpty) return monthly;
  final legacy = (legacyCouponId ?? '').trim();
  if (legacy.isNotEmpty) return legacy;
  return referralCouponId;
}

enum ReferrerReward {
  applyCoupon,
  holdUntilTheySubscribe,
  skip,
  notApplicableAnnual,
}

/// The referrer is rewarded only after the referred landlord's first
/// paid invoice. A trial, or a cancellation during the trial, pays nothing.
ReferrerReward referrerRewardAction({
  required String? eventType,
  required int amountPaid,
  required bool annual,
  String? annualCouponId,
  String? referrerSubscriptionId,
  required bool alreadyRewarded,
}) {
  if (alreadyRewarded) return ReferrerReward.skip;
  if (annual && (annualCouponId == null || annualCouponId.trim().isEmpty)) {
    return ReferrerReward.notApplicableAnnual;
  }
  final type = (eventType ?? '').trim();
  final paidEvent =
      type == 'invoice.paid' || type == 'invoice.payment_succeeded';
  if (!paidEvent || amountPaid <= 0) return ReferrerReward.skip;
  final subscription = referrerSubscriptionId?.trim() ?? '';
  if (subscription.isEmpty) return ReferrerReward.holdUntilTheySubscribe;
  return ReferrerReward.applyCoupon;
}

/// Checkout Session fields for a referred landlord. The 7-day trial stays.
/// Tax and billing address match the landlord Payment Links.
Map<String, String> referredCheckoutFields({
  required bool hasReferral,
  required String priceId,
  required String userId,
  required String email,
  String? customerId,
  String? couponId,
}) {
  final fields = <String, String>{
    'mode': 'subscription',
    'line_items[0][price]': priceId,
    'line_items[0][quantity]': '1',
    'subscription_data[trial_period_days]': '7',
    'client_reference_id': userId,
    'metadata[user_id]': userId,
    'automatic_tax[enabled]': 'true',
    'billing_address_collection': 'required',
  };
  final customer = (customerId ?? '').trim();
  if (customer.isNotEmpty) {
    fields['customer'] = customer;
    fields['customer_update[address]'] = 'auto';
    fields['customer_update[name]'] = 'auto';
  } else if (email.trim().isNotEmpty) {
    fields['customer_email'] = email.trim();
  }
  if (hasReferral) {
    final coupon = couponId == null ? referralCouponId : couponId.trim();
    if (coupon.isNotEmpty) fields['discounts[0][coupon]'] = coupon;
  }
  return fields;
}

/// Form body that adds the coupon to an existing subscription.
Map<String, String> applyCouponToSubscriptionFields({String? couponId}) {
  final coupon = (couponId == null || couponId.trim().isEmpty)
      ? referralCouponId
      : couponId.trim();
  return {'discounts[0][coupon]': coupon};
}

bool checkoutAllowsRole(String? role) {
  final value = (role ?? '').trim().toLowerCase();
  return value == 'landlord' || value == 'admin';
}

/// Config failures open the normal Payment Link. A wrong role does not.
bool referralCheckoutFallsBack({
  String? error,
  bool serverFallback = false,
  int? statusCode,
}) {
  if (statusCode == 400 || statusCode == 401 || statusCode == 403) {
    return false;
  }
  if (serverFallback) return true;
  if (statusCode != null && (statusCode >= 500 || statusCode == 404)) {
    return true;
  }
  final text = (error ?? '').toLowerCase();
  if (text.isEmpty) return false;
  if (text.contains('could not open the payment page')) return false;
  if (text.contains('sign in')) return false;
  if (text.contains('only a landlord')) return false;
  if (text.contains('not ready')) return true;
  if (text.contains('not configured')) return true;
  if (text.contains('coupon')) return true;
  if (text.contains('secret')) return true;
  if (text.contains('price')) return true;
  if (text.contains('api key')) return true;
  if (text.contains('no such')) return true;
  return false;
}
