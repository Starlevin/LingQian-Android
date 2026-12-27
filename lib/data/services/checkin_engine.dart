import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../models/sign_account.dart';
import 'native_vault_bridge.dart';
import 'net_client.dart';

class CheckinEngine {
  CheckinEngine({
    required VaultRepository vault,
    NetClient? net,
  })  : _vault = vault,
        _net = net ?? NetClient();

  final VaultRepository _vault;
  final NetClient _net;
  final Random _random = Random.secure();

  static String shanghaiToday() {
    final shanghai = DateTime.now().toUtc().add(const Duration(hours: 8));
    final y = shanghai.year.toString().padLeft(4, '0');
    final m = shanghai.month.toString().padLeft(2, '0');
    final d = shanghai.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<List<String>> runAll({bool skipDone = true}) async {
    final accounts = await _vault.getAccounts();
    final today = shanghaiToday();
    final results = <String>[];

    for (final account in accounts) {
      if (skipDone && account.isCheckedInOn(today)) continue;
      final res = await runOne(account);
      results.add('${account.name}: $res');
    }

    if (results.isEmpty && accounts.isNotEmpty) {
      await _vault.appendLog('当前无需重复签到');
    }
    return results;
  }

  Future<String> runOne(SignAccount account) async {
    var current = account;
    String result;
    try {
      switch (current.provider) {
        case 'workbuddy':
          final pair = await _runWorkbuddy(current, intl: false);
          current = pair.$1;
          result = pair.$2;
        case 'workbuddy-intl':
          final pair = await _runWorkbuddy(current, intl: true);
          current = pair.$1;
          result = pair.$2;
        case 'qoder-cn':
          final pair = await _runQoder(current);
          current = pair.$1;
          result = pair.$2;
        case 'trae-cn':
          result = await _runTrae(current);
        case 'wps-lingxi':
          result = await _runLingxi(current);
        case 'xiaohuanxiong':
          result = await _runXiaohuanxiong(current);
        case 'lobsterai':
          final pair = await _runLobsterai(current);
          current = pair.$1;
          result = pair.$2;
        case 'newapi':
          result = await _runNewApi(current);
        default:
          result = '不支持此平台';
      }
    } catch (e) {
      final raw = NetClient.friendlyError(e);
      final clipped = raw.length > 90 ? raw.substring(0, 90) : raw;
      result = '失败：$clipped';
    }

    final updated = current.copyWith(
      lastDay: shanghaiToday(),
      lastState: result,
    );
    await _vault.putAccount(updated);
    final shortName =
        updated.name.length > 24 ? updated.name.substring(0, 24) : updated.name;
    await _vault.appendLog('${updated.provider} / $shortName / $result');
    return result;
  }

  Future<SignAccount> _refreshWorkbuddy(
    SignAccount account, {
    required bool intl,
  }) async {
    if (account.refreshToken.isEmpty) {
      throw Exception('凭据过期，需重新登录');
    }
    final host = NetClient.normalizeWorkbuddyHost(account.host, intl: intl);
    final headers = {
      if (account.token.isNotEmpty) 'Authorization': 'Bearer ${account.token}',
      'X-Refresh-Token': account.refreshToken,
      'X-Auth-Refresh-Source': 'ide-main',
      'X-Domain': host,
      'X-Product': 'SaaS',
      'X-Product-Code': NetClient.workbuddyProductCode(host, intl: intl),
      'User-Agent': NetClient.workbuddyUserAgent(host, intl: intl),
      'X-Requested-With': 'XMLHttpRequest',
    };
    final reply = await _net.send(
      'https://$host/v2/plugin/auth/token/refresh',
      method: 'POST',
      headers: headers,
    );
    final obj = reply.data['data'];
    if (reply.status != 200 ||
        reply.code != 0 ||
        obj is! Map<String, dynamic> ||
        (obj['accessToken'] ?? '').toString().isEmpty) {
      throw Exception('续期失败，需重新授权');
    }

    final newAccess = obj['accessToken'].toString();
    final newRefresh =
        (obj['refreshToken'] ?? account.refreshToken).toString();
    final expiresIn =
        (obj['expiresIn'] is num) ? (obj['expiresIn'] as num).toInt() : 0;
    final expiresAt = expiresIn > 0
        ? DateTime.now().millisecondsSinceEpoch + expiresIn * 1000
        : NetClient.jwtExpMs(newAccess);
    final sub = NetClient.jwtSub(newAccess);

    return account.copyWith(
      token: newAccess,
      refreshToken: newRefresh,
      expiresAt: expiresAt > 0 ? expiresAt : account.expiresAt,
      uid: sub.isNotEmpty ? sub : account.uid,
    );
  }

  Future<ApiReply> _wbRequest(
    SignAccount account,
    String path, {
    required bool intl,
  }) {
    final host = NetClient.normalizeWorkbuddyHost(account.host, intl: intl);
    return _net.send(
      'https://$host$path',
      method: 'POST',
      headers: NetClient.wbHeaders(
        account.token,
        host,
        account.uid,
        intl: intl,
      ),
    );
  }

  Future<(SignAccount, String)> _runWorkbuddy(
    SignAccount account, {
    required bool intl,
  }) async {
    var acc = account;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (acc.expiresAt >= 1 && acc.expiresAt <= nowMs + 60000) {
      acc = await _refreshWorkbuddy(acc, intl: intl);
    }

    var statusReply = await _wbRequest(
      acc,
      '/v2/billing/meter/checkin-activity-status',
      intl: intl,
    );
    if (statusReply.status == 401) {
      acc = await _refreshWorkbuddy(acc, intl: intl);
      statusReply = await _wbRequest(
        acc,
        '/v2/billing/meter/checkin-activity-status',
        intl: intl,
      );
    }
    if (statusReply.status == 401 || statusReply.status == 403) {
      return (acc, '授权已失效，请重新登录');
    }

    final sd = (statusReply.status == 200 && statusReply.code == 0)
        ? statusReply.data['data']
        : null;
    if (sd is Map<String, dynamic> &&
        (sd['today_checked_in'] == true || sd['checked_in'] == true)) {
      return (acc, '已签到（今日已领取）');
    }

    final res = await _wbRequest(
      acc,
      '/v2/billing/meter/daily-checkin',
      intl: intl,
    );
    final rawCode = res.data['code'];
    final code = rawCode is num ? rawCode.toInt() : -1;
    if (res.status >= 200 && res.status <= 299 && (code == 0 || code == -1)) {
      final ds = res.data['data'];
      var credit = 0;
      if (ds is Map<String, dynamic>) {
        final c = ds['credit'] ?? ds['today_credit'] ?? 0;
        if (c is num) credit = c.toInt();
      }
      final suffix = credit > 0 ? ' +$credit Credits' : '（金额待官方核实）';
      return (acc, '已领取$suffix');
    }

    final msg = (res.data['msg'] ?? res.data['message'] ?? '').toString();
    if (code == 10001 ||
        code == 1001 ||
        msg.contains('已签到') ||
        msg.contains('已领取')) {
      return (acc, '已签到（今日已领取）');
    }
    if (code == 1002) return (acc, '当前账号暂无签到资格');
    if (code == 1003) return (acc, '签到活动已结束');
    return (acc, '失败：HTTP ${res.status} code $code');
  }

  Future<(SignAccount, String)> _runQoder(SignAccount account) async {
    var acc = account;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (acc.expiresAt > 0 && acc.expiresAt < nowMs) {
      return (acc, '授权已过期，需重新登录');
    }

    const base = 'https://openapi.qoder.com.cn';
    final headers = NetClient.qHeaders(acc.token);
    final listReply = await _net.send(
      '$base/sash/api/v1/me/campaigns?clientType=10',
      method: 'GET',
      headers: headers,
    );
    if (listReply.status == 401 || listReply.status == 403) {
      return (acc, '授权已失效，请重新登录');
    }
    if (listReply.status != 200) {
      return (acc, '失败：活动列表 HTTP ${listReply.status}');
    }

    final campaigns = listReply.data['campaigns'];
    if (campaigns is! List<dynamic>) {
      return (acc, '失败：活动列表格式变化');
    }

    final fetchedUid = (listReply.data['uid'] ?? '').toString();
    if (fetchedUid.isNotEmpty) {
      acc = acc.copyWith(uid: fetchedUid);
    }

    var count = 0;
    var hasClaim = false;
    var total = 0;
    var failed = 0;

    for (final rawItem in campaigns) {
      if (rawItem is! Map<String, dynamic>) continue;
      if (rawItem['actionType'] != 'CLAIM_BENEFIT') continue;
      hasClaim = true;
      if (rawItem['claimStatus'] != 'CLAIMABLE') continue;
      final campaignId = (rawItem['campaignId'] ?? '').toString();
      if (campaignId.isEmpty) continue;

      final claimReply = await _net.send(
        '$base/sash/api/v1/me/campaigns/${Uri.encodeComponent(campaignId)}/claim',
        method: 'POST',
        headers: headers,
      );
      if (claimReply.status >= 200 && claimReply.status <= 299) {
        count++;
        final benefit = claimReply.data['benefit'] ?? rawItem['benefit'];
        if (benefit is Map<String, dynamic> && benefit['amount'] is num) {
          total += (benefit['amount'] as num).toInt();
        }
      } else {
        failed++;
      }
    }

    if (count > 0) {
      final creditPart = total > 0 ? '，+$total Credits' : '（金额待核实）';
      final failPart = failed > 0 ? '，$failed 项失败' : '';
      return (acc, '已领取 $count 项$creditPart$failPart');
    }
    if (failed > 0) {
      return (acc, '失败：$failed 项领取失败');
    }
    return (
      acc,
      hasClaim ? '已签到（当前活动已领取）' : '无可领取的活动（并非已签到）',
    );
  }

  /// Trae 国内版（api.trae.cn）：先查 checkin_credits/status，再调 claim。
  Future<String> _runTrae(SignAccount account) async {
    final headers = NetClient.traeHeaders(
      account.token,
      deviceId: account.extraString('deviceId'),
      requestId: _hexId(32),
    );
    final st = await _net.send(
      'https://api.trae.cn/trae/api/v2/ug/checkin_credits/status',
      method: 'POST',
      headers: headers,
    );
    if (st.status == 401 || st.status == 403) {
      return '授权已失效，请更新 Token';
    }
    if (st.status != 200) {
      return '失败：状态查询 HTTP ${st.status}';
    }
    final stCode = st.data['code'];
    if (stCode is num && stCode != 0) {
      return '失败：${st.msg}';
    }
    final dataObj = st.data['data'] is Map<String, dynamic>
        ? st.data['data'] as Map<String, dynamic>
        : st.data;
    final credits = _toInt(dataObj['credits']) + _toInt(dataObj['extra_credits']);
    if (dataObj['checked_in'] == true) {
      return '已签到（今日已领取）';
    }

    final claim = await _net.send(
      'https://api.trae.cn/trae/api/v2/ug/checkin_credits/claim',
      method: 'POST',
      headers: NetClient.traeHeaders(
        account.token,
        deviceId: account.extraString('deviceId'),
        requestId: _hexId(32),
      ),
    );
    if (claim.status == 401 || claim.status == 403) {
      return '授权已失效，请更新 Token';
    }
    final claimCode = claim.data['code'];
    if (claim.status >= 200 &&
        claim.status <= 299 &&
        (claimCode == null || claimCode == 0)) {
      return credits > 0 ? '已领取 +$credits 积分' : '已领取（金额待核实）';
    }
    return '失败：${claim.msg}';
  }

  /// WPS 灵犀（lingxi.wps.cn）：读取 daily_check_in 任务并领取智点。
  Future<String> _runLingxi(SignAccount account) async {
    final headers = NetClient.lingxiHeaders(account.token);
    final list = await _net.send(
      'https://lingxi.wps.cn/api/public/v1/tasks',
      method: 'GET',
      headers: headers,
    );
    if (list.status == 401 || list.status == 403) {
      return 'wps_sid 已失效，请重新录入';
    }
    if (list.status != 200) {
      return '失败：任务列表 HTTP ${list.status}';
    }
    final resFlag = (list.data['result'] ?? '').toString();
    if (resFlag.isNotEmpty && resFlag != 'ok') {
      return '失败：${list.msg}';
    }
    final dataObj = list.data['data'] is Map<String, dynamic>
        ? list.data['data'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final tasks = dataObj['tasks'];
    Map<String, dynamic>? dailyTask;
    if (tasks is List<dynamic>) {
      for (final t in tasks) {
        if (t is Map<String, dynamic> && t['task_key'] == 'daily_check_in') {
          dailyTask = t;
          break;
        }
      }
    }
    if (dailyTask == null) {
      return '失败：未找到每日签到任务';
    }

    final extra = dailyTask['extra'] is Map<String, dynamic>
        ? dailyTask['extra'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final todayDay = _toInt(extra['today_day']);
    final days = extra['check_in_days'];
    String todayStatus = (dailyTask['status'] ?? '').toString();
    var todayReward = 0;
    if (days is List<dynamic>) {
      for (final d in days) {
        if (d is Map<String, dynamic> && _toInt(d['day']) == todayDay) {
          todayStatus = (d['status'] ?? todayStatus).toString();
          todayReward = _toInt(d['reward']);
          break;
        }
      }
    }
    final streak = _toInt(extra['consecutive_days']);
    if (todayStatus == 'claimed') {
      return streak > 1 ? '已签到（连续 $streak 天）' : '已签到（今日已领取）';
    }
    if (todayStatus != 'available') {
      return '失败：今日签到暂不可领取';
    }

    final claim = await _net.send(
      'https://lingxi.wps.cn/api/public/v1/tasks/daily_check_in/claim',
      method: 'POST',
      headers: headers,
    );
    if (claim.status == 401 || claim.status == 403) {
      return 'wps_sid 已失效，请重新录入';
    }
    final cFlag = (claim.data['result'] ?? '').toString();
    if (claim.status < 200 ||
        claim.status > 299 ||
        (cFlag.isNotEmpty && cFlag != 'ok')) {
      return '失败：${claim.msg}';
    }
    final cData = claim.data['data'] is Map<String, dynamic>
        ? claim.data['data'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final reward = _toInt(cData['reward_amount']) > 0
        ? _toInt(cData['reward_amount'])
        : todayReward;
    final cExtra = cData['extra'] is Map<String, dynamic>
        ? cData['extra'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final newStreak = _toInt(cExtra['consecutive_days']);
    final ptsPart = reward > 0 ? ' +$reward 智点' : '';
    final streakPart = newStreak > 1 ? '（连签 $newStreak 天）' : '';
    return '已领取$ptsPart$streakPart';
  }

  /// 商汤小浣熊（xiaohuanxiong.com）：先激活 setting_info，再调 login/points/grant。
  Future<String> _runXiaohuanxiong(SignAccount account) async {
    final orgCode = account.extraString('orgCode');
    final deviceSeed = 'lingqian:${account.token}';
    final hash = sha256.convert(utf8.encode(deviceSeed)).toString();
    final deviceId =
        '${hash.substring(0, 8)}-${hash.substring(8, 12)}-${hash.substring(12, 16)}-'
        '${hash.substring(16, 20)}-${hash.substring(20, 32)}';
    final headers = NetClient.xhxHeaders(
      account.token,
      deviceId: deviceId,
      orgCode: orgCode,
    );

    final settingPath = orgCode.isNotEmpty
        ? '/api/web/org/user/office/v1/setting_info'
        : '/api/web/office/v3/setting_info';
    final settingRes = await _net.send(
      'https://xiaohuanxiong.com$settingPath',
      method: 'GET',
      headers: headers,
    );
    if (settingRes.status == 401 || settingRes.status == 403) {
      return '登录已失效，请重新录入 xhx_token';
    }

    var settingPoints = 0;
    final sData = settingRes.data['data'];
    if (sData is Map<String, dynamic>) {
      final claimObj = sData['daily_point_claim'];
      if (claimObj is Map<String, dynamic>) {
        settingPoints = _toInt(claimObj['points']);
      }
    }

    final grantRes = await _net.send(
      'https://xiaohuanxiong.com/api/web/desktop/v1/login/points/grant',
      method: 'POST',
      headers: headers,
    );
    if (grantRes.status == 401 || grantRes.status == 403) {
      return '登录已失效，请重新录入 xhx_token';
    }
    if (grantRes.status < 200 || grantRes.status > 299) {
      return '失败：${grantRes.msg}';
    }
    final gCode = grantRes.data['code'];
    if (gCode is num && gCode != 0) {
      return '失败：${grantRes.msg}';
    }
    final gData = grantRes.data['data'] is Map<String, dynamic>
        ? grantRes.data['data'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final popup = gData['popup'] is Map<String, dynamic>
        ? gData['popup'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final points = _toInt(popup['points']) > 0
        ? _toInt(popup['points'])
        : (_toInt(gData['points']) > 0 ? _toInt(gData['points']) : settingPoints);

    if (gData['granted'] == true) {
      return points > 0 ? '已领取 +$points 积分' : '已领取（金额待核实）';
    }
    return points > 0 ? '已签到（今日已领 +$points 积分）' : '已签到（今日已领取）';
  }

  /// 有道 LobsterAI（lobsterai-server.youdao.com）：自动探测活动位 + 续期 + 签到。
  Future<(SignAccount, String)> _runLobsterai(SignAccount account) async {
    var acc = account;
    final slotReply = await _net.send(
      'https://lobsterai-server.youdao.com/api/client-activities/slot'
      '?placement=desktop_sidebar&clientVersion=2026.12.17'
      '&containerApiVersion=2&platform=darwin',
      method: 'GET',
      headers: NetClient.lobsteraiHeaders(),
    );
    if (slotReply.status != 200 || slotReply.code != 0) {
      return (acc, '失败：读取活动位 ${slotReply.msg}');
    }
    final slotData = slotReply.data['data'];
    final activity = (slotData is Map<String, dynamic>)
        ? slotData['activity'] as Map<String, dynamic>?
        : null;
    if (activity == null) {
      return (acc, '当前暂无开放的签到活动');
    }

    final actCode = (activity['activityCode'] ?? '').toString();
    final rev = _toInt(activity['configRevision']);
    if (actCode.isEmpty) {
      return (acc, '当前暂无开放的签到活动');
    }

    Future<ApiReply> fetchCtx(String token) => _net.send(
          'https://lobsterai-server.youdao.com/api/client-activities/'
          '${Uri.encodeComponent(actCode)}/context?configRevision=$rev',
          method: 'GET',
          headers: NetClient.lobsteraiHeaders(token: token),
        );

    var ctxRes = await fetchCtx(acc.token);
    if (ctxRes.status == 401 || ctxRes.code == 40100) {
      acc = await _refreshLobsterai(acc);
      ctxRes = await fetchCtx(acc.token);
    }
    if (ctxRes.status == 401 || ctxRes.code == 40100) {
      return (acc, '授权已失效，请重新录入 Token');
    }
    if (ctxRes.status != 200 || ctxRes.code != 0) {
      return (acc, '失败：${ctxRes.msg}');
    }
    final ctxData = ctxRes.data['data'] is Map<String, dynamic>
        ? ctxRes.data['data'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final state = ctxData['state'] is Map<String, dynamic>
        ? ctxData['state'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final claimedDays = _toInt(state['claimedDays']);
    final reward = _toInt(state['rewardCredits']);
    if (state['claimedToday'] == true || state['completed'] == true) {
      return (
        acc,
        claimedDays > 0 ? '已签到（累计 $claimedDays 天）' : '已签到（今日已领取）',
      );
    }

    final bodyJson = jsonEncode({
      'configRevision': rev,
      'idempotencyKey': _hexId(24),
      'payload': const <String, dynamic>{},
    });
    final claimRes = await _net.send(
      'https://lobsterai-server.youdao.com/api/client-activities/'
      '${Uri.encodeComponent(actCode)}/actions/check_in',
      method: 'POST',
      headers: NetClient.lobsteraiHeaders(token: acc.token),
      body: bodyJson,
    );
    final cCode = claimRes.code;
    final cData = claimRes.data['data'] is Map<String, dynamic>
        ? claimRes.data['data'] as Map<String, dynamic>
        : const <String, dynamic>{};
    if (cCode == 51104 || cData['replayed'] == true) {
      return (acc, '已签到（今日已领取）');
    }
    if (claimRes.status == 401 || cCode == 40100 || cCode == 51102) {
      return (acc, '授权已失效，请重新录入 Token');
    }
    if (cCode == 51100 || cCode == 51101) {
      return (acc, '当前活动暂未开放');
    }
    if (claimRes.status < 200 || claimRes.status > 299 || cCode != 0) {
      return (acc, '失败：${claimRes.msg}');
    }
    final resultObj = cData['result'] is Map<String, dynamic>
        ? cData['result'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final credits = _toInt(resultObj['creditsGranted']) > 0
        ? _toInt(resultObj['creditsGranted'])
        : reward;
    final days = _toInt(resultObj['claimedDays']) > 0
        ? _toInt(resultObj['claimedDays'])
        : claimedDays + 1;
    final pts = credits > 0 ? ' +$credits 积分' : '';
    final dPart = days > 0 ? '（累计 $days 天）' : '';
    return (acc, '已领取$pts$dPart');
  }

  Future<SignAccount> _refreshLobsterai(SignAccount account) async {
    if (account.refreshToken.isEmpty) {
      throw Exception('Token 已过期且无 refreshToken');
    }
    final reply = await _net.send(
      'https://lobsterai-server.youdao.com/api/auth/refresh',
      method: 'POST',
      headers: NetClient.lobsteraiHeaders(),
      body: jsonEncode({'refreshToken': account.refreshToken}),
    );
    final data = reply.data['data'];
    if (reply.status != 200 ||
        reply.code != 0 ||
        data is! Map<String, dynamic> ||
        (data['accessToken'] ?? '').toString().isEmpty) {
      throw Exception('LobsterAI 续期失败，请重新录入 Token');
    }
    final newAccess = data['accessToken'].toString();
    final newRefresh =
        (data['refreshToken'] ?? account.refreshToken).toString();
    return account.copyWith(
      token: newAccess,
      refreshToken: newRefresh,
      expiresAt: NetClient.jwtExpMs(newAccess),
    );
  }

  /// 通用 NewAPI / OneAPI / AnyRouter 站点每日签到（用户显式配置 HTTPS 域名）。
  Future<String> _runNewApi(SignAccount account) async {
    final host = NetClient.normalizeCustomHttpsHost(account.host);
    if (host == null) {
      return '失败：站点域名无效（需合法 HTTPS 域名）';
    }
    final headers = NetClient.newApiHeaders(
      account.token,
      apiUser: account.extraString('apiUser'),
    );

    final checkinReply = await _net.send(
      'https://$host/api/user/checkin',
      method: 'POST',
      headers: headers,
      allowedCustomHost: host,
    );
    if (checkinReply.status == 401 || checkinReply.status == 403) {
      return '授权已失效，请更新 Cookie/Token';
    }
    if (checkinReply.status == 404) {
      return '失败：站点不支持 /api/user/checkin';
    }

    final success = checkinReply.data['success'] == true;
    final msg = checkinReply.msg;
    if (checkinReply.status >= 200 && checkinReply.status <= 299) {
      if (success) {
        final d = checkinReply.data['data'];
        if (d is Map<String, dynamic> && d['quota_awarded'] is num) {
          final awarded = (d['quota_awarded'] as num) / 500000;
          if (awarded > 0) {
            return '已领取 +\$${awarded.toStringAsFixed(2)}';
          }
        }
        return msg.isNotEmpty && msg != 'HTTP 200' ? '已领取（$msg）' : '已领取';
      }
      if (msg.contains('已签到') ||
          msg.contains('already') ||
          msg.contains('重复')) {
        return '已签到（今日已领取）';
      }
      return '失败：$msg';
    }
    return '失败：HTTP ${checkinReply.status} $msg';
  }

  int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  String _hexId(int length) {
    final byteLen = (length + 1) ~/ 2;
    final bytes = List<int>.generate(byteLen, (_) => _random.nextInt(256));
    return bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join()
        .substring(0, length);
  }
}
