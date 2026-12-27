import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

enum UpdateChannel { stable, beta }

class SemVer implements Comparable<SemVer> {
  const SemVer({
    required this.major,
    required this.minor,
    required this.patch,
    this.preRelease = const [],
  });

  final int major;
  final int minor;
  final int patch;
  final List<String> preRelease;

  bool get isPreRelease => preRelease.isNotEmpty;

  static SemVer? tryParse(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final withoutBuild = cleaned.split('+').first;
    final dashIdx = withoutBuild.indexOf('-');
    final corePart =
        dashIdx >= 0 ? withoutBuild.substring(0, dashIdx) : withoutBuild;
    final prePart = dashIdx >= 0 ? withoutBuild.substring(dashIdx + 1) : '';

    final nums = corePart.split('.');
    if (nums.isEmpty || nums.length > 3) return null;
    final major = int.tryParse(nums[0]);
    final minor = nums.length >= 2 ? int.tryParse(nums[1]) : 0;
    final patch = nums.length >= 3 ? int.tryParse(nums[2]) : 0;
    if (major == null || minor == null || patch == null) return null;

    final pre = prePart.isEmpty
        ? const <String>[]
        : prePart.split('.').where((e) => e.isNotEmpty).toList();
    return SemVer(major: major, minor: minor, patch: patch, preRelease: pre);
  }

  @override
  int compareTo(SemVer other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);

    // SemVer 2.0: 1.0.0 > 1.0.0-alpha
    if (preRelease.isEmpty && other.preRelease.isEmpty) return 0;
    if (preRelease.isEmpty) return 1;
    if (other.preRelease.isEmpty) return -1;

    final len = preRelease.length < other.preRelease.length
        ? preRelease.length
        : other.preRelease.length;
    for (var i = 0; i < len; i++) {
      final a = preRelease[i];
      final b = other.preRelease[i];
      if (a == b) continue;
      final ai = int.tryParse(a);
      final bi = int.tryParse(b);
      if (ai != null && bi != null) return ai.compareTo(bi);
      if (ai != null) return -1; // numeric < non-numeric
      if (bi != null) return 1;
      return a.compareTo(b);
    }
    return preRelease.length.compareTo(other.preRelease.length);
  }

  @override
  String toString() {
    final base = '$major.$minor.$patch';
    return preRelease.isEmpty ? base : '$base-${preRelease.join('.')}';
  }
}

class ReleaseInfo {
  const ReleaseInfo({
    required this.tagName,
    required this.version,
    required this.title,
    required this.notes,
    required this.htmlUrl,
    required this.isPreRelease,
    required this.publishedAt,
    this.apkUrl,
    this.apkName,
    this.apkSizeBytes = 0,
  });

  final String tagName;
  final SemVer version;
  final String title;
  final String notes;
  final String htmlUrl;
  final bool isPreRelease;
  final String publishedAt;
  final String? apkUrl;
  final String? apkName;
  final int apkSizeBytes;

