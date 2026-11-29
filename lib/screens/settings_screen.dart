import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../widgets/common.dart';
import 'config_form_screen.dart';
import 'export_screen.dart';

/// Admin: view / create / edit / deactivate the team's WhatsApp config and
/// open CSV export. Staff: read-only status of the team's config.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _svc = ApiService.instance;
  WaConfig? _cfg;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final c = await _svc.whatsappConfigs();
      if (mounted) {
        setState(() {
          _cfg = c.isEmpty ? null : c.first;
          _loading = false;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          if (!silent || _cfg == null) _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _edit() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => ConfigFormScreen(existing: _cfg)),
    );
    if (changed == true) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthProvider>();
    final cfg = _cfg;
    return Scaffold(
      appBar: AppBar(title: Text('WhatsApp Settings', style: AppFonts.h1())),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ErrorState(_error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: () => _load(silent: true),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 540),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                        children: [
                          if (cfg == null)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 40),
                              child: EmptyState(
                                me.isAdmin
                                    ? 'WhatsApp is not configured yet.'
                                    : 'WhatsApp is not configured yet.\nAsk your team admin to set it up.',
                                icon: Icons.settings_outlined,
                              ),
                            )
                          else ...[
                            if (!cfg.isActive)
                              Container(
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.warning.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(children: [
                                  const Icon(Icons.warning_amber_rounded,
                                      color: AppColors.warning, size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'The integration is inactive. Sending and receiving are paused.',
                                      style: AppFonts.body(color: AppColors.textDark),
                                    ),
                                  ),
                                ]),
                              ),
                            ConfigCard(cfg),
                          ],
                          const SizedBox(height: 20),
                          if (me.isAdmin) ...[
                            PrimaryButton(
                              label: cfg == null ? 'Set Up WhatsApp' : 'Edit Configuration',
                              icon: Icons.edit_rounded,
                              onPressed: _edit,
                            ),
                            const SizedBox(height: 16),
                            Card(
                              child: ListTile(
                                contentPadding:
                                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                leading: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.card,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(Icons.download_rounded,
                                      color: AppColors.green800, size: 20),
                                ),
                                title: Text('Export data (CSV)', style: AppFonts.bodyMedium()),
                                subtitle: Text('Team or staff reports',
                                    style: AppFonts.caption(color: AppColors.textMuted)),
                                trailing: const Icon(Icons.chevron_right_rounded),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const ExportScreen()),
                                ),
                              ),
                            ),
                          ] else
                            Text(
                              'Only your team admin can change these settings.',
                              textAlign: TextAlign.center,
                              style: AppFonts.sub(color: AppColors.textMuted),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
    );
  }
}

class ConfigCard extends StatelessWidget {
  const ConfigCard(this.c, {super.key, this.bare = false});
  final WaConfig c;
  final bool bare;

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 140,
            child: Text(k, style: AppFonts.sub(color: AppColors.textMuted)),
          ),
          Expanded(
            child: Text(
              v.isEmpty ? '-' : v,
              style: AppFonts.bodyMedium(color: AppColors.textDark),
            ),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 6, children: [
        Pill(
          c.isActive ? 'Active' : 'Inactive',
          color: c.isActive ? AppColors.success : AppColors.danger,
          bg: c.isActive ? AppColors.green100 : AppColors.danger.withValues(alpha: 0.1),
        ),
        Pill(
          c.credentialsConfigured ? 'Credentials saved' : 'No credentials',
          color: c.credentialsConfigured ? AppColors.green800 : AppColors.warning,
          bg: c.credentialsConfigured
              ? AppColors.green200
              : AppColors.warning.withValues(alpha: 0.1),
        ),
      ]),
      const SizedBox(height: 12),
      _row('Phone Number ID', c.phoneNumberId),
      _row('Business Account', c.businessAccountId),
      _row('App ID', c.appId),
      _row('Graph API', c.graphApiVersion),
      if (c.updatedAt != null)
        _row('Updated', DateFormat('d MMM y, h:mm a').format(c.updatedAt!)),
    ]);
    return bare ? body : Card(child: Padding(padding: const EdgeInsets.all(18), child: body));
  }
}
