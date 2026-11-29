import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/push_notifications.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../widgets/common.dart';
import 'chat_screen.dart';
import 'compose_screen.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});
  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  static const _maxBulk = 100;
  final _svc = ApiService.instance;
  final _scroll = ScrollController();
  List<Conversation> _items = [], _raw = [];
  Timer? _poll;
  StreamSubscription<Map<String, dynamic>>? _push;
  late bool _lastCanSee;
  String? _cursor, _error, _status = 'open';
  bool _loading = true, _more = false, _selectMode = false;
  final _sel = <String>{};
  final _q = TextEditingController();

  List<Conversation> get _visible {
    final q = _q.text.trim().toLowerCase();
    if (q.isEmpty) return _items;
    final qd = q.replaceAll(RegExp(r'\D'), '');
    return _items
        .where((c) =>
    c.title.toLowerCase().contains(q) ||
        (qd.isNotEmpty && (c.contact?.phoneNumber ?? '').contains(qd)))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300 &&
          _cursor != null &&
          !_more &&
          !_loading) {
        _loadMore();
      }
    });
    _lastCanSee = context.read<AuthProvider>().canSeePhones;
    _load();
    // No realtime endpoint: refresh the head of the list periodically and
    // whenever a push arrives while the app is open.
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _refreshHead());
    _push = PushNotifications.instance.events.listen((_) => _refreshHead());
  }

  /// Merges a fresh first page into what is already loaded (keeps paging).
  Future<void> _refreshHead() async {
    if (!mounted || _loading || _more || _selectMode) return;
    try {
      final p = await _svc.conversations(status: _status);
      if (!mounted) return;
      final map = {for (final c in _raw) c.id: c};
      for (final c in p.items) {
        map[c.id] = c;
      }
      final list = map.values
          .where((c) => _status == null || c.status == _status)
          .toList()
        ..sort((a, b) => (b.lastMessageAt ?? DateTime(0))
            .compareTo(a.lastMessageAt ?? DateTime(0)));
      setState(() {
        _raw = list;
        _items = _groupConversations(list);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _poll?.cancel();
    _push?.cancel();
    _scroll.dispose();
    _q.dispose();
    super.dispose();
  }

  List<Conversation> _groupConversations(List<Conversation> rawItems) {
    final map = <String, List<Conversation>>{};
    for (final c in rawItems) {
      final phone = c.contact?.phoneNumber?.trim();
      final key = (phone != null && phone.isNotEmpty) ? phone : (c.contact?.id ?? c.id);
      map.putIfAbsent(key, () => []).add(c);
    }

    final grouped = <Conversation>[];
    for (final entry in map.entries) {
      final list = entry.value;
      if (list.length == 1) {
        grouped.add(list.first);
      } else {
        list.sort((a, b) => (b.lastMessageAt ?? DateTime(0)).compareTo(a.lastMessageAt ?? DateTime(0)));
        final primary = list.first;
        final allIds = list.map((c) => c.id).toSet().toList();
        final isOpen = list.any((c) => c.isOpen);
        final latestTime = list.map((c) => c.lastMessageAt).whereType<DateTime>().fold<DateTime?>(null, (prev, dt) => prev == null || dt.isAfter(prev) ? dt : prev);

        grouped.add(Conversation(
          id: primary.id,
          status: isOpen ? 'open' : primary.status,
          contact: primary.contact,
          lastMessageAt: latestTime ?? primary.lastMessageAt,
          allIds: allIds,
          saved: list.map((c) => c.saved).firstWhere((s) => s != null, orElse: () => null),
        ));
      }
    }
    grouped.sort((a, b) => (b.lastMessageAt ?? DateTime(0)).compareTo(a.lastMessageAt ?? DateTime(0)));
    return grouped;
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final p = await _svc.conversations(status: _status);
      if (!mounted) return;
      setState(() {
        _raw = p.items;
        _items = _groupConversations(_raw);
        _cursor = p.nextCursor;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (!silent || _items.isEmpty) _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() => _more = true);
    try {
      final p = await _svc.conversations(status: _status, after: _cursor);
      if (!mounted) return;
      setState(() {
        _raw = [..._raw, ...p.items];
        _items = _groupConversations(_raw);
        _cursor = p.nextCursor;
      });
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _more = false);
    }
  }

  void _setFilter(String? s) {
    if (_status == s) return;
    _status = s;
    _exitSelect();
    _load();
  }

  void _exitSelect() => setState(() {
    _sel.clear();
    _selectMode = false;
  });

  Future<void> _open(Conversation c) async {
    if (_selectMode) {
      _toggle(c);
      return;
    }
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => ChatScreen(conversation: c)));
    if (mounted) _load(silent: true);
  }

  void _toggle(Conversation c) {
    if (!_sel.contains(c.id) && _sel.length >= _maxBulk) {
      toast(context, 'Maximum $_maxBulk conversations', error: true);
      return;
    }
    setState(() {
      _selectMode = true;
      if (!_sel.remove(c.id)) _sel.add(c.id);
    });
  }

  void _selectAll() {
    final ids = _visible.map((c) => c.id).toList();
    final allSel = ids.isNotEmpty && ids.every(_sel.contains);
    setState(() {
      if (allSel) {
        _sel.removeAll(ids);
      } else {
        for (final id in ids) {
          if (_sel.length >= _maxBulk) {
            toast(context, 'Limit of $_maxBulk reached', error: true);
            break;
          }
          _sel.add(id);
        }
      }
    });
  }

  Future<void> _bulk() async {
    if (_sel.isEmpty) return;
    final ids = _sel.toList();
    final sent = await Navigator.push<bool>(context,
        MaterialPageRoute(builder: (_) => ComposeScreen(conversationIds: ids)));
    if (sent == true && mounted) {
      _exitSelect();
      _load(silent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (_lastCanSee != auth.canSeePhones) {
      // Phone visibility changed (admin toggled it): reload with new privacy.
      _lastCanSee = auth.canSeePhones;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(silent: true);
      });
    }
    final ids = _visible.map((c) => c.id);
    final allSel = ids.isNotEmpty && ids.every(_sel.contains);
    return PopScope(
      canPop: !_selectMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectMode) _exitSelect();
      },
      child: Scaffold(
        appBar: _selectMode
            ? AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close_rounded),
            onPressed: _exitSelect,
          ),
          title: Text('${_sel.length} selected', style: AppFonts.h2()),
          actions: [
            IconButton(
              tooltip: allSel ? 'Deselect all' : 'Select all',
              icon: Icon(
                  allSel ? Icons.deselect_rounded : Icons.select_all_rounded,
                  color: AppColors.green800),
              onPressed: _visible.isEmpty ? null : _selectAll,
            ),
            IconButton(
              tooltip: 'Send message to selected',
              icon: const Icon(Icons.send_rounded, color: AppColors.green800),
              onPressed: _sel.isEmpty ? null : _bulk,
            ),
          ],
        )
            : AppBar(
          title: Text('Inbox', style: AppFonts.h1()),
          actions: [
            IconButton(
              tooltip: 'Select',
              icon: const Icon(Icons.checklist_rounded),
              onPressed: () => setState(() => _selectMode = true),
            ),
          ],
        ),
        floatingActionButton: !_selectMode && auth.canSeePhones
            ? FloatingActionButton.extended(
          backgroundColor: AppColors.green800,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.edit_rounded, size: 20),
          label: Text('New message', style: AppFonts.style(fontWeight: FontWeight.w700, color: Colors.white)),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const ComposeScreen())),
        )
            : null,
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final f in const [('Open', 'open'), ('Closed', 'closed'), ('All', null)])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(f.$1),
                      selected: _status == f.$2,
                      selectedColor: AppColors.green200,
                      side: BorderSide(
                        color: _status == f.$2 ? AppColors.green800 : AppColors.border,
                        width: _status == f.$2 ? 1.5 : 1,
                      ),
                      onSelected: (_) => _setFilter(f.$2),
                    ),
                  ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              controller: _q,
              decoration: InputDecoration(
                hintText: 'Search name or number',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _q.text.isNotEmpty
                    ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => setState(() => _q.clear()),
                )
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(child: _body()),
        ]),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorState(_error!, onRetry: _load);
    final items = _visible;
    if (_items.isEmpty) {
      return const EmptyState(
        'No conversations yet.\nMessages from customers will appear here.',
        icon: Icons.chat_bubble_outline_rounded,
      );
    }
    if (items.isEmpty) {
      return const EmptyState('No matching chats.', icon: Icons.search_off_rounded);
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length + (_more ? 1 : 0),
        separatorBuilder: (_, __) => const Divider(indent: 76),
        itemBuilder: (_, i) {
          if (i >= items.length) {
            return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
          }
          final c = items[i];
          final name = c.title;
          final selected = _sel.contains(c.id);
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            selected: selected,
            selectedTileColor: AppColors.green100,
            leading: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_selectMode)
                Checkbox(
                  value: selected,
                  activeColor: AppColors.green800,
                  onChanged: (_) => _toggle(c),
                )
              else
                const SizedBox(width: 8),
              Avatar(name, radius: 22),
            ]),
            title: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.style(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textDark,
              ),
            ),
            subtitle: c.subtitle != null
                ? Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                c.subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.sub(color: AppColors.textMuted),
              ),
            )
                : null,
            trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    fmtTime(c.lastMessageAt),
                    style: AppFonts.caption(color: AppColors.textLight),
                  ),
                  const SizedBox(height: 6),
                  Pill(
                    c.isOpen ? 'Open' : 'Closed',
                    color: c.isOpen ? AppColors.success : AppColors.textMuted,
                    bg: c.isOpen ? AppColors.green100 : AppColors.surfaceVariant,
                  ),
                ]),
            onTap: () => _open(c),
            onLongPress: () => _toggle(c),
          );
        },
      ),
    );
  }
}