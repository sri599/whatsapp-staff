import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/contact_utils.dart';
import '../core/device_contacts.dart';
import '../core/saved_contacts_store.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/saved_contact.dart';
import '../providers/auth_provider.dart';
import '../widgets/common.dart';
import 'compose_screen.dart';
import 'contact_form_screen.dart';

/// "Contacts" tab host: Saved (address book) + Customers (WhatsApp records).
class ContactsHubScreen extends StatefulWidget {
  const ContactsHubScreen({super.key, required this.customers});

  /// The existing customers list, built with `ContactsScreen(embedded: true)`.
  final Widget customers;

  @override
  State<ContactsHubScreen> createState() => _ContactsHubScreenState();
}

class _ContactsHubScreenState extends State<ContactsHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this)
    ..addListener(() {
      if (mounted) setState(() {});
    });
  final _saved = GlobalKey<SavedContactsViewState>();
  final _selecting = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _tab.dispose();
    _selecting.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Contacts', style: AppFonts.h1()),
      bottom: TabBar(
        controller: _tab,
        tabs: const [Tab(text: 'Saved'), Tab(text: 'Customers')],
      ),
    ),
    floatingActionButton: ValueListenableBuilder<bool>(
      valueListenable: _selecting,
      builder: (_, sel, __) => _tab.index == 0 && !sel
          ? FloatingActionButton.extended(
        backgroundColor: AppColors.green800,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
        label: Text('New contact', style: AppFonts.style(fontWeight: FontWeight.w700, color: Colors.white)),
        onPressed: () => _saved.currentState?.addContact(),
      )
          : const SizedBox.shrink(),
    ),
    body: TabBarView(
      controller: _tab,
      children: [
        SavedContactsView(key: _saved, selecting: _selecting),
        widget.customers,
      ],
    ),
  );
}

class SavedContactsView extends StatefulWidget {
  const SavedContactsView({super.key, this.selecting});
  final ValueNotifier<bool>? selecting;
  @override
  State<SavedContactsView> createState() => SavedContactsViewState();
}

