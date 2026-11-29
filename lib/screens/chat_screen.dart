import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/contact_widgets.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.conversation});
  final Conversation conversation;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const _page = 50;
  final _svc = ApiService.instance;
  final _text = TextEditingController();
  late Conversation _conv = widget.conversation;
  List<Message> _msgs = [];
  bool _loading = true, _hasMore = false, _loadingOlder = false, _sending = false;
  String? _error;
  PlatformFile? _file;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    // No realtime endpoint on the backend: poll for new messages/status.
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _merge(List<Message> fresh) {
    final map = {for (final m in _msgs) m.id: m};
    for (final m in fresh) {
      map[m.id] = m;
    }
    _msgs = map.values.toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  Future<List<Message>> _fetchMessages({int limit = 50, DateTime? before}) async {
    final ids = _conv.allIds.isNotEmpty ? _conv.allIds : [_conv.id];
    List<Message> all = [];
    for (final id in ids) {
      try {
        final l = await _svc.messages(id, limit: limit, before: before);
        all.addAll(l);
      } catch (_) {}
    }
    final map = {for (final m in all) m.id: m};
    return map.values.toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final l = await _fetchMessages(limit: _page);
      if (!mounted) return;
      setState(() {
        _msgs = l;
        _hasMore = l.length >= _page;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _poll() async {
    if (_loading || _sending || !mounted) return;
    try {
      final l = await _fetchMessages(limit: _page);
      if (mounted) setState(() => _merge(l));
    } catch (_) {}
  }

  Future<void> _older() async {
    if (_msgs.isEmpty || _loadingOlder) return;
    setState(() => _loadingOlder = true);
    try {
      final l = await _fetchMessages(limit: _page, before: _msgs.first.createdAt);
      if (!mounted) return;
      setState(() {
        _merge(l);
        _hasMore = l.length >= _page;
      });
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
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
    final t = _text.text.trim();
    if ((t.isEmpty && _file == null) || _sending) return;
    setState(() => _sending = true);
    try {
      final m = await _svc.sendMessage(
        conversationId: _conv.id,
        text: t.isEmpty ? null : t,
        filePath: _file?.path,
        fileName: _file?.name,
      );
      _text.clear();
      _file = null;
      if (m != null) {
        _merge([m]);
      } else {
        await _poll();
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _contactInfo() async {
    final u = await showConversationContactSheet(context, _conv);
    if (u != null && mounted) setState(() => _conv = u);
  }

  Future<void> _addContact() async {
    final u = await saveConversationContact(context, _conv);
    if (u != null && mounted) setState(() => _conv = u);
  }

  Future<void> _toggleStatus() async {
    final next = _conv.isOpen ? 'closed' : 'open';
    try {
      await _svc.setConversationStatus(_conv.id, next);
      if (mounted) {
        setState(() => _conv = _conv.copyWith(status: next));
        toast(context,
            next == 'closed' ? 'Conversation closed' : 'Conversation reopened');
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: _contactInfo,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
            child: Row(children: [
              Avatar(_conv.title, radius: 19),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _conv.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.h3(color: AppColors.textDark),
                    ),
                    if (_conv.subtitle != null)
                      Text(
                        _conv.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.caption(color: AppColors.textMuted),
                      ),
                  ],
                ),
              ),
            ]),
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (_) => _toggleStatus(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'toggle',
                child: Row(
                  children: [
                    Icon(
                      _conv.isOpen ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
                      size: 18,
                      color: AppColors.textDark,
                    ),
                    const SizedBox(width: 10),
                    Text(_conv.isOpen ? 'Close conversation' : 'Reopen conversation'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(children: [
        if (!_conv.isOpen)
          Container(
            width: double.infinity,
            color: AppColors.surfaceVariant,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock_rounded, size: 14, color: AppColors.textMuted),
                const SizedBox(width: 6),
                Text(
                  'Conversation closed',
                  style: AppFonts.caption(color: AppColors.textMuted).copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        if (_conv.saved == null && _conv.contact?.phoneNumber != null)
          NotInContactsBar(phone: _conv.contact!.phoneNumber!, onAdd: _addContact),
        Expanded(child: _body()),
        _composer(),
      ]),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorState(_error!, onRetry: _load);
    if (_msgs.isEmpty) {
      return const EmptyState('No messages yet.', icon: Icons.chat_bubble_outline_rounded);
    }
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      itemCount: _msgs.length + (_hasMore ? 1 : 0),
      itemBuilder: (_, i) {
        if (i == _msgs.length) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: TextButton.icon(
                onPressed: _loadingOlder ? null : _older,
                icon: const Icon(Icons.history_rounded, size: 16),
                label: _loadingOlder
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Load older messages'),
              ),
            ),
          );
        }
        return _Bubble(_msgs[_msgs.length - 1 - i]);
      },
    );
  }

  Widget _composer() {
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_file != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 8, bottom: 8),
                child: Chip(
                  avatar: const Icon(Icons.attach_file_rounded, size: 16, color: AppColors.green800),
                  label: Text(_file!.name, overflow: TextOverflow.ellipsis, style: AppFonts.caption(color: AppColors.textDark)),
                  deleteIcon: const Icon(Icons.close_rounded, size: 16),
                  onDeleted: () => setState(() => _file = null),
                  backgroundColor: AppColors.green100,
                  side: BorderSide.none,
                ),
              ),
            ),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            IconButton(
              onPressed: _sending ? null : _pick,
              icon: const Icon(Icons.attach_file_rounded, color: AppColors.textMuted),
              tooltip: 'Attach file',
            ),
            Expanded(
              child: TextField(
                controller: _text,
                minLines: 1,
                maxLines: 5,
                maxLength: 4096,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Type a message...',
                  counterText: '',
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _sending ? AppColors.green600 : AppColors.green800,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.green800.withValues(alpha: 0.2),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: _sending
                  ? const Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      ),
                    )
                  : IconButton(
                      onPressed: _send,
                      icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                      tooltip: 'Send',
                    ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.m);
  final Message m;

  @override
  Widget build(BuildContext context) {
    final out = m.isOut;
    final fg = out ? Colors.white : AppColors.textDark;
    final sub = out ? Colors.white.withValues(alpha: 0.75) : AppColors.textLight;
    const r = Radius.circular(16);
    final hasText = (m.text ?? '').trim().isNotEmpty;
    final maxW = (MediaQuery.of(context).size.width * 0.78).clamp(240.0, 520.0);

    IconData? tick;
    Color tickColor = sub;
    if (out) {
      switch (m.status) {
        case 'failed':
          tick = Icons.error_outline_rounded;
          tickColor = Colors.red.shade200;
        case 'delivered':
          tick = Icons.done_all_rounded;
        case 'read':
          tick = Icons.done_all_rounded;
          tickColor = AppColors.lime;
        default:
          tick = Icons.check_rounded;
      }
    }

    return Align(
      alignment: out ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxW),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: out ? AppColors.green800 : AppColors.surface,
          border: out ? null : Border.all(color: AppColors.border, width: 1),
          borderRadius: BorderRadius.only(
            topLeft: r,
            topRight: r,
            bottomLeft: Radius.circular(out ? 16 : 4),
            bottomRight: Radius.circular(out ? 4 : 16),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (m.isMedia)
              Container(
                padding: const EdgeInsets.all(8),
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  color: out ? Colors.white.withValues(alpha: 0.12) : AppColors.card,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.attach_file_rounded, size: 16, color: fg),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        out ? m.type : '${m.type} (media not available in app)',
                        style: TextStyle(color: fg, fontStyle: FontStyle.italic, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            if (hasText)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  m.text!,
                  style: AppFonts.body(color: fg).copyWith(fontSize: 14.5, height: 1.35),
                ),
              ),
            if (m.status == 'failed' && m.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  m.error!,
                  style: TextStyle(color: Colors.red.shade200, fontSize: 11),
                ),
              ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  DateFormat.jm().format(m.createdAt),
                  style: TextStyle(color: sub, fontSize: 11),
                ),
                if (tick != null) ...[
                  const SizedBox(width: 4),
                  Icon(tick, size: 14, color: tickColor),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
