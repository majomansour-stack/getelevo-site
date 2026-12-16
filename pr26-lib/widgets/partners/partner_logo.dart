import 'package:flutter/material.dart';

import '../../core/vendor_plan_rules.dart';
import '../../models/partner_model.dart';
import '../../theme/theme.dart';

/// Company logo for Featured and higher. Anyone else, or a missing file, gets initials.
class PartnerLogo extends StatelessWidget {
  final String name;
  final String? logoUrl;
  final String tier;
  final double size;

  const PartnerLogo({
    super.key,
    required this.name,
    required this.tier,
    this.logoUrl,
    this.size = 52,
  });

  factory PartnerLogo.listing(PartnerListing listing, {double size = 52}) {
    return PartnerLogo(
      name: listing.businessName,
      tier: listing.tier.name,
      logoUrl: listing.logoUrl,
      size: size,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ElevoColors>()!;
    final url = (logoUrl ?? '').trim();
    final showLogo = vendorTierShowsBrand(tier) && url.isNotEmpty;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFF1F3A5F),
        borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
      ),
      clipBehavior: Clip.antiAlias,
      child: showLogo
          ? Image.network(
              url,
              fit: BoxFit.cover,
              width: size,
              height: size,
              errorBuilder: (_, __, ___) => _Initials(name: name, size: size),
            )
          : _Initials(name: name, size: size, color: colors.gold),
    );
  }
}

class _Initials extends StatelessWidget {
  final String name;
  final double size;
  final Color color;

  const _Initials({
    required this.name,
    required this.size,
    this.color = const Color(0xFFC9A227),
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      partnerInitials(name),
      style: TextStyle(
        color: color,
        fontWeight: FontWeight.w800,
        fontSize: size * 0.32,
      ),
    );
  }
}
