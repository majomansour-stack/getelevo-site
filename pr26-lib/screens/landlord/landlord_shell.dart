import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../widgets/common/elevo_bottom_nav.dart';
import '../../widgets/common/elevo_readable_width.dart';
import '../../widgets/referral_claim_notice.dart';

class LandlordShell extends StatefulWidget {
  final StatefulNavigationShell child;

  const LandlordShell({super.key, required this.child});

  @override
  State<LandlordShell> createState() => _LandlordShellState();
}

class _LandlordShellState extends State<LandlordShell> {
  @override
  void initState() {
    super.initState();
    scheduleReferralClaimNotice(context);
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    return Scaffold(
      body: ElevoReadableWidth(child: child),
      bottomNavigationBar: ElevoReadableWidth(
        child: ElevoBottomNav(
        currentIndex: child.currentIndex,
        onTap: (index) {
          HapticFeedback.lightImpact();
          child.goBranch(index);
        },
        destinations: const [
          ElevoNavDestination(icon: LucideIcons.home, label: 'Home'),
          ElevoNavDestination(icon: LucideIcons.building2, label: 'Properties'),
          ElevoNavDestination(icon: LucideIcons.messageCircle, label: 'Messages'),
          ElevoNavDestination(icon: LucideIcons.moreHorizontal, label: 'More'),
        ],
        ),
      ),
    );
  }
}
