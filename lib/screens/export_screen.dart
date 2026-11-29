import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Admin only. Downloads a CSV (raw bytes, not JSON) and hands it to the
/// system share sheet (save to Files / Drive, email, ...).
class ExportScreen extends StatefulWidget {
  const ExportScreen({super.key});
  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  static const _types = [
    ('all', 'Everything (all datasets)'),
    ('users', 'Staff accounts'),
    ('contacts', 'WhatsApp customer contacts'),
    ('saved-contacts', 'Saved contacts'),
    ('conversations', 'Conversations'),
    ('messages', 'Messages'),
  ];

  final _svc = ApiService.instance;
  String _type = 'all';
  String? _staffId; // null = whole team
  List<AppUser> _staff = [];
  bool _loadingStaff = true, _busy = false;

  @override
  void initState() {
    super.initState();
    _loadStaff();
  }

  Future<void> _loadStaff() async {
    try {
      final all = <AppUser>[];
      String? cursor;
      for (var i = 0; i < 50; i++) {
        final p = await _svc.usersPage(after: cursor, limit: 100);
        all.addAll(p.items);
        cursor = p.nextCursor;
        if (cursor == null) break;
      }
      if (mounted) setState(() => _staff = all);
    } catch (_) {
      // Whole-team export still works without the staff list.
    } finally {
      if (mounted) setState(() => _loadingStaff = false);
    }
  }

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final bytes = await _svc.exportCsv(type: _type, userId: _staffId);
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(RegExp(r'[:.]'), '-')
          .substring(0, 19);
      final file = File('${dir.path}/whatsapp-$_type-$stamp.csv');
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/csv')],
        subject: 'WhatsApp export ($_type)',
      );
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (_) {
      if (mounted) toast(context, 'Could not save the export, try again', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 6),
        child: Text(
          t,
          style: AppFonts.style(
              fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textMuted),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Export Data', style: AppFonts.h1())),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.shield_outlined, color: AppColors.warning, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Exports contain customer phone numbers and message text, even for staff '
                      'who cannot see numbers. Share and store the file carefully.',
                      style: AppFonts.body(color: AppColors.textDark).copyWith(fontSize: 13),
                    ),
                  ),
                ]),
              ),
              _label('Data'),
              DropdownButtonFormField<String>(
                initialValue: _type,
                isExpanded: true,
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.table_chart_outlined, size: 20)),
                items: [
                  for (final t in _types)
                    DropdownMenuItem(value: t.$1, child: Text(t.$2)),
                ],
                onChanged: (v) => setState(() => _type = v ?? 'all'),
              ),
              _label('Scope'),
              DropdownButtonFormField<String?>(
                initialValue: _staffId,
                isExpanded: true,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.group_outlined, size: 20),
                  hintText: _loadingStaff ? 'Loading staff...' : null,
                ),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Whole team')),
                  for (final u in _staff)
                    DropdownMenuItem<String?>(
                        value: u.id, child: Text(u.name, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _staffId = v),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  _staffId == null
                      ? 'Your account, your staff and the team\'s WhatsApp records.'
                      : 'That staff member\'s account and saved contacts plus the shared team inbox '
                          '(messages are not attributed to individual staff).',
                  style: AppFonts.caption(color: AppColors.textMuted),
                ),
              ),
              const SizedBox(height: 32),
              PrimaryButton(
                label: 'Download CSV',
                icon: Icons.download_rounded,
                loading: _busy,
                onPressed: _download,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
