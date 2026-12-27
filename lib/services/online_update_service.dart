import 'dart:convert';
import 'package:http/http.dart' as http;

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final bool hasUpdate;
  final String releaseNotes;
  final String downloadUrl;

  AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.hasUpdate,
    required this.releaseNotes,
    required this.downloadUrl,
  });
}

class OnlineUpdateService {
  static const String currentAppVersion = '4.0.0';
  static const String githubVersionUrl =
      'https://githubusercontent.com';

  Future<AppUpdateInfo> checkForOnlineUpdate({String? customRepoApiUrl}) async {
    final url = (customRepoApiUrl != null && customRepoApiUrl.trim().isNotEmpty)
        ? customRepoApiUrl.trim()
        : githubVersionUrl;

    try {
      final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final json = jsonDecode(resp.body) as Map<String, dynamic>;
        final tag = (json['version'] ?? currentAppVersion).toString().replaceAll('v', '');
        final notes = (json['notes'] ?? 'Latest KR9 Config Tools Pro updates').toString();
        return AppUpdateInfo(
          currentVersion: currentAppVersion,
          latestVersion: tag,
          hasUpdate: tag != currentAppVersion,
          releaseNotes: notes,
          downloadUrl: 'https://github.com',
        );
      }
    } catch (_) {}

    return AppUpdateInfo(
      currentVersion: currentAppVersion,
      latestVersion: currentAppVersion,
      hasUpdate: false,
      releaseNotes: 'KR9 Config Tools Pro v$currentAppVersion up-to-date hai.',
      downloadUrl: 'https://github.com',
    );
  }
}
