import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../models/sign_account.dart';
import 'net_client.dart';

class LoginSession {
  LoginSession({
    required this.provider,
    required this.url,
    this.host = '',
    this.nonce = '',
    this.verifier = '',
    DateTime? startedAt,
  }) : startedAt = startedAt ?? DateTime.now();

  final String provider;
  final String url;
  final String host;
  final String nonce;
  final String verifier;
  final DateTime startedAt;

  Map<String, dynamic>? cachedToken;
  int accountAttempts = 0;

  bool get isWorkbuddy =>
      provider == 'workbuddy' || provider == 'workbuddy-intl';

  Duration get timeout =>
      isWorkbuddy ? const Duration(minutes: 10) : const Duration(minutes: 5);

  Duration get pollInterval =>
      isWorkbuddy ? const Duration(seconds: 3) : const Duration(seconds: 2);

  bool get isExpired => DateTime.now().difference(startedAt) >= timeout;
}

class AuthFlowService {
  AuthFlowService({NetClient? net}) : _net = net ?? NetClient();

  final NetClient _net;
  final Random _secureRandom = Random.secure();

  Future<LoginSession> start(String provider) async {
    if (provider == 'workbuddy') {
      return _startWorkbuddy(
        provider: provider,
        intl: false,
        candidates: const [
          ('www.workbuddy.cn', 'workbuddy'),
          ('www.codebuddy.cn', 'workbuddy'),
          ('www.codebuddy.cn', 'WorkBuddy'),
          ('copilot.tencent.com', 'ide'),
        ],
      );
    }

    if (provider == 'workbuddy-intl') {
      return _startWorkbuddy(
        provider: provider,
        intl: true,
        candidates: const [
          ('www.workbuddy.ai', 'ide'),
          ('www.workbuddy.ai', 'workbuddy'),
        ],
      );
    }

    if (provider != 'qoder-cn') {
      throw Exception('该平台请使用凭据录入方式添加');
    }

    final rawBytes = List<int>.generate(32, (_) => _secureRandom.nextInt(256));
    final verifier = base64UrlEncode(rawBytes).replaceAll('=', '');
    final digest = sha256.convert(utf8.encode(verifier));
    final challenge = base64UrlEncode(digest.bytes).replaceAll('=', '');
    final nonce = uuidV4();
    final machineId = uuidV4();

    // 经阿里云 SSO 入口中转，避免直开 /device/selectAccounts 产生显式 :443 回调报 400
    final deviceUrl = 'https://qoder.cn/device/selectAccounts'
        '?challenge=${Uri.encodeQueryComponent(challenge)}'
        '&challenge_method=S256'
        '&machine_id=${Uri.encodeQueryComponent(machineId)}'
        '&nonce=${Uri.encodeQueryComponent(nonce)}';
    final url = 'https://qoder.cn/sso/login/aliyun'
        '?oauth_callback=${Uri.encodeQueryComponent(deviceUrl)}'
        '&directLogin=true';

    return LoginSession(
      provider: provider,
      url: url,
      host: 'openapi.qoder.com.cn',
      nonce: nonce,
      verifier: verifier,
    );
  }

  Future<LoginSession> _startWorkbuddy({
    required String provider,
    required bool intl,
    required List<(String, String)> candidates,
  }) async {
    final errors = <String>[];
    for (final (host, platform) in candidates) {
      try {
        final reply = await _net.send(
          'https://$host/v2/plugin/auth/state?platform=$platform',
          method: 'POST',
          headers: NetClient.wbLoginHeaders(host, intl: intl),
        );
        final data = reply.data['data'];
        if (reply.status == 200 &&
            reply.code == 0 &&
            data is Map<String, dynamic> &&
            (data['state'] ?? '').toString().isNotEmpty) {
          final authUrl = (data['authUrl'] ?? '').toString();
          if (!authUrl.startsWith('https://')) {
            errors.add('$host: 官方授权链接不是 HTTPS');
            continue;
          }
          return LoginSession(
            provider: provider,
            url: authUrl,
            host: host,
            nonce: data['state'].toString(),
          );
        }
        errors.add(
          '$host($platform): HTTP ${reply.status} code ${reply.code} ${reply.msg}',
        );
      } catch (e) {
        errors.add('$host($platform): ${NetClient.friendlyError(e)}');
      }
    }

    final label = intl ? 'WorkBuddy 国际版' : 'WorkBuddy 国内版';
    throw Exception('$label 初始化授权失败：${errors.join(' | ')}');
  }

  Future<SignAccount?> poll(LoginSession session) {
    if (session.provider == 'workbuddy' ||
        session.provider == 'workbuddy-intl') {
      return _pollWorkbuddy(
        session,
        intl: session.provider == 'workbuddy-intl',
      );
    }
    return _pollQoder(session);
  }

