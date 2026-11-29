import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/contact_utils.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../widgets/common.dart';
import '../widgets/receipt_picker.dart';

/// New message / bulk send.
/// - [conversationIds] set: send to those conversations (works for staff without phone access).
/// - otherwise: send to phone numbers (admin/superadmin/staff with phone visibility).
class ComposeScreen extends StatefulWidget {
  const ComposeScreen({super.key, this.conversationIds = const [], this.initialNumber});
  final List<String> conversationIds;
  final String? initialNumber;
  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  final _svc = ApiService.instance;
  final _numbers = TextEditingController();
  final _text = TextEditingController();
  final _url = TextEditingController();
  PlatformFile? _file;
  bool _useUrl = false, _sending = false;
  String _mediaType = 'image';
  List<AppUser> _teams = [];
  String? _team;

  bool get _byNumbers => widget.conversationIds.isEmpty;

  @override
  void initState() {
    super.initState();
    _numbers.text = widget.initialNumber ?? '';
    final auth = context.read<AuthProvider>();
    if (auth.isSuper && _byNumbers) _loadTeams();
  }

  @override
  void dispose() {
    _numbers.dispose();
    _text.dispose();
    _url.dispose();
    super.dispose();
  }

  /// Numbers may be separated by commas, semicolons or new lines, so spaces
  /// inside a number ("+91 98765 43210") are fine. 10-digit numbers get +91.
  List<String> _parseNumbers() {
    final out = <String>{};
    for (final part in _numbers.text.split(RegExp(r'[,;\n]+'))) {
      final t = part.trim();
      if (t.isEmpty) continue;
      final n = PhoneUtils.normalize(t) ?? t.replaceAll(RegExp(r'\D'), '');
      if (n.isNotEmpty) out.add(n);
    }
    return out.toList();
  }

