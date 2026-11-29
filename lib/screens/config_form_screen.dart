import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/app_config.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../widgets/common.dart';

class ConfigFormScreen extends StatefulWidget {
  const ConfigFormScreen({super.key, this.existing, this.ownerId, this.ownerName});
  final WaConfig? existing;
  final String? ownerId; // superadmin: team being configured
  final String? ownerName;
  @override
  State<ConfigFormScreen> createState() => _ConfigFormScreenState();
}

class _ConfigFormScreenState extends State<ConfigFormScreen> {
  final _form = GlobalKey<FormState>();
  final _svc = ApiService.instance;
  late final _appId = TextEditingController(text: widget.existing?.appId);
  late final _bizId = TextEditingController(text: widget.existing?.businessAccountId);
  late final _phoneId = TextEditingController(text: widget.existing?.phoneNumberId);
  late final _graph =
      TextEditingController(text: widget.existing?.graphApiVersion ?? 'v23.0');
  final _secret = TextEditingController();
  final _token = TextEditingController();
  final _verify = TextEditingController();
  late bool _active = widget.existing?.isActive ?? true;
  bool _busy = false;

  bool get _hasSaved => widget.existing?.credentialsConfigured == true;
  String get _webhook => '${AppConfig.apiBaseUrl}/webhook/whatsapp';

  @override
  void dispose() {
    for (final c in [_appId, _bizId, _phoneId, _graph, _secret, _token, _verify]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _req(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;
  String? _secretReq(String? v) => _hasSaved ? null : _req(v);
  String? _graphV(String? v) =>
      RegExp(r'^v?\d+\.\d+$').hasMatch((v ?? '').trim())
          ? null
          : 'Use a version like v23.0';

  Map<String, dynamic> get _targetUser {
    final auth = context.read<AuthProvider>();
    return auth.isSuper && widget.ownerId != null ? {'userId': widget.ownerId} : {};
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await _svc.saveWhatsAppConfig({
        'appId': _appId.text.trim(),
        'businessAccountId': _bizId.text.trim(),
        'phoneNumberId': _phoneId.text.trim(),
        'graphApiVersion': _graph.text.trim(),
        'isActive': _active,
        if (_secret.text.isNotEmpty) 'appSecret': _secret.text.trim(),
        if (_token.text.isNotEmpty) 'accessToken': _token.text.trim(),
        if (_verify.text.isNotEmpty) 'verifyToken': _verify.text.trim(),
        ..._targetUser,
      });
      if (mounted) {
        toast(context, 'Configuration saved');
        Navigator.pop(context, true);
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deactivate() async {
    if (!await confirm(context, 'Deactivate integration?',
        'Sending and receiving stops until it is reactivated. Settings are kept.',
        action: 'Deactivate')) {
      return;
    }
    setState(() => _busy = true);
    try {
      await _svc.deactivateWhatsAppConfig(userId: _targetUser['userId'] as String?);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String label, String hint, TextEditingController c,
          {String? Function(String?)? v, bool secret = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppFonts.style(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textMuted),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: c,
              obscureText: secret,
              autocorrect: false,
              enableSuggestions: !secret,
              decoration: InputDecoration(
                hintText: secret && _hasSaved ? '$hint (leave blank to keep saved)' : hint,
              ),
              validator: v ?? _req,
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.ownerName != null
              ? 'WhatsApp • ${widget.ownerName}'
              : 'WhatsApp Configuration',
          style: AppFonts.h1(),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: AppColors.green100,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.green200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Webhook Callback URL (set in Meta Developer Portal, subscribe to "messages")',
                        style: AppFonts.caption(color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 6),
                      Row(children: [
                        Expanded(
                          child: SelectableText(
                            _webhook,
                            style: AppFonts.bodyMedium(color: AppColors.green900).copyWith(fontSize: 13),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy_rounded, size: 18, color: AppColors.green800),
                          tooltip: 'Copy URL',
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _webhook));
                            toast(context, 'URL copied to clipboard');
                          },
                        ),
                      ]),
                      const SizedBox(height: 4),
                      Text(
                        'Use the same verify token you enter below.',
                        style: AppFonts.caption(color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                _field('Meta App ID', 'Enter Meta App ID', _appId),
                _field('App Secret', 'Enter App Secret', _secret, v: _secretReq, secret: true),
                _field('Access Token', 'Enter Access Token', _token, v: _secretReq, secret: true),
                _field('Webhook Verify Token', 'Enter Verify Token', _verify, v: _secretReq, secret: true),
                _field('Business Account ID', 'Enter WhatsApp Business Account ID', _bizId),
                _field('Phone Number ID', 'Enter WhatsApp Phone Number ID', _phoneId),
                _field('Graph API Version', 'e.g. v23.0', _graph, v: _graphV),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Integration Active', style: AppFonts.bodyMedium()),
                  subtitle: Text('Enable messaging via this configuration', style: AppFonts.caption()),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
                const SizedBox(height: 24),
                PrimaryButton(
                  label: 'Save Configuration',
                  icon: Icons.check_rounded,
                  loading: _busy,
                  onPressed: _save,
                ),
                if (widget.existing != null && widget.existing!.isActive) ...[
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _busy ? null : _deactivate,
                    child: const Text(
                      'Deactivate Integration',
                      style: TextStyle(color: AppColors.danger),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