  Future<SignAccount?> _pollWorkbuddy(
    LoginSession session, {
    required bool intl,
  }) async {
    final host = NetClient.normalizeWorkbuddyHost(session.host, intl: intl);
    final state = session.nonce;

    if (session.cachedToken == null) {
      final reply = await _net.send(
        'https://$host/v2/plugin/auth/token?state=${Uri.encodeQueryComponent(state)}',
        method: 'GET',
        headers: NetClient.wbLoginHeaders(host, intl: intl),
      );
      if (reply.code == 11217 || reply.status == 429 || reply.status >= 500) {
        return null;
      }
      final data = reply.data['data'];
      if (reply.status != 200 ||
          reply.code != 0 ||
          data is! Map<String, dynamic> ||
          (data['accessToken'] ?? '').toString().isEmpty) {
        throw Exception(
          'WorkBuddy 授权失败 ($host HTTP ${reply.status} code ${reply.code})：${reply.msg}',
        );
      }
      session.cachedToken = data;
    }

    final data = session.cachedToken!;
    final access = (data['accessToken'] ?? '').toString();
    var uid = NetClient.jwtSub(access);
    var name = NetClient.jwtDisplayName(access);
    if (name.isEmpty) name = intl ? 'WorkBuddy 国际版账号' : 'WorkBuddy 账号';

    try {
      final accReply = await _net.send(
        'https://$host/v2/plugin/login/account?state=${Uri.encodeQueryComponent(state)}',
        method: 'GET',
        headers: NetClient.wbAccountHeaders(access, host, intl: intl),
      );
      final info = accReply.data['data'];
      if (accReply.code == 12151 && session.accountAttempts++ < 7) {
        return null;
      }
      if (accReply.code == 0 && info is Map<String, dynamic>) {
        final fetchedUid = (info['uid'] ?? '').toString();
        if (fetchedUid.isNotEmpty) uid = fetchedUid;
        final fetchedName =
            (info['name'] ?? info['nickname'] ?? '').toString().trim();
        if (fetchedName.isNotEmpty) name = fetchedName;
      }
    } catch (_) {
      if (session.accountAttempts++ < 4) return null;
    }

    final rawExpires = data['expiresIn'];
    final expiresIn = rawExpires is num
        ? rawExpires.toInt()
        : int.tryParse('${rawExpires ?? ''}') ?? 0;
    final expiresAt = expiresIn > 0
        ? DateTime.now().millisecondsSinceEpoch + expiresIn * 1000
        : NetClient.jwtExpMs(access);

    return SignAccount(
      id: uuidV4(),
      provider: session.provider,
      name: name,
      uid: uid,
      token: access,
      refreshToken: (data['refreshToken'] ?? '').toString(),
      host: host,
      expiresAt: expiresAt,
    );
  }

  Future<SignAccount?> _pollQoder(LoginSession session) async {
    final url = 'https://openapi.qoder.com.cn/api/v1/deviceToken/poll'
        '?nonce=${Uri.encodeQueryComponent(session.nonce)}'
        '&verifier=${Uri.encodeQueryComponent(session.verifier)}'
        '&challenge_method=S256';
    final reply = await _net.send(
      url,
      method: 'GET',
      headers: const {'User-Agent': 'Go-http-client/2.0'},
    );
    if (reply.status == 202 ||
        reply.status == 404 ||
        reply.status == 429 ||
        reply.status >= 500) {
      return null;
    }
    if (reply.status != 200) {
      throw Exception('Qoder 授权失败 HTTP ${reply.status}：${reply.msg}');
    }
    final token = (reply.data['token'] ??
            reply.data['access_token'] ??
            (reply.data['data'] is Map ? reply.data['data']['token'] : '') ??
            '')
        .toString();
    if (token.isEmpty) {
      return null;
    }

    var name = 'Qoder CN 账号';
    try {
      final userReply = await _net.send(
        'https://openapi.qoder.com.cn/api/v1/userinfo',
        method: 'GET',
        headers: {
          'Authorization': 'Bearer $token',
          'User-Agent': 'Go-http-client/2.0',
        },
      );
      final fetched =
          (userReply.data['name'] ?? userReply.data['username'] ?? '')
              .toString()
              .trim();
      if (fetched.isNotEmpty) name = fetched;
    } catch (_) {}

    final rawExpires = reply.data['expires_in'];
    final expiresIn = rawExpires is num
        ? rawExpires.toInt()
        : int.tryParse('${rawExpires ?? ''}') ?? 0;
    final expiresAt = expiresIn > 0
        ? DateTime.now().millisecondsSinceEpoch + expiresIn * 1000
        : 0;

    return SignAccount(
      id: uuidV4(),
      provider: 'qoder-cn',
      name: name,
      uid: (reply.data['user_id'] ?? '').toString(),
      token: token,
      refreshToken: (reply.data['refresh_token'] ?? '').toString(),
      host: 'openapi.qoder.com.cn',
      expiresAt: expiresAt,
    );
  }

  /// 生成随机 UUID v4。
  String uuidV4() {
    final b = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String hex(int v) => v.toRadixString(16).padLeft(2, '0');
    final h = b.map(hex).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-'
        '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }
}
