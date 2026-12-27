import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingqian/data/models/provider_catalog.dart';
import 'package:lingqian/data/models/sign_account.dart';
import 'package:lingqian/data/services/native_vault_bridge.dart';
import 'package:lingqian/data/services/net_client.dart';
import 'package:lingqian/data/services/update_service.dart';
import 'package:lingqian/state/lingqian_controller.dart';

String _fakeJwt(Map<String, dynamic> payload) {
  final header = base64Url.encode(utf8.encode('{"alg":"none","typ":"JWT"}'));
  final body = base64Url.encode(utf8.encode(jsonEncode(payload)));
  return '$header.$body.sig';
}

void main() {
  group('ProviderCatalog', () {
    test('包含 8 个唯一平台且元数据完整', () {
      expect(ProviderCatalog.all.length, 8);
      final ids = ProviderCatalog.all.map((e) => e.id).toSet();
      expect(ids.length, 8);
      expect(
        ids,
        containsAll([
          'workbuddy',
          'workbuddy-intl',
          'qoder-cn',
          'trae-cn',
          'wps-lingxi',
          'xiaohuanxiong',
          'lobsterai',
          'newapi',
        ]),
      );
      for (final spec in ProviderCatalog.all) {
        expect(spec.title, isNotEmpty);
        expect(spec.shortName, isNotEmpty);
      }
    });
  });

  group('SignAccount', () {
    test('JSON 往返序列化兼容旧版无 extra 数据', () {
      final legacy = SignAccount.fromJson({
        'id': 'a1',
        'provider': 'workbuddy',
        'name': '主号',
        'uid': 'u1',
        'token': 'tok',
        'refreshToken': 'ref',
        'host': 'www.workbuddy.cn',
        'expiresAt': 12345,
        'lastDay': '2026-12-27',
        'lastState': '已领取 +50 Credits',
      });
      expect(legacy.extra, isEmpty);
      expect(legacy.isCheckedInOn('2026-12-27'), isTrue);
      expect(legacy.isCheckedInOn('2026-12-28'), isFalse);

      final withExtra = legacy.copyWith(
        provider: 'newapi',
        extra: jsonEncode({'apiUser': '42'}),
      );
      final decoded = SignAccount.fromJson(jsonDecode(withExtra.toJsonString()));
      expect(decoded.extraString('apiUser'), '42');
      expect(decoded.providerShort, '中转站');
    });
  });

  group('NetClient 安全校验与请求头', () {
    test('自定义 HTTPS 域名校验拒绝非法与本地地址', () {
      expect(NetClient.normalizeCustomHttpsHost('anyrouter.top'), 'anyrouter.top');
      expect(NetClient.normalizeCustomHttpsHost('https://api.example.com/path'), 'api.example.com');
      expect(NetClient.normalizeCustomHttpsHost('http://anyrouter.top'), isNull);
      expect(NetClient.normalizeCustomHttpsHost('https://localhost:8080'), isNull);
      expect(NetClient.normalizeCustomHttpsHost('https://127.0.0.1'), isNull);
      expect(NetClient.normalizeCustomHttpsHost('not-a-domain'), isNull);
    });

    test('WorkBuddy 国内/国际/copilot 请求头匹配', () {
      final cn = NetClient.wbHeaders('t', 'www.workbuddy.cn', 'u1');
      expect(cn['X-Product-Code'], 'workbuddy');
      expect(cn['X-User-Id'], 'u1');

      final copilot = NetClient.wbHeaders('t', 'copilot.tencent.com', 'u2');
      expect(copilot['X-Product-Code'], 'codebuddy');
      expect(copilot['User-Agent'], contains('CodeBuddyIDE'));

      final intl = NetClient.wbHeaders('t', 'www.workbuddy.ai', 'u3', intl: true);
      expect(intl['X-Product-Code'], 'workbuddy');
      expect(intl['User-Agent'], contains('WorkBuddy AI'));
    });

    test('Trae 请求头使用 Cloud-IDE-JWT 并避免重复前缀', () {
      final h = NetClient.traeHeaders(
        'Cloud-IDE-JWT my_jwt_token',
        deviceId: 'dev-1',
        requestId: 'req-1',
      );
      expect(h['Authorization'], 'Cloud-IDE-JWT my_jwt_token');
      expect(h['x-device-id'], 'dev-1');
      expect(h['x-user-region'], 'CN');
      expect(h['x-lscbd-aid'], '787976');
    });

    test('WPS 灵犀从整条 Cookie 中精准提取 wps_sid', () {
      final h = NetClient.lingxiHeaders('foo=1; wps_sid=V02abc123; bar=2');
      expect(h['Cookie'], 'wps_sid=V02abc123');
      final h2 = NetClient.lingxiHeaders('V02direct');
      expect(h2['Cookie'], 'wps_sid=V02direct');
    });

    test('小浣熊兼容裸 token、xhx_token 与旧版 raccoon_token', () {
      expect(NetClient.extractXhxToken('bare_tok'), 'bare_tok');
      expect(NetClient.extractXhxToken('a=1; xhx_token=new_tok; b=2'), 'new_tok');
      expect(NetClient.extractXhxToken('dev_raccoon_token=old_tok'), 'old_tok');
      final h = NetClient.xhxHeaders('bare_tok', deviceId: 'd1', orgCode: 'org');
      expect(h['Cookie'], 'xhx_token=bare_tok');
      expect(h['Authorization'], 'Bearer bare_tok');
      expect(h['x-org-code'], 'org');
    });

    test('NewAPI 兼容 Cookie 与 Access Token 并携带 New-Api-User', () {
      final c = NetClient.newApiHeaders('session=xyz', apiUser: '10086');
      expect(c['Cookie'], 'session=xyz');
      expect(c.containsKey('Authorization'), isFalse);
      expect(c['New-Api-User'], '10086');

      final b = NetClient.newApiHeaders('sk-token', apiUser: '7');
      expect(b['Authorization'], 'Bearer sk-token');
      expect(b['New-Api-User'], '7');
    });

    test('JWT 载荷解析支持 sub / data.id / exp / nickname', () {
      final jwt = _fakeJwt({
        'data': {'id': '9988'},
        'nickname': '测试用户',
        'exp': 1900000000,
      });
      expect(NetClient.jwtSub(jwt), '9988');
      expect(NetClient.jwtDisplayName(jwt), '测试用户');
      expect(NetClient.jwtExpMs(jwt), 1900000000 * 1000);
    });
  });

  group('UpdateService SemVer', () {
    test('正式版渠道忽略 prerelease 并选择最高版本', () {
      final releases = [
        {'tag_name': 'v0.5.0', 'prerelease': false, 'assets': []},
        {'tag_name': 'v0.6.0-beta.1', 'prerelease': true, 'assets': []},
      ];
      expect(
        UpdateService.selectBestRelease(releases, channel: UpdateChannel.stable)
            ?.tagName,
        'v0.5.0',
      );
      expect(
        UpdateService.selectBestRelease(releases, channel: UpdateChannel.beta)
            ?.tagName,
        'v0.6.0-beta.1',
      );
    });

    test('expanded_assets HTML 解析优先选择 arm64 APK', () {
      const sampleHtml = '''
        <a href="/Starlevin/LingQian-Android/releases/download/v0.5.1/LingQian-v0.5.1-armeabi-v7a-release.apk">v7a</a>
        <a href="/Starlevin/LingQian-Android/releases/download/v0.5.1/LingQian-v0.5.1-arm64-v8a-release.apk">arm64</a>
        <a href="/Starlevin/LingQian-Android/releases/download/v0.5.1/LingQian-v0.5.1-x86_64-release.apk">x64</a>
      ''';
      final picked = UpdateService.parseExpandedAssetsHtml(
        sampleHtml,
        'Starlevin',
        'LingQian-Android',
      );
      expect(picked, isNotNull);
      expect(
        picked!.$1,
        'https://github.com/Starlevin/LingQian-Android/releases/download/v0.5.1/LingQian-v0.5.1-arm64-v8a-release.apk',
      );
      expect(picked.$2, 'LingQian-v0.5.1-arm64-v8a-release.apk');
      expect(
        UpdateService.parseExpandedAssetsHtml('<div>no apk</div>', 'Starlevin', 'LingQian-Android'),
        isNull,
      );
    });
  });

  group('LingQianController.saveManualAccount', () {
    test('新增和更新 NewAPI 账号并校验非法域名', () async {
      final vault = InMemoryVaultRepository();
      final ctrl = LingQianController(vault: vault);

      await expectLater(
        () => ctrl.saveManualAccount(
          provider: 'newapi',
          name: '测试站',
          host: 'http://insecure.example.com',
          token: 'session=abc',
        ),
        throwsException,
      );

      await ctrl.saveManualAccount(
        provider: 'newapi',
        name: 'AnyRouter',
        host: 'https://anyrouter.top/',
        token: 'session=abc',
        extraValue: '12345',
      );
      expect(ctrl.accounts.length, 1);
      expect(ctrl.accounts.first.host, 'anyrouter.top');
      expect(ctrl.accounts.first.extraString('apiUser'), '12345');

      final existing = ctrl.accounts.first;
      await ctrl.saveManualAccount(
        existing: existing,
        provider: 'newapi',
        name: 'AnyRouter 主号',
        host: 'anyrouter.top',
        token: 'session=updated',
        extraValue: '67890',
      );
      expect(ctrl.accounts.length, 1);
      expect(ctrl.accounts.first.token, 'session=updated');
      expect(ctrl.accounts.first.extraString('apiUser'), '67890');
    });
  });
}
