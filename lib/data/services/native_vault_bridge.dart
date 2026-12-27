import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/sign_account.dart';

abstract class VaultRepository {
  Future<List<SignAccount>> getAccounts();
  Future<void> putAccount(SignAccount account);
  Future<void> removeAccount(String id);
  Future<bool> isAutoEnabled();
  Future<void> setAutoEnabled(bool enabled);
  Future<List<String>> getLogs();
  Future<void> appendLog(String message);
  Future<void> clearLogs();
}

/// Bridges Flutter UI to Android Keystore AES-GCM Vault & JobScheduler.
/// Falls back cleanly to in-memory storage on non-Android platforms/tests.
class NativeVaultBridge implements VaultRepository {
  static const MethodChannel _channel =
      MethodChannel('com.qinghan.aicheckin/native');

  final InMemoryVaultRepository _fallback = InMemoryVaultRepository();

  Future<T> _invokeOrFallback<T>(
    Future<T> Function() nativeCall,
    Future<T> Function() fallbackCall,
  ) async {
    try {
      return await nativeCall();
    } on MissingPluginException {
      return fallbackCall();
    }
  }

  @override
  Future<List<SignAccount>> getAccounts() {
    return _invokeOrFallback(
      () async {
        final raw = await _channel.invokeMethod<String>('getAccounts') ?? '[]';
        final decoded = jsonDecode(raw) as List<dynamic>;
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(SignAccount.fromJson)
            .toList();
      },
      _fallback.getAccounts,
    );
  }

  @override
  Future<void> putAccount(SignAccount account) {
    return _invokeOrFallback(
      () async {
        await _channel.invokeMethod('putAccount', {'json': account.toJsonString()});
      },
      () => _fallback.putAccount(account),
    );
  }

  @override
  Future<void> removeAccount(String id) {
    return _invokeOrFallback(
      () async {
        await _channel.invokeMethod('removeAccount', {'id': id});
      },
      () => _fallback.removeAccount(id),
    );
  }

  @override
  Future<bool> isAutoEnabled() {
    return _invokeOrFallback(
      () async => (await _channel.invokeMethod<bool>('isAutoEnabled')) ?? false,
      _fallback.isAutoEnabled,
    );
  }

  @override
  Future<void> setAutoEnabled(bool enabled) {
    return _invokeOrFallback(
      () async {
        await _channel.invokeMethod('setAutoEnabled', {'enabled': enabled});
      },
      () => _fallback.setAutoEnabled(enabled),
    );
  }

  @override
  Future<List<String>> getLogs() {
    return _invokeOrFallback(
      () async {
        final list = await _channel.invokeMethod<List<dynamic>>('getLogs') ?? [];
        return list.map((e) => e.toString()).toList();
      },
      _fallback.getLogs,
    );
  }

  @override
  Future<void> appendLog(String message) {
    return _invokeOrFallback(
      () async {
        await _channel.invokeMethod('appendLog', {'message': message});
      },
      () => _fallback.appendLog(message),
    );
  }

  @override
  Future<void> clearLogs() {
    return _invokeOrFallback(
      () async {
        await _channel.invokeMethod('clearLogs');
      },
      _fallback.clearLogs,
    );
  }
}

class InMemoryVaultRepository implements VaultRepository {
  final List<SignAccount> _accounts = [];
  final List<String> _logs = [];
  bool _auto = false;

  @override
  Future<List<SignAccount>> getAccounts() async => List.unmodifiable(_accounts);

  @override
  Future<void> putAccount(SignAccount account) async {
    final index = _accounts.indexWhere(
      (it) =>
          it.provider == account.provider &&
          ((it.uid.isNotEmpty && it.uid == account.uid) || it.id == account.id),
    );
    if (index >= 0) {
      _accounts[index] = account;
    } else {
      _accounts.add(account);
    }
  }

  @override
  Future<void> removeAccount(String id) async {
    _accounts.removeWhere((it) => it.id == id);
  }

  @override
  Future<bool> isAutoEnabled() async => _auto;

  @override
  Future<void> setAutoEnabled(bool enabled) async {
    _auto = enabled;
  }

  @override
  Future<List<String>> getLogs() async => List.unmodifiable(_logs);

  @override
  Future<void> appendLog(String message) async {
    final now = DateTime.now().toUtc().add(const Duration(hours: 8));
    final ts =
        '${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final clipped = message.length > 180 ? message.substring(0, 180) : message;
    _logs.insert(0, '$ts  $clipped');
    if (_logs.length > 100) {
      _logs.removeRange(100, _logs.length);
    }
  }

  @override
  Future<void> clearLogs() async {
    _logs.clear();
  }
}
