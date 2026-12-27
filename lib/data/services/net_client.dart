import 'dart:async';
import 'dart:convert';
import 'dart:io';

class ApiReply {
  const ApiReply({
    required this.status,
    required this.data,
    this.rawText = '',
    this.location = '',
  });

  final int status;
  final Map<String, dynamic> data;
  final String rawText;
  final String location;

  int get code {
    final raw = data['code'];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) {
      final parsed = int.tryParse(raw.trim());
      if (parsed != null) return parsed;
    }
    return status;
  }

  String get msg {
    final raw = data['msg'] ?? data['message'] ?? data['hint'];
    String s;
    if (raw != null && raw.toString().trim().isNotEmpty) {
      s = raw.toString().trim();
    } else if (rawText.trim().isNotEmpty) {
      s = rawText.replaceAll(RegExp(r'\s+'), ' ').trim();
    } else if (location.isNotEmpty) {
      s = 'HTTP $status -> $location';
    } else {
      s = 'HTTP $status';
    }
    return s.length > 140 ? s.substring(0, 140) : s;
  }
}

class NetClient {
  static const List<String> workbuddyCnHosts = [
    'www.workbuddy.cn',
    'www.codebuddy.cn',
    'copilot.tencent.com',
  ];

  static const String workbuddyIntlHost = 'www.workbuddy.ai';

  static const Set<String> _allowedHosts = {
    'www.workbuddy.cn',
    'www.codebuddy.cn',
    'copilot.tencent.com',
    'www.workbuddy.ai',
    'openapi.qoder.com.cn',
    'api.trae.cn',
    'lingxi.wps.cn',
    'xiaohuanxiong.com',
    'lobsterai-server.youdao.com',
  };

  static const int _maxResponseBytes = 300000;

  static bool isWorkbuddyCnHost(String host) =>
      workbuddyCnHosts.contains(host.trim().toLowerCase());

  static String normalizeWorkbuddyHost(String host, {bool intl = false}) {
    if (intl) return workbuddyIntlHost;
    final h = host.trim().toLowerCase();
    return isWorkbuddyCnHost(h) ? h : 'www.workbuddy.cn';
  }

