import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// This build, kept equal to `version:` in pubspec.yaml (a test checks it). The build number is
/// compared, not the installed versionCode: per-CPU APKs add 1000, 2000 or 4000 to that.
const appVersion = '1.0.3';
const appBuild = 4;

/// Where the newest release is described, on the AskMedi website. F-Droid builds pass
/// `--dart-define=UPDATE_FEED=` (empty): F-Droid ships its own updates, signed with its own key.
const updateFeed = String.fromEnvironment(
  'UPDATE_FEED',
  defaultValue: 'https://askmedi-ten.vercel.app/android/latest.json',
);

/// Only release files from this repository are ever offered, so a tampered feed cannot send
/// anyone to another site. Android also refuses an APK not signed with the installed app's key.
const _allowed = 'https://github.com/Abhishek764/AskMedi-Medical-Chatbot/releases/download/';

class AppRelease {
  const AppRelease({required this.version, required this.build, required this.notes, required this.url});
  final String version;
  final int build;
  final String notes;
  final String url;
}

/// The APK name for this phone's CPU, so the download is the small per-CPU file.
String currentAbi() => switch (Abi.current()) {
  Abi.androidArm64 => 'arm64-v8a',
  Abi.androidArm => 'armeabi-v7a',
  Abi.androidX64 => 'x86_64',
  _ => 'universal',
};

/// Reads the feed: `{"version": "1.0.3", "build": 4, "notes": "...", "apk": {"universal": url,
/// "arm64-v8a": url, ...}}`. Returns null for anything malformed or not from this repository.
AppRelease? parseRelease(Object? json, {required String abi}) {
  if (json is! Map) return null;
  final version = json['version'];
  final build = json['build'];
  final apk = json['apk'];
  if (version is! String || build is! int || apk is! Map) return null;
  final url = apk[abi] ?? apk['universal'];
  if (url is! String || !url.startsWith(_allowed) || !url.endsWith('.apk')) return null;
  final notes = json['notes'];
  return AppRelease(version: version, build: build, notes: notes is String ? notes : '', url: url);
}

/// Checks once per launch whether a newer release is out. Quiet on every failure: an update
/// notice is never worth an error on screen.
class UpdateChecker extends ChangeNotifier {
  UpdateChecker({http.Client? client, this.feed = updateFeed, this.current = appBuild, String? abi})
    : _client = client ?? http.Client(),
      _abi = abi ?? currentAbi();

  final http.Client _client;
  final String feed;
  final int current;
  final String _abi;

  AppRelease? _available;
  bool _dismissed = false;

  /// The release to offer, or null when this build is the newest or the user said not now.
  AppRelease? get offer => _dismissed ? null : _available;

  Future<void> check() async {
    if (feed.isEmpty) return;
    try {
      final res = await _client.get(Uri.parse(feed)).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return;
      final release = parseRelease(jsonDecode(res.body), abi: _abi);
      if (release != null && release.build > current) {
        _available = release;
        notifyListeners();
      }
    } catch (_) {
      // Offline, a slow network or a bad feed: try again next launch.
    }
  }

  /// "Not now": hidden until the next launch.
  void dismiss() {
    _dismissed = true;
    notifyListeners();
  }
}
