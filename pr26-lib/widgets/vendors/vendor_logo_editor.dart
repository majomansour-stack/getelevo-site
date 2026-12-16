import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/billing_rules.dart';
import '../../core/vendor_plan_rules.dart';
import '../../providers/auth_provider.dart';
import '../../theme/theme.dart';

/// Upload, replace, or remove the company logo. Featured and higher only.
class VendorLogoEditor extends StatefulWidget {
  const VendorLogoEditor({super.key});

  @override
  State<VendorLogoEditor> createState() => _VendorLogoEditorState();
}

class _VendorLogoEditorState extends State<VendorLogoEditor> {
  bool _busy = false;

  Future<void> _upload() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    final raw = await picked.readAsBytes();
    Uint8List prepared;
    try {
      prepared = prepareVendorLogo(raw);
    } on FormatException catch (error) {
      _say(error.message);
      return;
    }
    await _run(() async {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return;
      final path = '$uid/logo.jpg';
      await client.storage.from('partner-logos').uploadBinary(
            path,
            prepared,
            fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
          );
      final url = client.storage.from('partner-logos').getPublicUrl(path);
      await client.rpc('set_my_partner_logo', params: {'p_url': url});
    });
  }

  Future<void> _remove() async {
    await _run(() async {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return;
      try {
        await client.storage.from('partner-logos').remove(['$uid/logo.jpg']);
      } catch (_) {}
      await client.rpc('set_my_partner_logo', params: {'p_url': ''});
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) _say('Logo updated.');
    } catch (_) {
      if (mounted) _say('Could not update the logo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _say(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final tier = vendorTierForPlan(
      context.watch<AuthProvider>().currentUser?.subscriptionPlan,
    );
    if (!vendorTierShowsBrand(tier)) return const SizedBox.shrink();
    final colors = Theme.of(context).extension<ElevoColors>()!;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Company logo', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'JPG or PNG, up to 2MB. Shown on your Featured listing.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.sage),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton(
                onPressed: _busy ? null : _upload,
                child: Text(_busy ? 'Saving…' : 'Upload logo'),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: _busy ? null : _remove,
                child: const Text('Remove'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
