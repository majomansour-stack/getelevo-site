import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'elevo_logic.dart';

const logoMaxBytes = 2 * 1024 * 1024;
const logoMaxEdge = 512;

/// Featured and higher show a logo and star ratings. Basic does not.
bool vendorTierShowsBrand(String? tier) {
  switch ((tier ?? '').trim().toLowerCase()) {
    case 'featured':
    case 'preferred':
    case 'platinum':
      return true;
    default:
      return false;
  }
}

String partnerInitials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    return parts.first.substring(0, 1).toUpperCase();
  }
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
      .toUpperCase();
}

bool logoFileLooksValid(Uint8List bytes) {
  if (bytes.length < 8 || bytes.length > logoMaxBytes) return false;
  final jpg = bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF;
  final png = bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47;
  return jpg || png;
}

/// jpg or png, at most 2MB, resized so the long edge is 512px.
Uint8List prepareVendorLogo(Uint8List bytes) {
  if (!logoFileLooksValid(bytes)) {
    throw const FormatException('Use a JPG or PNG under 2MB.');
  }
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('Use a JPG or PNG under 2MB.');
  }
  final edge = decoded.width > decoded.height ? decoded.width : decoded.height;
  final sized = edge <= logoMaxEdge
      ? decoded
      : img.copyResize(
          decoded,
          width: decoded.width >= decoded.height ? logoMaxEdge : null,
          height: decoded.height > decoded.width ? logoMaxEdge : null,
        );
  final encoded = Uint8List.fromList(img.encodeJpg(sized, quality: 85));
  if (encoded.length > logoMaxBytes) {
    throw const FormatException('Use a JPG or PNG under 2MB.');
  }
  return encoded;
}

/// Landlord of the job, or the tenant who filed it, after the job is finished.
bool canLeaveVendorReview({
  required bool isJobLandlord,
  required bool isFilingTenant,
  required String status,
  required bool vendorAssigned,
}) {
  if (!vendorAssigned) return false;
  if (!isJobLandlord && !isFilingTenant) return false;
  return maintenanceThreadIsClosed(status);
}

/// Assigned vendor, while the job is open or after it is completed.
bool vendorSeesJobContacts({
  required bool assignedToVendor,
  required String status,
}) {
  if (!assignedToVendor) return false;
  switch (status.trim().toLowerCase()) {
    case 'submitted':
    case 'open':
    case 'assigned':
    case 'in_progress':
    case 'in progress':
    case 'resolved':
    case 'closed':
    case 'completed':
      return true;
    default:
      return false;
  }
}

/// Directory rows are for signed-in people. Anonymous visitors do not get them.
bool partnerListingsVisibleToAnon() => false;

bool reviewStarsValid(int stars) => stars >= 1 && stars <= 5;

String? reviewBodyOrNull(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  if (text.length > 400) return text.substring(0, 400);
  return text;
}