class SavedContactsViewState extends State<SavedContactsView>
    with AutomaticKeepAliveClientMixin {
  static const _all = '__all__';
  static const _maxBulk = 100;

  final _svc = ApiService.instance;
  final _search = TextEditingController();
  List<SavedContact> _items = [];
  List<AppUser> _users = [];
  String? _scope; // superadmin only: _all or a user id
  String? _error;
  bool _loading = true, _hideBanner = false, _selectMode = false, _deleting = false;
  final _sel = <String>{};

  @override
  bool get wantKeepAlive => true;

  AuthProvider get _auth => context.read<AuthProvider>();

  String? get _userId {
    if (!_auth.isSuper || _scope == _all) return null;
    return _scope;
  }

  @override
  void initState() {
    super.initState();
    DeviceContacts.instance.ensureInit();
    _boot();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setSelectMode(bool v) {
    setState(() {
      _selectMode = v;
      if (!v) _sel.clear();
    });
    widget.selecting?.value = v;
  }

  Future<void> _boot() async {
    final a = _auth;
    if (a.isSuper) {
      _scope = a.user!.id;
      try {
        _users = await _svc.users();
      } catch (_) {}
    }
    await _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final l = await SavedContactsStore.fetchAll(userId: _userId);
      if (!mounted) return;
      setState(() {
        _items = l;
        _sel.removeWhere((id) => !l.any((c) => c.id == id));
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (!silent || _items.isEmpty) _error = e.message;
        _loading = false;
      });
    }
  }

  void _changed() {
    SavedContactsStore.instance.reload();
    _load(silent: true);
  }

  Future<void> addContact() async {
    final a = _auth;
    final r = await Navigator.push<SavedContact>(
      context,
      MaterialPageRoute(
        builder: (_) => ContactFormScreen(
          owners: a.isSuper ? _users : const [],
          initialOwnerId:
          a.isSuper && _scope != _all && _scope != a.user?.id ? _scope : null,
        ),
      ),
    );
    if (r != null && mounted) {
      toast(context, 'Contact saved');
      _changed();
    }
  }

  Future<void> _edit(SavedContact c) async {
    final r = await Navigator.push<SavedContact>(
        context,
        MaterialPageRoute(builder: (_) => ContactFormScreen(existing: c)));
    if (r != null && mounted) {
      toast(context, 'Contact updated');
      _changed();
    }
  }

  Future<void> _delete(SavedContact c) async {
    final ok = await confirm(context, 'Delete contact',
        'Remove "${c.name}" from contacts? Existing chats are kept.',
        action: 'Delete');
    if (!ok || !mounted) return;
    try {
      await _svc.deleteSavedContact(c.id);
      if (!mounted) return;
      setState(() => _items.removeWhere((e) => e.id == c.id));
      SavedContactsStore.instance.reload();
      toast(context, 'Contact deleted');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  // ───── Selection ─────
  List<SavedContact> get _filtered {
    final q = _search.text.trim().toLowerCase();
    final qd = q.replaceAll(RegExp(r'\D'), '');
    return _items
        .where((c) =>
    q.isEmpty ||
        c.name.toLowerCase().contains(q) ||
        (qd.isNotEmpty && c.phoneNumber.contains(qd)))
        .toList();
  }

  void _toggle(SavedContact c) {
    setState(() {
      if (!_sel.remove(c.id)) _sel.add(c.id);
    });
    if (!_selectMode) _setSelectMode(true);
  }

  void _selectAll() {
    final ids = _filtered.map((c) => c.id).toList();
    final allSel = ids.isNotEmpty && ids.every(_sel.contains);
    setState(() {
      if (allSel) {
        _sel.removeAll(ids);
      } else {
        _sel.addAll(ids);
      }
    });
  }

  List<SavedContact> get _selected =>
      _items.where((c) => _sel.contains(c.id)).toList();

  void _bulkSend() {
    final nums = _selected.map((c) => c.phoneNumber).toList();
    if (nums.isEmpty) return;
    if (nums.length > _maxBulk) {
      toast(context, 'Maximum $_maxBulk recipients per send', error: true);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => ComposeScreen(initialNumber: nums.join(', '))),
    ).then((sent) {
      if (sent == true && mounted) _setSelectMode(false);
    });
  }

  Future<void> _bulkDelete() async {
    final list = _selected;
    if (list.isEmpty) return;
    final ok = await confirm(context, 'Delete ${list.length} contacts',
        'Remove the selected contacts? Existing chats are kept.',
        action: 'Delete');
    if (!ok || !mounted) return;
    setState(() => _deleting = true);
    var failed = 0;
    for (final c in list) {
      try {
        await _svc.deleteSavedContact(c.id);
        _items.removeWhere((e) => e.id == c.id);
        _sel.remove(c.id);
      } catch (_) {
        failed++;
      }
    }
    SavedContactsStore.instance.reload();
    if (!mounted) return;
    setState(() => _deleting = false);
    toast(
        context,
        failed == 0
            ? '${list.length} contacts deleted'
            : '${list.length - failed} deleted, $failed failed',
        error: failed > 0);
    if (_sel.isEmpty) _setSelectMode(false);
  }

  String _ownerName(String id) {
    if (id == _auth.user?.id) return 'You';
    for (final u in _users) {
      if (u.id == id) return u.name;
    }
    return 'User';
  }

  void _details(SavedContact c) {
    final a = _auth;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Avatar(c.name, radius: 36),
            const SizedBox(height: 14),
            Text(
              c.name,
              textAlign: TextAlign.center,
              style: AppFonts.h1(color: AppColors.textDark),
            ),
            const SizedBox(height: 6),
            Text(
              PhoneUtils.format(c.phoneNumber) ?? c.phoneNumber,
              style: AppFonts.sub(color: AppColors.textMuted).copyWith(fontSize: 15),
            ),
            if (a.isSuper && c.userId.isNotEmpty) ...[
              const SizedBox(height: 10),
              Pill('Owner: ${_ownerName(c.userId)}'),
            ],
            const SizedBox(height: 24),
            if (a.canSeePhones)
              PrimaryButton(
                label: 'Send Message',
                icon: Icons.send_rounded,
                onPressed: () {
                  Navigator.pop(sheet);
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              ComposeScreen(initialNumber: c.phoneNumber)));
                },
              ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit'),
                  onPressed: () {
                    Navigator.pop(sheet);
                    _edit(c);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger, width: 1),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Delete'),
                  onPressed: () {
                    Navigator.pop(sheet);
                    _delete(c);
                  },
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  /// Alphabetical rows: a String is a section header, a SavedContact a tile.
  List<Object> _rows() {
    final list = _filtered
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final rows = <Object>[];
    String? last;
    for (final c in list) {
      final ch = c.name.trim().isEmpty ? '#' : c.name.trim()[0].toUpperCase();
      final letter = RegExp(r'[A-Z]').hasMatch(ch) ? ch : '#';
      if (letter != last) {
        rows.add(letter);
        last = letter;
      }
      rows.add(c);
    }
    return rows;
  }

  Widget _scopePicker() {
    final me = _auth.user!;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _scope,
          isExpanded: true,
          icon: const Icon(Icons.expand_more_rounded, color: AppColors.textMuted),
          items: [
            const DropdownMenuItem(value: _all, child: Text('All Users')),
            DropdownMenuItem(value: me.id, child: const Text('My Contacts')),
            for (final u in _users.where((u) => u.id != me.id))
              DropdownMenuItem(
                  value: u.id, child: Text('${u.name} · ${u.role}')),
          ],
          onChanged: (v) {
            if (v == null || v == _scope) return;
            setState(() => _scope = v);
            _setSelectMode(false);
            _load();
          },
        ),
      ),
    );
  }

  Widget _deviceBanner() => ListenableBuilder(
    listenable: DeviceContacts.instance,
    builder: (_, __) {
      final d = DeviceContacts.instance;
      if (!d.supported || d.enabled || _hideBanner || _selectMode) {
        return const SizedBox.shrink();
      }
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        decoration: BoxDecoration(
          color: AppColors.green100,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.green200),
        ),
        child: Row(children: [
          const Icon(Icons.contacts_rounded,
              color: AppColors.green800, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Suggest names from your phone contacts. Matching happens on this device only.',
              style: AppFonts.bodyMedium(color: AppColors.textDark).copyWith(fontSize: 12.5),
            ),
          ),
          TextButton(
            onPressed: d.loading
                ? null
                : () async {
              final ok = await d.enable();
              if (!ok && mounted) {
                toast(context, 'Contacts permission was not granted',
                    error: true);
              }
            },
            child: Text('Turn on', style: AppFonts.style(fontWeight: FontWeight.w700, color: AppColors.green800)),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
            onPressed: () => setState(() => _hideBanner = true),
          ),
        ]),
      );
    },
  );

  Widget _selectionBar() {
    final ids = _filtered.map((c) => c.id);
    final allSel = ids.isNotEmpty && ids.every(_sel.contains);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.green100,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.green200),
      ),
      child: Row(children: [
        IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.close_rounded, size: 20),
          onPressed: () => _setSelectMode(false),
        ),
        Expanded(
          child: Text('${_sel.length} selected',
              style: AppFonts.bodyMedium(color: AppColors.green900)),
        ),
        IconButton(
          tooltip: allSel ? 'Deselect all' : 'Select all',
          icon: Icon(allSel ? Icons.deselect_rounded : Icons.select_all_rounded,
              color: AppColors.green800),
          onPressed: _filtered.isEmpty ? null : _selectAll,
        ),
        if (_auth.canSeePhones)
          IconButton(
            tooltip: 'Send message',
            icon: const Icon(Icons.send_rounded, color: AppColors.green800),
            onPressed: _sel.isEmpty ? null : _bulkSend,
          ),
        _deleting
            ? const Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2)))
            : IconButton(
          tooltip: 'Delete',
          icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
          onPressed: _sel.isEmpty ? null : _bulkDelete,
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isSuper = _auth.isSuper;
    return PopScope(
      canPop: !_selectMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectMode) _setSelectMode(false);
      },
      child: Column(children: [
        const SizedBox(height: 12),
        if (isSuper && _scope != null && !_selectMode) _scopePicker(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: TextField(
            controller: _search,
            decoration: InputDecoration(
              hintText: 'Search name or number',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => setState(_search.clear)),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (_selectMode) _selectionBar(),
        _deviceBanner(),
        Expanded(child: _body()),
      ]),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorState(_error!, onRetry: _load);
    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: AppColors.card,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.person_add_alt_1_rounded,
                  size: 36, color: AppColors.textLight),
            ),
            const SizedBox(height: 16),
            Text(
              'No saved contacts yet.\nSave a name so chats read like WhatsApp.',
              textAlign: TextAlign.center,
              style: AppFonts.body(color: AppColors.textMuted).copyWith(height: 1.5),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.green800,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: addContact,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Contact'),
            ),
          ]),
        ),
      );
    }
    final rows = _rows();
    if (rows.isEmpty) {
      return const EmptyState('No matching contacts.', icon: Icons.search_off_rounded);
    }
    final count = _items.length;
    final showOwner = _auth.isSuper && _scope == _all;
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 96),
        itemCount: rows.length + 1,
        itemBuilder: (_, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
              child: Row(children: [
                Expanded(
                  child: Text(
                    '$count contact${count == 1 ? '' : 's'}',
                    style: AppFonts.caption(color: AppColors.textLight),
                  ),
                ),
                if (!_selectMode)
                  TextButton.icon(
                    onPressed: () => _setSelectMode(true),
                    icon: const Icon(Icons.checklist_rounded, size: 18),
                    label: const Text('Select'),
                  ),
              ]),
            );
          }
          final r = rows[i - 1];
          if (r is String) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
              child: Text(
                r,
                style: AppFonts.h3(color: AppColors.green600),
              ),
            );
          }
          final c = r as SavedContact;
          final selected = _sel.contains(c.id);
          return ListTile(
            contentPadding: EdgeInsets.symmetric(
                horizontal: _selectMode ? 8 : 20, vertical: 2),
            selected: selected,
            selectedTileColor: AppColors.green100,
            leading: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_selectMode)
                Checkbox(
                  value: selected,
                  activeColor: AppColors.green800,
                  onChanged: (_) => _toggle(c),
                ),
              Avatar(c.name, radius: 22),
            ]),
            title: Text(
              c.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.style(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textDark),
            ),
            subtitle: Text(
              PhoneUtils.format(c.phoneNumber) ?? c.phoneNumber,
              style: AppFonts.sub(color: AppColors.textMuted),
            ),
            trailing: showOwner && c.userId.isNotEmpty
                ? Pill(_ownerName(c.userId),
                color: AppColors.textMuted, bg: AppColors.surfaceVariant)
                : null,
            onTap: () => _selectMode ? _toggle(c) : _details(c),
            onLongPress: () => _toggle(c),
          );
        },
      ),
    );
  }
}