import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';

/// Claims a referral code left in sign-up metadata and shows a rejection.
/// Safe after the sign-up screen has already been removed.
void scheduleReferralClaimNotice(BuildContext context) {
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    if (!context.mounted) return;
    final auth = context.read<AuthProvider>();
    final claimed = await auth.claimPendingReferral();
    final notice = claimed ?? auth.takeReferralClaimNotice();
    if (!context.mounted || notice == null || notice.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(notice)));
  });
}
