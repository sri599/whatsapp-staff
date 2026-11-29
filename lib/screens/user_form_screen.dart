import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../widgets/common.dart';

class UserFormScreen extends StatefulWidget {
  const UserFormScreen({super.key, this.existing, required this.admins});
  final AppUser? existing;
  final List<AppUser> admins;
  @override
  State<UserFormScreen> createState() => _UserFormScreenState();
}

class _UserFormScreenState extends State<UserFormScreen> {
  final _form = GlobalKey<FormState>();
  final _svc = ApiService.instance;
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _email = TextEditingController(text: widget.existing?.email);
  final _pw = TextEditingController();
  late String _role = widget.existing?.role ?? (_me.isSuper ? 'admin' : 'staff');
  late String? _adminId = widget.existing?.adminId;
  late bool _active = widget.existing?.isActive ?? true;
  late bool _canView = widget.existing?.canViewCustomerPhone ?? false;
  bool _busy = false;

  AuthProvider get _me => context.read<AuthProvider>();
  AppUser? get _e => widget.existing;
  bool get _editing => _e != null;
  bool get _editingSuper => _e?.role == 'superadmin';

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final isSuper = _me.isSuper;
      if (_editing) {
        final body = <String, dynamic>{};
        if (_name.text.trim() != _e!.name) body['name'] = _name.text.trim();
        if (_pw.text.isNotEmpty) body['password'] = _pw.text;
        if (_active != _e!.isActive) body['isActive'] = _active;
        if (_role == 'staff' && _canView != _e!.canViewCustomerPhone) {
          body['canViewCustomerPhone'] = _canView;
        }
        if (isSuper && !_editingSuper) {
          if (_role != _e!.role) body['role'] = _role;
          if (_role == 'staff' && _adminId != _e!.adminId && _adminId != null) {
            body['adminId'] = _adminId;
          }
        }
        if (body.isNotEmpty) await _svc.updateUser(_e!.id, body);
      } else {
        final u = await _svc.createUser(
          name: _name.text.trim(),
          email: _email.text.trim(),
          password: _pw.text,
          role: isSuper ? _role : null,
          adminId: isSuper && _role == 'staff' ? _adminId : null,
        );
        if (_role == 'staff' && _canView) {
          await _svc.updateUser(u.id, {'canViewCustomerPhone': true});
        }
      }
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(
          t,
          style: AppFonts.style(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textMuted,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isSuper = _me.isSuper;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing ? 'Edit ${_e!.name}' : 'New Account',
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
                _label('Full Name'),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    hintText: 'e.g. John Smith',
                    prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                ),
                _label('Email Address'),
                TextFormField(
                  controller: _email,
                  readOnly: _editing,
                  enabled: !_editing,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    hintText: 'name@company.com',
                    prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
                  ),
                  validator: (v) => (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
                ),
                _label('Password'),
                TextFormField(
                  controller: _pw,
                  obscureText: true,
                  decoration: InputDecoration(
                    hintText: _editing
                        ? 'New password (leave blank to keep)'
                        : 'Password (min 10 characters)',
                    prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                  ),
                  validator: (v) {
                    if (_editing && (v == null || v.isEmpty)) return null;
                    return (v == null || v.length < 10) ? 'At least 10 characters' : null;
                  },
                ),
                if (_editing)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: Text(
                      'Changing the password signs this user out everywhere.',
                      style: AppFonts.caption(color: AppColors.textMuted),
                    ),
                  ),
                if (isSuper && !_editingSuper) ...[
                  _label('Role'),
                  DropdownButtonFormField<String>(
                    initialValue: _role,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.badge_outlined, size: 20),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'admin', child: Text('Admin')),
                      DropdownMenuItem(value: 'staff', child: Text('Staff')),
                    ],
                    onChanged: (v) => setState(() => _role = v ?? 'admin'),
                  ),
                ],
                if (isSuper && !_editingSuper && _role == 'staff') ...[
                  _label('Assign to Admin'),
                  DropdownButtonFormField<String?>(
                    initialValue: widget.admins.any((a) => a.id == _adminId) ? _adminId : null,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.group_outlined, size: 20),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                          value: null, child: Text('My team (super admin)')),
                      for (final a in widget.admins)
                        DropdownMenuItem<String?>(value: a.id, child: Text(a.name)),
                    ],
                    onChanged: (v) => setState(() => _adminId = v),
                  ),
                ],
                const SizedBox(height: 12),
                if (_role == 'staff' && !_editingSuper)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Can View Customer Phone Numbers', style: AppFonts.bodyMedium()),
                    value: _canView,
                    onChanged: (v) => setState(() => _canView = v),
                  ),
                if (_editing)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Account Active', style: AppFonts.bodyMedium()),
                    subtitle: Text('Deactivating signs the user out', style: AppFonts.caption()),
                    value: _active,
                    onChanged: (v) => setState(() => _active = v),
                  ),
                const SizedBox(height: 28),
                PrimaryButton(
                  label: _editing ? 'Save Changes' : 'Create Account',
                  icon: Icons.check_rounded,
                  loading: _busy,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
