import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models/provider_catalog.dart';
import '../data/models/sign_account.dart';
import '../data/services/auth_flow_service.dart';
import '../data/services/checkin_engine.dart';
import '../data/services/native_vault_bridge.dart';
import '../data/services/net_client.dart';

class LingQianController extends ChangeNotifier {
  LingQianController({
    VaultRepository? vault,
    AuthFlowService? authFlow,
    CheckinEngine? checkinEngine,
  })  : _vault = vault ?? NativeVaultBridge(),
        _authFlow = authFlow ?? AuthFlowService() {
    _checkinEngine = checkinEngine ?? CheckinEngine(vault: _vault);
  }

  final VaultRepository _vault;
  final AuthFlowService _authFlow;
  late final CheckinEngine _checkinEngine;

  List<SignAccount> _accounts = const [];
  List<String> _logs = const [];
  bool _autoEnabled = false;
  bool _loading = true;
  bool _busyAll = false;
  final Set<String> _checkingIds = <String>{};

  LoginSession? _activeAuthSession;
  bool _authCancelled = false;
  int _authElapsedSeconds = 0;
  Timer? _elapsedTimer;

  String? _bannerMessage;
  bool _bannerIsError = false;
  Timer? _bannerTimer;

  List<SignAccount> get accounts => _accounts;
  List<String> get logs => _logs;
  bool get autoEnabled => _autoEnabled;
  bool get loading => _loading;
  bool get busyAll => _busyAll;
  bool get isAnyBusy => _busyAll || _checkingIds.isNotEmpty;
  LoginSession? get activeAuthSession => _activeAuthSession;
  int get authElapsedSeconds => _authElapsedSeconds;
  String? get bannerMessage => _bannerMessage;
  bool get bannerIsError => _bannerIsError;

  String get todayKey => CheckinEngine.shanghaiToday();

  int get checkedInCount =>
      _accounts.where((a) => a.isCheckedInOn(todayKey)).length;

  bool isCheckingAccount(String id) => _checkingIds.contains(id);

