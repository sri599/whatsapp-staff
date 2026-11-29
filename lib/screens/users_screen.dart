import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../widgets/common.dart';
import 'user_form_screen.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _svc = ApiService.instance;
  List<AppUser> _users = [];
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
      final u = await _svc.users();
      if (mounted) {
        setState(() {
          _users = u;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _open(AppUser? u) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => UserFormScreen(
          existing: u,
          admins: _users.where((e) => e.role == 'admin').toList(),
        ),
      ),
    );
    if (changed == true) _load(silent: true);
  }

  Future<void> _togglePhone(AppUser u, bool v) async {
    final i = _users.indexWhere((e) => e.id == u.id);
    setState(() => _users[i] = u.copyWith(canViewCustomerPhone: v));
    try {
      await _svc.updateUser(u.id, {'canViewCustomerPhone': v});
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _users[i] = u);
        toast(context, e.message, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthProvider>();
    final names = {for (final u in _users) u.id: u.name};
    return Scaffold(
      appBar: AppBar(title: Text(me.isSuper ? 'Users' : 'My Staff', style: AppFonts.h1())),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.green800,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_rounded, size: 20),
        label: Text(me.isSuper ? 'New User' : 'New Staff', style: AppFonts.style(fontWeight: FontWeight.w700, color: Colors.white)),
        onPressed: () => _open(null),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ErrorState(_error!, onRetry: _load)
              : _users.isEmpty
                  ? EmptyState(
                      'No staff yet.\nCreate your first staff account.',
                      icon: Icons.badge_outlined,
                      action: FilledButton.icon(
                        onPressed: () => _open(null),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(me.isSuper ? 'Add User' : 'Add Staff'),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () => _load(silent: true),
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: 96),
                        itemCount: _users.length,
                        separatorBuilder: (_, __) => const Divider(indent: 76),
                        itemBuilder: (_, i) {
                          final u = _users[i];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                            leading: Avatar(u.name, radius: 22),
                            title: Row(children: [
                              Flexible(
                                child: Text(
                                  u.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.style(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textDark),
                                ),
                              ),
                              const SizedBox(width: 8),
                              RolePill(u.role),
                              if (!u.isActive) ...[
                                const SizedBox(width: 6),
                                Pill(
                                  'Inactive',
                                  color: AppColors.danger,
                                  bg: AppColors.danger.withValues(alpha: 0.1),
                                ),
                              ],
                            ]),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(u.email, style: AppFonts.sub(color: AppColors.textMuted)),
                                  if (u.isStaff)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        '${u.canViewCustomerPhone ? 'Phone visible' : 'Phone hidden'}'
                                        '${me.isSuper && u.adminId != null ? ' • Team: ${names[u.adminId] ?? '-'}' : ''}',
                                        style: AppFonts.caption(color: AppColors.textLight),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            trailing: u.isStaff
                                ? Tooltip(
                                    message: 'Can view customer phone numbers',
                                    child: Switch(
                                      value: u.canViewCustomerPhone,
                                      activeThumbColor: Colors.white,
                                      activeTrackColor: AppColors.green800,
                                      onChanged: (v) => _togglePhone(u, v),
                                    ),
                                  )
                                : null,
                            onTap: () => _open(u),
                          );
                        },
                      ),
                    ),
    );
  }
}
