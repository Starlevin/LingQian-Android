import 'dart:convert';

import 'provider_catalog.dart';

enum AccountStatusTone {
  success,
  pending,
  error,
}

class SignAccount {
  const SignAccount({
    required this.id,
    required this.provider,
    required this.name,
    required this.uid,
    required this.token,
    this.refreshToken = '',
    this.host = '',
    this.expiresAt = 0,
    this.lastDay = '',
    this.lastState = '等待签到',
    this.extra = '',
  });

  final String id;
  final String provider;
  final String name;
  final String uid;
  final String token;
  final String refreshToken;
  final String host;
  final int expiresAt;
  final String lastDay;
  final String lastState;

  /// JSON 字符串形式的扩展参数（如 deviceId / apiUser / orgCode），兼容旧版密文结构。
  final String extra;

  String get providerTitle => ProviderCatalog.titleOf(provider);

  String get providerShort => ProviderCatalog.shortOf(provider);

  Map<String, dynamic> get extraMap {
    if (extra.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(extra);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return const {};
  }

  String extraString(String key) => (extraMap[key] ?? '').toString().trim();

  bool isCheckedInOn(String shanghaiDay) {
    return lastDay == shanghaiDay &&
        (lastState.startsWith('已领取') || lastState.startsWith('已签到'));
  }

  AccountStatusTone statusTone(String shanghaiDay) {
    if (isCheckedInOn(shanghaiDay)) return AccountStatusTone.success;
    if (lastState.startsWith('失败') ||
        lastState.contains('失效') ||
        lastState.contains('过期')) {
      return AccountStatusTone.error;
    }
    return AccountStatusTone.pending;
  }

  SignAccount copyWith({
    String? id,
    String? provider,
    String? name,
    String? uid,
    String? token,
    String? refreshToken,
    String? host,
    int? expiresAt,
    String? lastDay,
    String? lastState,
    String? extra,
  }) {
    return SignAccount(
      id: id ?? this.id,
      provider: provider ?? this.provider,
      name: name ?? this.name,
      uid: uid ?? this.uid,
      token: token ?? this.token,
      refreshToken: refreshToken ?? this.refreshToken,
      host: host ?? this.host,
      expiresAt: expiresAt ?? this.expiresAt,
      lastDay: lastDay ?? this.lastDay,
      lastState: lastState ?? this.lastState,
      extra: extra ?? this.extra,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'provider': provider,
        'name': name,
        'uid': uid,
        'token': token,
        'refreshToken': refreshToken,
        'host': host,
        'expiresAt': expiresAt,
        'lastDay': lastDay,
        'lastState': lastState,
        if (extra.isNotEmpty) 'extra': extra,
      };

  String toJsonString() => jsonEncode(toJson());

  factory SignAccount.fromJson(Map<String, dynamic> json) {
    return SignAccount(
      id: (json['id'] ?? '').toString(),
      provider: (json['provider'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      uid: (json['uid'] ?? '').toString(),
      token: (json['token'] ?? '').toString(),
      refreshToken: (json['refreshToken'] ?? '').toString(),
      host: (json['host'] ?? '').toString(),
      expiresAt: (json['expiresAt'] is num)
          ? (json['expiresAt'] as num).toInt()
          : int.tryParse('${json['expiresAt']}') ?? 0,
      lastDay: (json['lastDay'] ?? '').toString(),
      lastState: (json['lastState'] ?? '等待签到').toString(),
      extra: (json['extra'] ?? '').toString(),
    );
  }
}