  Future<void> _pickContacts() async {
    final r = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(
        builder: (_) => RecipientPickerScreen(initial: _parseNumbers().toSet()),
      ),
    );
    if (r != null && mounted) setState(() => _numbers.text = r.join(', '));
  }

  Future<void> _loadTeams() async {
    try {
      final u = await _svc.users();
      if (mounted) setState(() => _teams = u.where((e) => e.role == 'admin').toList());
    } catch (_) {}
  }

  Future<void> _pick() async {
    final r = await FilePicker.platform.pickFiles();
    final f = r?.files.single;
    if (f == null || f.path == null) return;
    final err = validateAttachment(f);
    if (err != null) {
      if (mounted) toast(context, err, error: true);
      return;
    }
    setState(() => _file = f);
  }

  Future<void> _send() async {
    final auth = context.read<AuthProvider>();
    List<String>? recipients;
    if (_byNumbers) {
      recipients = _parseNumbers();
      if (recipients.isEmpty) { toast(context, 'Enter at least one number', error: true); return; }
      if (recipients.length > 100) { toast(context, 'Maximum 100 recipients', error: true); return; }
      if (recipients.any((p) => !RegExp(r'^\d{6,20}$').hasMatch(p))) {
        toast(context,
            'Numbers need 6-20 digits with country code, no + or spaces',
            error: true); return;
      }
      if (auth.isSuper && _team == null) {
        toast(context, 'Select the team to send from', error: true); return;
      }
    } else if (widget.conversationIds.length > 100) {
      toast(context, 'Maximum 100 conversations', error: true); return;
    }

    final text = _text.text.trim();
    final url = _url.text.trim();
    final hasFile = !_useUrl && _file != null;
    final hasUrl = _useUrl && url.isNotEmpty;
    if (text.isEmpty && !hasFile && !hasUrl) {
      toast(context, 'Write a message or attach media', error: true); return;
    }
    if (hasUrl && !url.startsWith('https://')) {
      toast(context, 'Media URL must start with https://', error: true); return;
    }

    setState(() => _sending = true);
    try {
      final r = await _svc.sendBulk(
        recipients: recipients,
        conversationIds: _byNumbers ? null : widget.conversationIds,
        text: text.isEmpty ? null : text,
        userId: _byNumbers && auth.isSuper ? _team : null,
        filePath: hasFile ? _file!.path : null,
        fileName: hasFile ? _file!.name : null,
        mediaType: hasUrl ? _mediaType : null,
        mediaUrl: hasUrl ? url : null,
      );
      if (!mounted) return;
      await _showResult(r);
      if (mounted && r.failed == 0) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _showResult(BulkResult r) => showDialog(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(r.failed == 0 ? 'Sent' : 'Partially sent', style: AppFonts.h2()),
      content: SingleChildScrollView(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${r.sent} sent, ${r.failed} failed', style: AppFonts.bodyMedium()),
              ...r.results.where((e) => !e.success).map((e) => Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('• ${_byNumbers ? e.target : 'A conversation'}: ${e.error ?? 'Failed'}',
                    style: AppFonts.body(color: AppColors.danger)),
              )),
              const SizedBox(height: 12),
              Text(
                  '"Sent" means WhatsApp accepted it, not that it was delivered.',
                  style: AppFonts.caption(color: AppColors.textMuted)),
            ]),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        )
      ],
    ),
  );

  Widget _sectionLabel(String title) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 6),
    child: Text(
      title,
      style: AppFonts.style(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textMuted,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final blocked = _byNumbers && !auth.canSeePhones;
    return Scaffold(
      appBar: AppBar(
        title: Text(_byNumbers
            ? 'New Message'
            : 'Message ${widget.conversationIds.length} Chats'),
      ),
      body: blocked
          ? const EmptyState(
          'You can\'t send by phone number.\nSelect conversations in the Inbox to message them.',
          icon: Icons.lock_outline_rounded)
          : Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              if (_byNumbers) ...[
                if (auth.isSuper) ...[
                  _sectionLabel('Send From Team (Admin)'),
                  DropdownButtonFormField<String>(
                    initialValue: _team,
                    decoration: const InputDecoration(
                      hintText: 'Select team',
                      prefixIcon: Icon(Icons.group_outlined, size: 20),
                    ),
                    items: [
                      for (final t in _teams)
                        DropdownMenuItem(value: t.id, child: Text(t.name)),
                    ],
                    onChanged: (v) => setState(() => _team = v),
                  ),
                ],
                _sectionLabel('Recipient Phone Numbers'),
                TextField(
                  controller: _numbers,
                  minLines: 2,
                  maxLines: 4,
                  keyboardType: TextInputType.multiline,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Numbers with country code (max 100)\nSeparate with commas or new lines',
                    prefixIcon: Icon(Icons.phone_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _pickContacts,
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: Text('Pick from contacts (${_parseNumbers().length} selected)'),
                ),
              ] else
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.green100,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.green200),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.chat_bubble_outline_rounded,
                          color: AppColors.green800, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Sending to ${widget.conversationIds.length} selected conversation(s)',
                          style: AppFonts.bodyMedium(color: AppColors.green900),
                        ),
                      ),
                    ],
                  ),
                ),
              _sectionLabel('Message Content'),
              TextField(
                controller: _text,
                minLines: 4,
                maxLines: 8,
                maxLength: 4096,
                decoration: const InputDecoration(
                  hintText: 'Type your message or caption here...',
                  counterText: '',
                ),
              ),
              _sectionLabel('Attachment (Optional)'),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('Upload File'),
                    selected: !_useUrl,
                    selectedColor: AppColors.green200,
                    onSelected: (_) => setState(() => _useUrl = false),
                  ),
                  const SizedBox(width: 10),
                  ChoiceChip(
                    label: const Text('Media URL'),
                    selected: _useUrl,
                    selectedColor: AppColors.green200,
                    onSelected: (_) => setState(() => _useUrl = true),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (!_useUrl)
                _file == null
                    ? OutlinedButton.icon(
                  onPressed: _pick,
                  icon: const Icon(Icons.attach_file_rounded, size: 18),
                  label: const Text('Attach File (Images max 5MB, files max 16MB)'),
                )
                    : Chip(
                  avatar: const Icon(Icons.attach_file_rounded, size: 16, color: AppColors.green800),
                  label: Text(_file!.name, overflow: TextOverflow.ellipsis, style: AppFonts.body()),
                  deleteIcon: const Icon(Icons.close_rounded, size: 16),
                  onDeleted: () => setState(() => _file = null),
                  backgroundColor: AppColors.green100,
                  side: BorderSide.none,
                )
              else ...[
                DropdownButtonFormField<String>(
                  initialValue: _mediaType,
                  decoration: const InputDecoration(
                    hintText: 'Media Type',
                    prefixIcon: Icon(Icons.category_outlined, size: 20),
                  ),
                  items: [
                    for (final t in ['image', 'video', 'audio', 'document'])
                      DropdownMenuItem<String>(value: t, child: Text(t.toUpperCase())),
                  ],
                  onChanged: (v) => setState(() => _mediaType = v ?? 'image'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    hintText: 'https://... (publicly reachable URL)',
                    prefixIcon: Icon(Icons.link_rounded, size: 20),
                  ),
                ),
              ],
              const SizedBox(height: 32),
              PrimaryButton(
                label: 'Send Message',
                icon: Icons.send_rounded,
                loading: _sending,
                onPressed: _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}