  String get formattedSize {
    if (apkSizeBytes <= 0) return '';
    final mb = apkSizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

class UpdateService {
  static const String currentVersionString = '0.5.3';
  static const String repoOwner = 'Starlevin';
  static const String repoName = 'LingQian-Android';
  static const MethodChannel _channel =
      MethodChannel('com.qinghan.aicheckin/native');

  static SemVer get currentVersion =>
      SemVer.tryParse(currentVersionString) ??
      const SemVer(major: 0, minor: 4, patch: 0);

  /// Fetches GitHub Releases and picks the highest qualifying version for [channel].
  Future<ReleaseInfo?> checkLatest(UpdateChannel channel) async {
    final uri = Uri.https(
      'api.github.com',
      '/repos/$repoOwner/$repoName/releases',
      {'per_page': '15'},
    );

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(
        HttpHeaders.userAgentHeader,
        'LingQian-Android/$currentVersionString',
      );
      final resp = await req.close().timeout(const Duration(seconds: 10));
      final body = await utf8.decodeStream(resp);

      if (resp.statusCode == 404) {
        throw Exception('未找到公开 Release（仓库为 Private 或尚未发布版本）');
      }
      if (resp.statusCode == 403 || resp.statusCode == 429) {
        // 共享 IP/代理容易触发 GitHub REST API 60次/小时限额，自动回退网页 302 探测（无限额）
        return await _checkLatestViaWebRedirect();
      }
      if (resp.statusCode != 200) {
        throw Exception('检查更新失败（HTTP ${resp.statusCode}）');
      }

      final decoded = jsonDecode(body);
      if (decoded is! List<dynamic>) {
        throw Exception('GitHub Release 返回格式异常');
      }

      return selectBestRelease(
        decoded.whereType<Map<String, dynamic>>().toList(),
        channel: channel,
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Fallback that reads the 302 Location of /releases/latest (avoids GitHub REST API rate limits).
  Future<ReleaseInfo?> _checkLatestViaWebRedirect() async {
    final uri = Uri.https('github.com', '/$repoOwner/$repoName/releases/latest');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(uri);
      req.followRedirects = false;
      req.headers.set(
        HttpHeaders.userAgentHeader,
        'LingQian-Android/$currentVersionString',
      );
      final resp = await req.close().timeout(const Duration(seconds: 10));
      await resp.drain<void>();

      if (resp.statusCode == 404) {
        throw Exception('未找到公开 Release（仓库为 Private 或尚未发布版本）');
      }

      final location = resp.headers.value(HttpHeaders.locationHeader) ?? '';
      const marker = '/releases/tag/';
      final idx = location.indexOf(marker);
      if (idx < 0) {
        throw Exception('GitHub API 请求频率受限，且网页回退未获取到最新版本');
      }
      final tag = Uri.decodeComponent(location.substring(idx + marker.length))
          .split('?')
          .first
          .trim();
      final ver = SemVer.tryParse(tag);
      if (ver == null) {
        return null;
      }

      final releaseUrl = location.startsWith('https://')
          ? location
          : 'https://github.com/$repoOwner/$repoName/releases/tag/$tag';
      // API 限流时继续探测网页 expanded_assets，保证应用内仍可直接下载安装 APK
      final fallbackAsset = await _fetchExpandedAssetsApk(tag);
      return ReleaseInfo(
        tagName: tag,
        version: ver,
        title: tag,
        notes: fallbackAsset != null
            ? '已通过 GitHub 网页回退检测到版本并解析直装包（API 当前限流，可直接在应用内下载安装）。'
            : '已通过 GitHub 网页回退检测到版本（API 当前限流，可前往发布页下载 APK）。',
        htmlUrl: releaseUrl,
        isPreRelease: ver.isPreRelease,
        publishedAt: '',
        apkUrl: fallbackAsset?.$1,
        apkName: fallbackAsset?.$2,
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Fetches GitHub's `/releases/expanded_assets/<tag>` HTML snippet (not subject to REST API rate limit).
  Future<(String, String)?> _fetchExpandedAssetsApk(String tag) async {
    final uri = Uri.https(
      'github.com',
      '/$repoOwner/$repoName/releases/expanded_assets/$tag',
    );
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(uri);
      req.headers.set(
        HttpHeaders.userAgentHeader,
        'LingQian-Android/$currentVersionString',
      );
      final resp = await req.close().timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return null;
      }
      final html = await utf8.decodeStream(resp);
      return parseExpandedAssetsHtml(html, repoOwner, repoName);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Pure helper for picking the best APK download URL from GitHub expanded_assets HTML.
  static (String, String)? parseExpandedAssetsHtml(
    String html,
    String owner,
    String repo,
  ) {
    final pattern = RegExp(
      'href="(/${RegExp.escape(owner)}/${RegExp.escape(repo)}/releases/download/[^"]+\\.apk)"',
      caseSensitive: false,
    );
    final paths = pattern
        .allMatches(html)
        .map((m) => m.group(1)!)
        .toList();
    if (paths.isEmpty) return null;

    String chosen = paths.first;
    for (final p in paths) {
      if (p.toLowerCase().contains('arm64')) {
        chosen = p;
        break;
      }
    }
    if (!chosen.toLowerCase().contains('arm64')) {
      for (final p in paths) {
        if (p.toLowerCase().contains('universal')) {
          chosen = p;
          break;
        }
      }
    }
    final name = Uri.decodeComponent(chosen.split('/').last);
    return ('https://github.com$chosen', name);
  }

  /// Pure function for easy unit testing: filters drafts/channel and picks highest SemVer.
  static ReleaseInfo? selectBestRelease(
    List<Map<String, dynamic>> rawReleases, {
    required UpdateChannel channel,
  }) {
    ReleaseInfo? best;

    for (final item in rawReleases) {
      if (item['draft'] == true) continue;
      final tag = (item['tag_name'] ?? '').toString().trim();
      final ver = SemVer.tryParse(tag);
      if (ver == null) continue;

      final isPre = item['prerelease'] == true || ver.isPreRelease;
      if (channel == UpdateChannel.stable && isPre) continue;

      final apkAsset = pickBestApkAsset(item['assets']);
      final candidate = ReleaseInfo(
        tagName: tag,
        version: ver,
        title: ((item['name'] ?? '').toString().trim().isEmpty)
            ? tag
            : item['name'].toString().trim(),
        notes: (item['body'] ?? '').toString().trim(),
        htmlUrl: (item['html_url'] ??
                'https://github.com/$repoOwner/$repoName/releases')
            .toString(),
        isPreRelease: isPre,
        publishedAt: (item['published_at'] ?? '').toString(),
        apkUrl: apkAsset?['browser_download_url']?.toString(),
        apkName: apkAsset?['name']?.toString(),
        apkSizeBytes: (apkAsset?['size'] is num)
            ? (apkAsset!['size'] as num).toInt()
            : 0,
      );

      if (best == null || candidate.version.compareTo(best.version) > 0) {
        best = candidate;
      }
    }

    return best;
  }

  /// Prefers arm64 / universal APK assets when a release publishes multiple APKs.
  static Map<String, dynamic>? pickBestApkAsset(dynamic rawAssets) {
    if (rawAssets is! List<dynamic>) return null;
    final apks = rawAssets
        .whereType<Map<String, dynamic>>()
        .where((a) => (a['name'] ?? '').toString().toLowerCase().endsWith('.apk'))
        .toList();
    if (apks.isEmpty) return null;

    for (final a in apks) {
      final name = (a['name'] ?? '').toString().toLowerCase();
      if (name.contains('arm64')) return a;
    }
    for (final a in apks) {
      final name = (a['name'] ?? '').toString().toLowerCase();
      if (name.contains('universal')) return a;
    }
    return apks.first;
  }

  /// Downloads the APK into native cache/updates/ and invokes Android PackageInstaller.
  Future<void> downloadAndInstallApk(
    ReleaseInfo release, {
    required void Function(double progress) onProgress,
  }) async {
    final url = release.apkUrl;
    if (url == null || !url.startsWith('https://')) {
      throw Exception('该版本未附带可直装的 APK 文件');
    }

    final cacheDir =
        await _channel.invokeMethod<String>('getUpdateCacheDir');
    if (cacheDir == null || cacheDir.isEmpty) {
      throw Exception('无法获取本地更新缓存目录');
    }

    final safeName = (release.apkName ?? 'LingQian-${release.tagName}.apk')
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final targetFile = File('$cacheDir/$safeName');

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set(
        HttpHeaders.userAgentHeader,
        'LingQian-Android/$currentVersionString',
      );
      final resp = await req.close().timeout(const Duration(seconds: 30));
      if (resp.statusCode != 200) {
        throw Exception('下载 APK 失败（HTTP ${resp.statusCode}）');
      }

      final total = resp.contentLength > 0
          ? resp.contentLength
          : release.apkSizeBytes;
      var received = 0;
      final sink = targetFile.openWrite();
      try {
        await for (final chunk in resp) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            onProgress((received / total).clamp(0.0, 1.0));
          }
        }
      } finally {
        await sink.close();
      }
    } finally {
      client.close(force: true);
    }

    await _channel.invokeMethod('installApk', {'path': targetFile.path});
  }
}
