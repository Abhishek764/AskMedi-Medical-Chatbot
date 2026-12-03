import 'package:url_launcher/url_launcher.dart';

/// Open a web link from the API. Only http and https are allowed, so a bad or tampered URL
/// can never launch a file, an intent or another app. Returns false when it was refused or failed.
Future<bool> openWebLink(String? url) async {
  final uri = Uri.tryParse(url ?? '');
  if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http') || uri.host.isEmpty) {
    return false;
  }
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// Open the dialler with [phone]. Everything but digits and a leading + is stripped first.
Future<bool> dial(String phone) async {
  final digits = phone.replaceAll(RegExp(r'[^\d+]'), '');
  if (digits.isEmpty) return false;
  try {
    return await launchUrl(Uri(scheme: 'tel', path: digits));
  } catch (_) {
    return false;
  }
}

bool isWebLink(String? url) {
  final uri = Uri.tryParse(url ?? '');
  return uri != null && (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty;
}