  Future<void> refreshAll() async {
    try {
      final results = await Future.wait([
        _vault.getAccounts(),
        _vault.isAutoEnabled(),
        _vault.getLogs(),
      ]);
      _accounts = results[0] as List<SignAccount>;
      _autoEnabled = results[1] as bool;
      _logs = results[2] as List<String>;
    } catch (e) {
      showBanner('读取本地加密账户失败：$e', isError: true);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> toggleAuto(bool enabled) async {
    _autoEnabled = enabled;
    notifyListeners();
    try {
      await _vault.setAutoEnabled(enabled);
      await _vault.appendLog(enabled ? '已开启系统后台周期任务' : '已关闭系统后台任务');
      _logs = await _vault.getLogs();
      showBanner(enabled ? '已提交系统每 6 小时巡检任务' : '后台任务已关闭');
    } catch (e) {
      _autoEnabled = !enabled;
      showBanner('更新后台任务失败：$e', isError: true);
    }
    notifyListeners();
  }

  Future<void> runCheckinAll() async {
    if (isAnyBusy) return;
    if (_accounts.isEmpty) {
      showBanner('尚未绑定账号，请先添加平台授权');
      return;
    }
    _busyAll = true;
    notifyListeners();
    showBanner('正在向官方接口发起全量签到…');
    try {
      final out = await _checkinEngine.runAll(skipDone: false);
      await refreshAll();
      final summary = out.isEmpty ? '没有可执行的账号' : out.join(' · ');
      showBanner(summary.length > 120 ? '${summary.substring(0, 120)}…' : summary);
    } catch (e) {
      showBanner('执行失败：$e', isError: true);
    } finally {
      _busyAll = false;
      notifyListeners();
    }
  }

  Future<void> runCheckinOne(SignAccount account) async {
    if (_busyAll || _checkingIds.contains(account.id)) return;
    _checkingIds.add(account.id);
    notifyListeners();
    try {
      final res = await _checkinEngine.runOne(account);
      await refreshAll();
      showBanner(
        '${account.name}：$res',
        isError: res.startsWith('失败') || res.contains('失效') || res.contains('过期'),
      );
    } catch (e) {
      showBanner('签到失败：$e', isError: true);
    } finally {
      _checkingIds.remove(account.id);
      notifyListeners();
    }
  }

  /// 新增或更新手动录入凭据的 AI 签到账号（支持全部平台）。
  Future<void> saveManualAccount({
    SignAccount? existing,
    required String provider,
    required String name,
    required String token,
    String refreshToken = '',
    String host = '',
    String extraValue = '',
  }) async {
    final spec = ProviderCatalog.find(provider);
    final trimmedToken = token.trim();
    if (trimmedToken.isEmpty) {
      throw Exception('请输入有效的凭据');
    }

    var resolvedHost = host.trim();
    if (provider == 'newapi') {
      final normalized = NetClient.normalizeCustomHttpsHost(resolvedHost);
      if (normalized == null) {
        throw Exception('请输入合法的 HTTPS 站点域名（如 https://anyrouter.top）');
      }
      resolvedHost = normalized;
    } else if (provider == 'workbuddy') {
      resolvedHost = NetClient.normalizeWorkbuddyHost(resolvedHost, intl: false);
    } else if (provider == 'workbuddy-intl') {
      resolvedHost = NetClient.workbuddyIntlHost;
    } else if (provider == 'qoder-cn') {
      resolvedHost = 'openapi.qoder.com.cn';
    } else if (provider == 'trae-cn') {
      resolvedHost = 'api.trae.cn';
    } else if (provider == 'wps-lingxi') {
      resolvedHost = 'lingxi.wps.cn';
    } else if (provider == 'xiaohuanxiong') {
      resolvedHost = 'xiaohuanxiong.com';
    } else if (provider == 'lobsterai') {
      resolvedHost = 'lobsterai-server.youdao.com';
    }

    final cleanJwtCandidate = trimmedToken.replaceFirst(
      RegExp(r'^(Cloud-IDE-JWT|Bearer)\s+', caseSensitive: false),
      '',
    );
    final jwtUid = NetClient.jwtSub(cleanJwtCandidate);
    final jwtName = NetClient.jwtDisplayName(cleanJwtCandidate);
    final jwtExp = NetClient.jwtExpMs(cleanJwtCandidate);

    final resolvedName = name.trim().isNotEmpty
        ? name.trim()
        : (jwtName.isNotEmpty
            ? jwtName
            : (provider == 'newapi'
                ? resolvedHost
                : '${spec?.shortName ?? provider} 账号'));

    final extraMap = <String, dynamic>{
      if (existing != null) ...existing.extraMap,
    };
    final trimmedExtra = extraValue.trim();
    if (provider == 'trae-cn') {
      if (trimmedExtra.isNotEmpty) {
        extraMap['deviceId'] = trimmedExtra;
      } else {
        extraMap.remove('deviceId');
      }
    } else if (provider == 'xiaohuanxiong') {
      if (trimmedExtra.isNotEmpty) {
        extraMap['orgCode'] = trimmedExtra;
      } else {
        extraMap.remove('orgCode');
      }
    } else if (provider == 'newapi') {
      if (trimmedExtra.isNotEmpty) {
        extraMap['apiUser'] = trimmedExtra;
      } else {
        extraMap.remove('apiUser');
      }
    }

    final account = SignAccount(
      id: existing?.id ?? _authFlow.uuidV4(),
      provider: provider,
      name: resolvedName,
      uid: existing?.uid.isNotEmpty == true ? existing!.uid : jwtUid,
      token: trimmedToken,
      refreshToken: refreshToken.trim(),
      host: resolvedHost,
      expiresAt: jwtExp > 0 ? jwtExp : (existing?.expiresAt ?? 0),
      lastDay: existing?.lastDay ?? '',
      lastState: existing == null ? '等待签到' : '凭据已更新，等待签到',
      extra: extraMap.isEmpty ? '' : jsonEncode(extraMap),
    );

    await _vault.putAccount(account);
    final action = existing == null ? '添加账号' : '更新凭据';
    await _vault.appendLog('$action：$provider / $resolvedName');
    await refreshAll();
    showBanner('$action成功：$resolvedName');
  }

  Future<void> removeAccount(SignAccount account) async {
    try {
      await _vault.removeAccount(account.id);
      await _vault.appendLog('移除账号：${account.provider} / ${account.name}');
      await refreshAll();
      showBanner('已移除本地账号：${account.name}');
    } catch (e) {
      showBanner('移除账号失败：$e', isError: true);
    }
  }

  Future<void> clearLogs() async {
    await _vault.clearLogs();
    _logs = const [];
    notifyListeners();
    showBanner('执行记录已清空');
  }

  Future<void> startLogin(String provider) async {
    if (_activeAuthSession != null) return;
    _authCancelled = false;
    _authElapsedSeconds = 0;
    showBanner('正在初始化官方授权会话…');

    try {
      final session = await _authFlow.start(provider);
      _activeAuthSession = session;
      notifyListeners();

      await openAuthUrl();
      _startPollingLoop(session);
    } catch (e) {
      _activeAuthSession = null;
      notifyListeners();
      final msg = NetClient.friendlyError(e);
      await _vault.appendLog('初始化授权失败：$provider / $msg');
      _logs = await _vault.getLogs();
      notifyListeners();
      showBanner('初始化授权失败：$msg', isError: true);
    }
  }

  Future<void> openAuthUrl() async {
    final session = _activeAuthSession;
    if (session == null) return;
    final uri = Uri.parse(session.url);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) {
      showBanner('无法拉起系统浏览器，请检查浏览器设置', isError: true);
    }
  }

  void cancelLogin() {
    _authCancelled = true;
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    _activeAuthSession = null;
    notifyListeners();
    showBanner('已取消本次授权轮询');
  }

  Future<void> _startPollingLoop(LoginSession session) async {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_activeAuthSession == null) return;
      _authElapsedSeconds =
          DateTime.now().difference(session.startedAt).inSeconds;
      notifyListeners();
    });

    var consecutiveNetErrors = 0;
    try {
      while (!_authCancelled && !session.isExpired) {
        await Future<void>.delayed(session.pollInterval);
        if (_authCancelled) return;
        SignAccount? account;
        try {
          account = await _authFlow.poll(session);
          consecutiveNetErrors = 0;
        } catch (e) {
          if (NetClient.isTransientNetworkError(e) && consecutiveNetErrors < 8) {
            consecutiveNetErrors++;
            if (consecutiveNetErrors == 1) {
              showBanner('网络/DNS 波动，正在自动重试（$consecutiveNetErrors/8）…');
            }
            continue;
          }
          rethrow;
        }
        if (account != null) {
          await _vault.putAccount(account);
          final shortName = account.name.length > 24
              ? account.name.substring(0, 24)
              : account.name;
          await _vault.appendLog(
            '授权成功：${account.provider} (${account.host}) / $shortName',
          );
          _finishAuthSession();
          await refreshAll();
          showBanner('授权完成：${account.name}');
          return;
        }
      }
      if (!_authCancelled) {
        await _vault.appendLog('授权超时：${session.provider}');
        _finishAuthSession();
        await refreshAll();
        showBanner('授权超时，请重新添加', isError: true);
      }
    } catch (e) {
      if (!_authCancelled) {
        final msg = NetClient.friendlyError(e);
        await _vault.appendLog('授权失败：${session.provider} / $msg');
        _finishAuthSession();
        await refreshAll();
        showBanner('授权失败：$msg', isError: true);
      }
    }
  }

  void _finishAuthSession() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    _activeAuthSession = null;
    notifyListeners();
  }

  void showBanner(String message, {bool isError = false}) {
    _bannerTimer?.cancel();
    _bannerMessage = message;
    _bannerIsError = isError;
    notifyListeners();
    _bannerTimer = Timer(Duration(seconds: isError ? 10 : 4), () {
      _bannerMessage = null;
      notifyListeners();
    });
  }

  void dismissBanner() {
    _bannerTimer?.cancel();
    _bannerMessage = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _bannerTimer?.cancel();
    super.dispose();
  }
}
