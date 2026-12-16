import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/theme.dart';

/// Reviews left for this vendor. The vendor cannot edit them.
class VendorReviewsPanel extends StatefulWidget {
  const VendorReviewsPanel({super.key});

  @override
  State<VendorReviewsPanel> createState() => _VendorReviewsPanelState();
}

class _VendorReviewsPanelState extends State<VendorReviewsPanel> {
  List<Map<String, dynamic>> _rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final rows = await Supabase.instance.client
          .from('vendor_reviews')
          .select('stars, body, created_at')
          .eq('vendor_user_id', uid)
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _rows = (rows as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).extension<ElevoColors>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text('Your reviews', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        for (final row in _rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${row['stars']} stars'
              '${(row['body']?.toString().trim().isNotEmpty ?? false) ? ' — ${row['body']}' : ''}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.ink),
            ),
          ),
      ],
    );
  }
}
