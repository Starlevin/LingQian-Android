import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/services/update_service.dart';

class UpdateController extends ChangeNotifier {
  UpdateController({UpdateService? service})
      : _service = service ?? UpdateService();

  static const _kChannelKey = 'lingqian_update_channel';
  static const _kAutoCheckKey = 'lingqian_update_auto_check';

  final UpdateService _service;

  UpdateChannel _channel = UpdateChannel.stable;
  bool _autoCheck = true;
  bool _checking = false;
  bool _downloading = false;
  double _downloadProgress = 0.0;
  ReleaseInfo? _latestRelease;
  bool _bannerDismissed = false;
  String? _statusNote;

  UpdateChannel get channel => _channel;
  bool get autoCheck => _autoCheck;
  bool get checking => _checking;
  bool get downloading => _downloading;
  double get downloadProgress => _downloadProgress;
  ReleaseInfo? get latestRelease => _latestRelease;
  String? get statusNote => _statusNote;

  bool get hasUpdate =>
      _latestRelease != null &&
      _latestRelease!.version.compareTo(UpdateService.currentVersion) > 0;

  bool get showHomeBanner => hasUpdate && !_bannerDismissed;

  Future<void> initAndAutoCheck() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedChannel = prefs.getString(_kChannelKey);
      _channel = savedChannel == 'beta'
          ? UpdateChannel.beta
          : UpdateChannel.stable;
      _autoCheck = prefs.getBool(_kAutoCheckKey) ?? true;
      notifyListeners();
    } catch (_) {}

    if (_autoCheck) {
      await checkForUpdates(silent: true);
    }
  }

  Future<void> setChannel(UpdateChannel next) async {
    if (_channel == next) return;
    _channel = next;
    _latestRelease = null;
    _statusNote = null;
    _bannerDismissed = false;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kChannelKey, next.name);
    } catch (_) {}
    await checkForUpdates(silent: true);
  }

  Future<void> setAutoCheck(bool enabled) async {
    if (_autoCheck == enabled) return;
    _autoCheck = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kAutoCheckKey, enabled);
    } catch (_) {}
  }

  void dismissHomeBanner() {
    _bannerDismissed = true;
    notifyListeners();
  }

  Future<ReleaseInfo?> checkForUpdates({bool silent = false}) async {
    if (_checking) return _latestRelease;
    _checking = true;
    if (!silent) _statusNote = '正在探测 GitHub Releases…';
    notifyListeners();

    try {
      final release = await _service.checkLatest(_channel);
      _latestRelease = release;
      _bannerDismissed = false;

      if (release == null) {
        _statusNote = _channel == UpdateChannel.stable
            ? '当前渠道暂无正式版 Release'
            : '当前仓库暂无可用 Release';
      } else if (release.version.compareTo(UpdateService.currentVersion) > 0) {
        final label = release.isPreRelease ? '测试版' : '正式版';
        _statusNote = '发现新$label ${release.tagName}';
      } else {
        _statusNote = '已是当前渠道最新版本（v${UpdateService.currentVersionString}）';
      }
      return release;
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      if (!silent) {
        _statusNote = msg;
      }
      return null;
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<void> downloadAndInstall() async {
    final rel = _latestRelease;
    if (rel == null || _downloading) return;
    _downloading = true;
    _downloadProgress = 0.0;
    notifyListeners();
    try {
      await _service.downloadAndInstallApk(
        rel,
        onProgress: (p) {
          _downloadProgress = p;
          notifyListeners();
        },
      );
      _statusNote = '安装包已就绪，请在系统弹窗中确认安装';
    } catch (e) {
      _statusNote = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _downloading = false;
      notifyListeners();
    }
  }

  Future<void> openReleasePage() async {
    final url = _latestRelease?.htmlUrl ??
        'https://github.com/${UpdateService.repoOwner}/${UpdateService.repoName}/releases';
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }
}
