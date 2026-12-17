import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Where "Check for updates" goes. Obtainium installs from the same page.
const releasesUrl = 'https://github.com/VinnyBui/viOS/releases/latest';

/// The installed version, as the release titles show it: "1.0.0 (build 142)".
final appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return '${info.version} (build ${info.buildNumber})';
});

/// Opens a link outside the app. False when nothing could open it.
final openUrlProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on PlatformException {
      return false;
    }
  },
);