  /// 校验并规范化自定义 HTTPS 站点域名（供 NewAPI / AnyRouter 等中转站使用）。
  static String? normalizeCustomHttpsHost(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final candidate =
        trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(candidate);
    if (uri == null || uri.scheme.toLowerCase() != 'https') return null;
    final host = uri.host.trim().toLowerCase();
    if (host.isEmpty || !host.contains('.')) return null;
    // 禁止本机回环或明显非法地址
    if (host == 'localhost' || host.endsWith('.local')) return null;
    if (RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host)) return null;
    return host;
  }

  static bool isTransientNetworkError(Object error) {
    return error is SocketException ||
        error is TimeoutException ||
        error is HandshakeException ||
        error is HttpException ||
        error is TlsException;
  }

  static String friendlyError(Object error) {
    if (error is SocketException) {
      return 'DNS/网络连接失败（${error.address?.host ?? error.message}），请检查网络或切换 Wi-Fi/流量';
    }
    if (error is TimeoutException) {
      return '请求超时，请检查网络稳定性';
    }
    return error.toString().replaceFirst('Exception: ', '');
  }

  Future<ApiReply> send(
    String url, {
    String method = 'GET',
    Map<String, String> headers = const {},
    String body = '{}',
    String? allowedCustomHost,
  }) async {
    final uri = Uri.parse(url);
    if (uri.scheme != 'https') {
      throw Exception('只允许 HTTPS 请求');
    }
    final targetHost = uri.host.toLowerCase();
    final customAllowed = allowedCustomHost?.trim().toLowerCase();
    if (!_allowedHosts.contains(targetHost) &&
        (customAllowed == null ||
            customAllowed.isEmpty ||
            targetHost != customAllowed)) {
      throw Exception('非允许的服务端：${uri.host}');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);

    try {
      final request = await client
          .openUrl(method, uri)
          .timeout(const Duration(seconds: 12));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      headers.forEach((key, value) {
        request.headers.set(key, value);
      });

      if (method == 'POST') {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(body));
      }

      final response =
          await request.close().timeout(const Duration(seconds: 12));
      final chunks = <int>[];
      await for (final chunk in response) {
        chunks.addAll(chunk);
        if (chunks.length >= _maxResponseBytes) break;
      }

      final text = utf8.decode(
        chunks.length > _maxResponseBytes
            ? chunks.sublist(0, _maxResponseBytes)
            : chunks,
        allowMalformed: true,
      );

      Map<String, dynamic> parsed = {};
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map<String, dynamic>) {
          parsed = decoded;
        }
      } catch (_) {
        parsed = {};
      }

      final location = response.headers.value(HttpHeaders.locationHeader) ?? '';
      return ApiReply(
        status: response.statusCode,
        data: parsed,
        rawText: parsed.isEmpty ? text : '',
        location: location,
      );
    } finally {
      client.close(force: true);
    }
  }

  static Map<String, dynamic> jwtClaims(String jwt) {
    try {
      final parts = jwt.split('.');
      if (parts.length < 2) return const {};
      final normalized = base64Url.normalize(parts[1]);
      final payload = utf8.decode(base64Url.decode(normalized));
      final map = jsonDecode(payload);
      if (map is Map<String, dynamic>) return map;
      return const {};
    } catch (_) {
      return const {};
    }
  }

  static String jwtSub(String jwt) {
    final claims = jwtClaims(jwt);
    final data = claims['data'];
    if (data is Map<String, dynamic> && data['id'] != null) {
      return data['id'].toString();
    }
    return (claims['sub'] ?? '').toString();
  }

  static int jwtExpMs(String jwt) {
    final claims = jwtClaims(jwt);
    final exp = claims['exp'];
    if (exp is num && exp > 0) {
      return exp.toInt() * 1000;
    }
    return 0;
  }

  static String jwtDisplayName(String jwt) {
    final claims = jwtClaims(jwt);
    final raw = (claims['nickname'] ??
            claims['preferred_username'] ??
            claims['name'] ??
            '')
        .toString()
        .trim();
    return raw;
  }

  static String workbuddyProductCode(String host, {bool intl = false}) {
    if (intl) return 'workbuddy';
    return host.toLowerCase().contains('copilot.tencent.com')
        ? 'codebuddy'
        : 'workbuddy';
  }

  static String workbuddyUserAgent(String host, {bool intl = false}) {
    if (intl) return 'WorkBuddy/5.5.2 WorkBuddy AI/5.5.2 CLI/5.5.2';
    return host.toLowerCase().contains('copilot.tencent.com')
        ? 'CodeBuddyIDE/1.106.1'
        : 'WorkBuddy/5.5.2 CLI/5.5.2';
  }

  static Map<String, String> wbHeaders(
    String token,
    String host,
    String uid, {
    bool intl = false,
  }) =>
      {
        'Authorization': 'Bearer $token',
        if (uid.isNotEmpty) 'X-User-Id': uid,
        'X-Domain': host,
        'X-Product': 'SaaS',
        'X-Product-Code': workbuddyProductCode(host, intl: intl),
        'User-Agent': workbuddyUserAgent(host, intl: intl),
      };

  static Map<String, String> wbAccountHeaders(
    String token,
    String host, {
    bool intl = false,
  }) =>
      {
        'Authorization': 'Bearer $token',
        'X-Domain': host,
        'X-Product': 'SaaS',
        'X-Product-Code': workbuddyProductCode(host, intl: intl),
        'User-Agent': workbuddyUserAgent(host, intl: intl),
        'X-No-User-Id': 'true',
        'X-No-Enterprise-Id': 'true',
        'X-No-Department-Info': 'true',
      };

  static Map<String, String> wbLoginHeaders(
    String host, {
    bool intl = false,
  }) =>
      {
        'X-Domain': host,
        'X-Product': 'SaaS',
        'X-Product-Code': workbuddyProductCode(host, intl: intl),
        'User-Agent': workbuddyUserAgent(host, intl: intl),
        'X-Requested-With': 'XMLHttpRequest',
        'X-No-Authorization': 'true',
        'X-No-User-Id': 'true',
        'X-No-Enterprise-Id': 'true',
        'X-No-Department-Info': 'true',
      };

  static Map<String, String> qHeaders(String token) => {
        'Authorization': 'Bearer $token',
        'User-Agent': 'Qoder',
        'Cosy-ClientType': '10',
        'Cosy-Version': '0.3.3',
        'Cosy-MachineOS': 'android',
      };

  static Map<String, String> traeHeaders(
    String token, {
    String deviceId = '',
    String requestId = '',
  }) {
    final cleanToken = token
        .trim()
        .replaceFirst(RegExp(r'^(Cloud-IDE-JWT|Bearer)\s+', caseSensitive: false), '');
    return {
      'Authorization': 'Cloud-IDE-JWT $cleanToken',
      'User-Agent': 'VSCode 1.107.1 (TRAE SOLO CN)',
      'x-user-region': 'CN',
      'package-type': 'stable_cn',
      'x-lscbd-aid': '787976',
      'x-lscbd-platform': 'windows',
      'app-version': '0.1.51',
      'Accept': '*/*',
      if (requestId.isNotEmpty) 'x-request-id': requestId,
      'x-device-brand': 'To be filled by O.E.M.',
      'x-device-type': 'windows',
      'x-lgw-req-sdk-type': '3',
      if (deviceId.isNotEmpty) 'x-device-id': deviceId,
    };
  }

  static Map<String, String> lingxiHeaders(String rawSid) {
    final trimmed = rawSid.trim();
    final sidMatch = RegExp(r'(?:^|;\s*)wps_sid=([^;]+)').firstMatch(trimmed);
    final sid = sidMatch != null ? sidMatch.group(1)!.trim() : trimmed;
    return {
      'Accept': 'application/json',
      'Referer': 'https://lingxi.wps.cn/',
      'Cookie': 'wps_sid=$sid',
      'User-Agent':
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) WPSLingxi/1.3.31 Chrome/120.0.0.0 Safari/537.36',
    };
  }

  static String extractXhxToken(String rawInput) {
    final trimmed = rawInput.trim();
    if (!trimmed.contains('=')) return trimmed;
    for (final part in trimmed.split(RegExp(r';\s*'))) {
      final idx = part.indexOf('=');
      if (idx <= 0) continue;
      final k = part.substring(0, idx).trim();
      final v = part.substring(idx + 1).trim();
      if (k == 'xhx_token') return v;
    }
    for (final part in trimmed.split(RegExp(r';\s*'))) {
      final idx = part.indexOf('=');
      if (idx <= 0) continue;
      final k = part.substring(0, idx).trim();
      final v = part.substring(idx + 1).trim();
      if (k.endsWith('raccoon_token')) return v;
    }
    return '';
  }

  static Map<String, String> xhxHeaders(
    String rawCred, {
    String deviceId = '',
    String orgCode = '',
  }) {
    final trimmed = rawCred.trim();
    final isCookie = trimmed.contains('=');
    final token = extractXhxToken(trimmed);
    final cookie = isCookie ? trimmed : 'xhx_token=$trimmed';
    return {
      'Accept': 'application/json',
      'Referer': 'https://xiaohuanxiong.com/work/home',
      'Cookie': cookie,
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
      if (deviceId.isNotEmpty) ...{
        'x-client-platform': 'win32',
        'x-client-version': '1.0.0',
        'x-client-device-id': deviceId,
        'x-raccoon-language': 'zh',
      },
      if (orgCode.isNotEmpty) 'x-org-code': orgCode,
    };
  }

  static Map<String, String> lobsteraiHeaders({String token = ''}) => {
        'Accept': 'application/json',
        'Cache-Control': 'no-store',
        if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  static Map<String, String> newApiHeaders(
    String credential, {
    String apiUser = '',
  }) {
    final trimmed = credential.trim();
    final isCookie = trimmed.contains('=');
    return {
      'Accept': 'application/json',
      'X-Requested-With': 'XMLHttpRequest',
      if (isCookie)
        'Cookie': trimmed
      else
        'Authorization': trimmed.toLowerCase().startsWith('bearer ')
            ? trimmed
            : 'Bearer $trimmed',
      if (apiUser.isNotEmpty) 'New-Api-User': apiUser,
    };
  }
}
