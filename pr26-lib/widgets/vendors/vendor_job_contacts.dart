import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/theme.dart';

/// Landlord and tenant for this assigned job. The database returns nothing else.
class VendorJobContacts extends StatefulWidget {
  final String jobId;
  const VendorJobContacts({super.key, required this.jobId});

  @override
  State<VendorJobContacts> createState() => _VendorJobContactsState();
}

class _VendorJobContactsState extends State<VendorJobContacts> {
  Map<String, dynamic>? _row;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await Supabase.instance.client.rpc('vendor_job_contacts');
      if (!mounted || rows is! List) return;
      for (final raw in rows) {
        if (raw is Map && raw['job_id']?.toString() == widget.jobId) {
          setState(() => _row = Map<String, dynamic>.from(raw));
          return;
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final row = _row;
    if (row == null) return const SizedBox.shrink();
    final colors = Theme.of(context).extension<ElevoColors>()!;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.ink);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Landlord', style: style?.copyWith(fontWeight: FontWeight.w800)),
          Text(_line(row['landlord_name'], row['landlord_email'], row['landlord_phone']), style: style),
          const SizedBox(height: 4),
          Text('Tenant', style: style?.copyWith(fontWeight: FontWeight.w800)),
          Text(_line(row['tenant_name'], null, row['tenant_phone']), style: style),
        ],
      ),
    );
  }

  String _line(Object? name, Object? email, Object? phone) {
    final parts = [name, email, phone]
        .map((value) => value?.toString().trim() ?? '')
        .where((value) => value.isNotEmpty);
    final text = parts.join(' · ');
    return text.isEmpty ? 'Not on file' : text;
  }
}
