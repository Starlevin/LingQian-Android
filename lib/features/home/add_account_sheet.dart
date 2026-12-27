import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/design_tokens.dart';
import '../../data/models/provider_catalog.dart';
import '../../data/models/sign_account.dart';
import '../../state/lingqian_controller.dart';

/// 弹出全部 AI 签到平台选择抽屉（严格遵循商业化单色极简设计）。
Future<void> showAddPlatformSheet(
  BuildContext context, {
  required LingQianController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final p = Palette.of(ctx);
      final oauthList = ProviderCatalog.all
          .where((e) => e.authMode == ProviderAuthMode.oauth)
          .toList();
      final manualList = ProviderCatalog.all
          .where((e) => e.authMode == ProviderAuthMode.manual)
          .toList();

      return DraggableScrollableSheet(
        initialChildSize: 0.76,
        minChildSize: 0.48,
        maxChildSize: 0.92,
        expand: false,
        builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: p.divider,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '添加平台账号',
                            style: AppType.cardTitle.copyWith(
                              fontSize: 17.5,
                              color: p.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '凭据仅在本机 Keystore AES-GCM 加密保存',
                            style: AppType.caption.copyWith(
                              color: p.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: Icon(Icons.close_rounded, color: p.textSecondary),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: p.divider),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  children: [
                    _GroupHeader(title: '浏览器一键授权', color: p.textTertiary),
                    const SizedBox(height: 8),
                    _GroupedPlatformCard(
                      specs: oauthList,
                      disabledWhenAuthActive: controller.activeAuthSession != null,
                      actionLabel: '授权',
                      onTap: (spec) {
                        Navigator.of(ctx).pop();
                        controller.startLogin(spec.id);
                      },
                      onManualTap: (spec) {
                        Navigator.of(ctx).pop();
                        showCredentialDialog(
                          context,
                          controller: controller,
                          spec: spec,
                        );
                      },
                    ),
                    const SizedBox(height: 18),
                    _GroupHeader(
                      title: '凭据录入（Token / Cookie）',
                      color: p.textTertiary,
                    ),
                    const SizedBox(height: 8),
                    _GroupedPlatformCard(
                      specs: manualList,
                      disabledWhenAuthActive: false,
                      actionLabel: '录入',
                      onTap: (spec) {
                        Navigator.of(ctx).pop();
                        showCredentialDialog(
                          context,
                          controller: controller,
                          spec: spec,
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// 新增或更新指定平台的凭据录入弹窗。
Future<void> showCredentialDialog(
  BuildContext context, {
  required LingQianController controller,
  required ProviderSpec spec,
  SignAccount? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _CredentialDialog(
      controller: controller,
      spec: spec,
      existing: existing,
    ),
  );
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.title, required this.color});

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: AppType.caption.copyWith(
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _GroupedPlatformCard extends StatelessWidget {
  const _GroupedPlatformCard({
    required this.specs,
    required this.disabledWhenAuthActive,
    required this.actionLabel,
    required this.onTap,
    this.onManualTap,
  });

  final List<ProviderSpec> specs;
  final bool disabledWhenAuthActive;
  final String actionLabel;
  final ValueChanged<ProviderSpec> onTap;
  final ValueChanged<ProviderSpec>? onManualTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surfaceAlt.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.divider.withValues(alpha: 0.7), width: 0.8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            for (var i = 0; i < specs.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: 58,
                  endIndent: 14,
                  color: p.divider,
                ),
              _PlatformRow(
                spec: specs[i],
                disabled: disabledWhenAuthActive,
                actionLabel: actionLabel,
                onTap: () => onTap(specs[i]),
                onManualTap: specs[i].allowManualFallback && onManualTap != null
                    ? () => onManualTap!(specs[i])
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlatformRow extends StatelessWidget {
  const _PlatformRow({
    required this.spec,
    required this.disabled,
    required this.actionLabel,
    required this.onTap,
    this.onManualTap,
  });

  final ProviderSpec spec;
  final bool disabled;
  final String actionLabel;
  final VoidCallback onTap;
  final VoidCallback? onManualTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Opacity(
      opacity: disabled ? 0.5 : 1.0,
      child: InkWell(
        onTap: disabled
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: p.divider.withValues(alpha: 0.8)),
                ),
                alignment: Alignment.center,
                child: Text(
                  spec.shortName.characters.first,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      spec.title,
                      style: AppType.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      spec.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(color: p.textSecondary),
                    ),
                  ],
                ),
              ),
              if (onManualTap != null)
                IconButton(
                  tooltip: '手动粘贴凭据',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.key_rounded,
                    size: 17,
                    color: p.textTertiary,
                  ),
                  onPressed: onManualTap,
                ),
              Text(
                actionLabel,
                style: AppType.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  color: p.brand,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: p.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CredentialDialog extends StatefulWidget {
  const _CredentialDialog({
    required this.controller,
    required this.spec,
    this.existing,
  });

  final LingQianController controller;
  final ProviderSpec spec;
  final SignAccount? existing;

  @override
  State<_CredentialDialog> createState() => _CredentialDialogState();
}

class _CredentialDialogState extends State<_CredentialDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _hostCtrl;
  late final TextEditingController _tokenCtrl;
  late final TextEditingController _refreshCtrl;
  late final TextEditingController _extraCtrl;

  bool _obscureToken = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _hostCtrl = TextEditingController(
      text: (ex?.host.isNotEmpty == true ? ex!.host : widget.spec.defaultHost),
    );
    _tokenCtrl = TextEditingController(text: ex?.token ?? '');
    _refreshCtrl = TextEditingController(text: ex?.refreshToken ?? '');

    var initialExtra = '';
    if (ex != null) {
      initialExtra = switch (widget.spec.id) {
        'trae-cn' => ex.extraString('deviceId'),
        'xiaohuanxiong' => ex.extraString('orgCode'),
        'newapi' => ex.extraString('apiUser'),
        _ => '',
      };
    }
    _extraCtrl = TextEditingController(text: initialExtra);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _hostCtrl.dispose();
    _tokenCtrl.dispose();
    _refreshCtrl.dispose();
    _extraCtrl.dispose();
    super.dispose();
  }

  Future<void> _pasteInto(TextEditingController target) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) {
      setState(() {
        target.text = text;
        _error = null;
      });
    }
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.saveManualAccount(
        existing: widget.existing,
        provider: widget.spec.id,
        name: _nameCtrl.text,
        host: _hostCtrl.text,
        token: _tokenCtrl.text,
        refreshToken: _refreshCtrl.text,
        extraValue: _extraCtrl.text,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final spec = widget.spec;
    final isEdit = widget.existing != null;

    return AlertDialog(
      title: Text(
        isEdit ? '更新 ${spec.shortName} 凭据' : '添加 ${spec.title}',
        style: AppType.cardTitle,
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (spec.guideText.isNotEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: p.brandSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    spec.guideText,
                    style: AppType.caption.copyWith(color: p.textSecondary),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: '账号备注（可选）',
                  hintText: '例如：主号 / 小号',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  isDense: true,
                ),
              ),
              if (spec.needsHost) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _hostCtrl,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: '站点域名（HTTPS）',
                    hintText: 'https://anyrouter.top',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    isDense: true,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _tokenCtrl,
                obscureText: _obscureToken,
                maxLines: _obscureToken ? 1 : 3,
                minLines: 1,
                decoration: InputDecoration(
                  labelText: spec.tokenLabel,
                  hintText: spec.tokenHint,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  isDense: true,
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: _obscureToken ? '显示' : '隐藏',
                        icon: Icon(
                          _obscureToken
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                        ),
                        onPressed: () =>
                            setState(() => _obscureToken = !_obscureToken),
                      ),
                      IconButton(
                        tooltip: '粘贴',
                        icon: const Icon(Icons.content_paste_rounded, size: 18),
                        onPressed: () => _pasteInto(_tokenCtrl),
                      ),
                    ],
                  ),
                ),
              ),
              if (spec.supportsRefreshToken) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _refreshCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: spec.refreshTokenLabel,
                    hintText: spec.refreshTokenHint,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    isDense: true,
                    suffixIcon: IconButton(
                      tooltip: '粘贴',
                      icon: const Icon(Icons.content_paste_rounded, size: 18),
                      onPressed: () => _pasteInto(_refreshCtrl),
                    ),
                  ),
                ),
              ],
              if (spec.extraFieldLabel != null) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _extraCtrl,
                  decoration: InputDecoration(
                    labelText: spec.extraFieldLabel,
                    hintText: spec.extraFieldHint,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    isDense: true,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: AppType.caption.copyWith(color: AppColors.danger),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text('取消', style: TextStyle(color: p.textSecondary)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: p.brand,
            foregroundColor: p.onBrand,
          ),
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? '保存中…' : '加密保存'),
        ),
      ],
    );
  }
}
