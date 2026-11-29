import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../widgets/common.dart';
import 'user_form_screen.dart';

/// Admin only: the admin's own staff (the API returns just those).
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _svc = ApiService.instance;
  final _scroll = ScrollController();
  final _q = TextEditingController();
  List<AppUser> _users = [];
  String? _cursor, _error;
  bool _loading = true, _more = false;

  List<AppUser> get _visible {
    final q = _q.text.trim().toLowerCase();
    if (q.isEmpty) return _users;
    return _users
        .where((u) =>
            u.name.toLowerCase().contains(q) || u.email.toLowerCase().contains(q))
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
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final p = await _svc.usersPage();
      if (!mounted) return;
      setState(() {
        _users = p.items;
        _cursor = p.nextCursor;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (!silent || _users.isEmpty) _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() => _more = true);
    try {
      final p = await _svc.usersPage(after: _cursor);
      if (!mounted) return;
      setState(() {
        final known = _users.map((u) => u.id).toSet();
        _users = [..._users, ...p.items.where((u) => !known.contains(u.id))];
        _cursor = p.nextCursor;
      });
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _more = false);
    }
  }

  Future<void> _open(AppUser? u) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => UserFormScreen(existing: u)),
    );
    if (changed == true) _load(silent: true);
  }

  Future<void> _togglePhone(AppUser u, bool v) async {
    final i = _users.indexWhere((e) => e.id == u.id);
    if (i < 0) return;
    setState(() => _users[i] = u.copyWith(canViewCustomerPhone: v));
    try {
      final fresh = await _svc.updateUser(u.id, {'canViewCustomerPhone': v});
      if (mounted) {
        final j = _users.indexWhere((e) => e.id == u.id);
        if (j >= 0) setState(() => _users[j] = fresh);
      }
    } on ApiException catch (e) {
      if (mounted) {
        final j = _users.indexWhere((e2) => e2.id == u.id);
        if (j >= 0) setState(() => _users[j] = u);
        toast(context, e.message, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthProvider>();
    return Scaffold(
      appBar: AppBar(title: Text('My Staff', style: AppFonts.h1())),
      floatingActionButton: me.isAdmin
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.green800,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add_rounded, size: 20),
              label: Text('New Staff',
                  style: AppFonts.style(fontWeight: FontWeight.w700, color: Colors.white)),
              onPressed: () => _open(null),
            )
          : null,
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorState(_error!, onRetry: _load);
    if (_users.isEmpty) {
      return EmptyState(
        'No staff yet.\nCreate your first staff account.',
        icon: Icons.badge_outlined,
        action: FilledButton.icon(
          onPressed: () => _open(null),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add Staff'),
        ),
      );
    }
    final list = _visible;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: TextField(
          controller: _q,
          decoration: InputDecoration(
            hintText: 'Search name or email',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _q.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(_q.clear),
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
      ),
      Expanded(
        child: list.isEmpty
            ? const EmptyState('No matching staff.', icon: Icons.search_off_rounded)
            : RefreshIndicator(
                onRefresh: () => _load(silent: true),
                child: ListView.separated(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: list.length + (_more ? 1 : 0),
                  separatorBuilder: (_, __) => const Divider(indent: 76),
                  itemBuilder: (_, i) {
                    if (i >= list.length) {
                      return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
                    }
                    final u = list[i];
                    return ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      leading: Avatar(u.name, radius: 22),
                      title: Row(children: [
                        Flexible(
                          child: Text(
                            u.name,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.style(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textDark),
                          ),
                        ),
                        const SizedBox(width: 8),
                        RolePill(u.role),
                        if (!u.isActive) ...[
                          const SizedBox(width: 6),
                          Pill('Inactive',
                              color: AppColors.danger,
                              bg: AppColors.danger.withValues(alpha: 0.1)),
                        ],
                      ]),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(u.email, style: AppFonts.sub(color: AppColors.textMuted)),
                            Text(
                              u.canViewCustomerPhone ? 'Phone visible' : 'Phone hidden',
                              style: AppFonts.caption(color: AppColors.textLight),
                            ),
                          ],
                        ),
                      ),
                      trailing: Tooltip(
                        message: 'Can view customer phone numbers',
                        child: Switch(
                          value: u.canViewCustomerPhone,
                          activeThumbColor: Colors.white,
                          activeTrackColor: AppColors.green800,
                          onChanged: (v) => _togglePhone(u, v),
                        ),
                      ),
                      onTap: () => _open(u),
                    );
                  },
                ),
              ),
      ),
    ]);
  }
}
