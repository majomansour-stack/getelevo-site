import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/vendor_plan_rules.dart';
import '../../theme/theme.dart';

/// One 1–5 star review for a completed job. The database keeps it to one per person.
Future<void> showVendorReviewSheet(BuildContext context, {required String jobId}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _VendorReviewSheet(jobId: jobId),
  );
}

class _VendorReviewSheet extends StatefulWidget {
  final String jobId;
  const _VendorReviewSheet({required this.jobId});

  @override
  State<_VendorReviewSheet> createState() => _VendorReviewSheetState();
}

class _VendorReviewSheetState extends State<_VendorReviewSheet> {
  int _stars = 5;
  final _body = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!reviewStarsValid(_stars)) return;
    setState(() => _saving = true);
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid == null) return;
      await Supabase.instance.client.from('vendor_reviews').upsert({
        'job_id': widget.jobId,
        'reviewer_id': uid,
        'vendor_user_id': uid,
        'stars': _stars,
        'body': reviewBodyOrNull(_body.text),
      }, onConflict: 'job_id,reviewer_id');
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the review.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ElevoColors>()!;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Rate this vendor', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var star = 1; star <= 5; star++)
                IconButton(
                  onPressed: () => setState(() => _stars = star),
                  icon: Icon(
                    Icons.star,
                    color: star <= _stars ? const Color(0xFFC9A227) : colors.stone,
                  ),
                ),
            ],
          ),
          TextField(
            controller: _body,
            maxLength: 400,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Comment (optional)',
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Save review'),
            ),
          ),
        ],
      ),
    );
  }
}
