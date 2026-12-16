import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/billing_rules.dart';

/// Opens a Stripe Payment Link with the signed-in person attached,
/// so the webhook can match the payment to their account.
Future<bool> openStripePaymentLink({
  required String link,
  required String? userId,
  required String? email,
}) async {
  final id = userId?.trim() ?? '';
  final address = email?.trim() ?? '';
  if (id.isEmpty || address.isEmpty) return false;
  final uri = paymentLinkUri(link: link, userId: id, email: address);
  if (!await canLaunchUrl(uri)) return false;
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Result of asking stripe-checkout for a session.
class ReferralCheckoutResult {
  final String? error;
  final bool fallback;
  final int? statusCode;

  const ReferralCheckoutResult({
    this.error,
    this.fallback = false,
    this.statusCode,
  });

  bool get opened => error == null && !fallback;
}

/// Opens a Checkout Session when this landlord used a referral code.
/// Config failures set [ReferralCheckoutResult.fallback] so the caller
/// can open the normal Payment Link.
Future<ReferralCheckoutResult> openReferralCheckout({
  required String plan,
  required bool annual,
}) async {
  try {
    final response = await Supabase.instance.client.functions.invoke(
      'stripe-checkout',
      body: {'plan': plan, 'annual': annual},
    );
    final data = response.data;
    if (data is Map && data['url'] is String) {
      final opened = await launchUrl(
        Uri.parse(data['url'] as String),
        mode: LaunchMode.externalApplication,
      );
      if (opened) return const ReferralCheckoutResult();
      return const ReferralCheckoutResult(
        error: 'Could not open the payment page.',
      );
    }
    if (data is Map && data['error'] is String) {
      return ReferralCheckoutResult(
        error: data['error'] as String,
        fallback: data['fallback'] == true,
      );
    }
    return const ReferralCheckoutResult(
      error: 'Could not open the payment page.',
      fallback: true,
    );
  } on FunctionException catch (error) {
    final details = error.details;
    final message = details is Map && details['error'] is String
        ? details['error'] as String
        : 'Could not open checkout.';
    final serverFallback = details is Map && details['fallback'] == true;
    return ReferralCheckoutResult(
      error: message,
      fallback: serverFallback,
      statusCode: error.status,
    );
  } catch (_) {
    return const ReferralCheckoutResult(
      error: 'Could not open checkout.',
      fallback: true,
    );
  }
}

/// Opens the Stripe billing portal. Returns an error message, or null
/// when the page was opened.
Future<String?> openBillingPortal() async {
  try {
    final response = await Supabase.instance.client.functions.invoke(
      'stripe-billing-portal',
    );
    final data = response.data;
    if (data is Map && data['url'] is String) {
      final uri = Uri.parse(data['url'] as String);
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      return opened ? null : 'Could not open the billing page.';
    }
    if (data is Map && data['error'] is String) return data['error'] as String;
    return 'Could not open the billing page.';
  } on FunctionException catch (error) {
    final details = error.details;
    if (details is Map && details['error'] is String) {
      return details['error'] as String;
    }
    return 'No Stripe billing account yet. Choose a plan first, then you can manage it here.';
  } catch (_) {
    return 'Could not open the billing page.';
  }
}
