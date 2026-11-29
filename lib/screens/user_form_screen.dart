import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Admin: create a staff account (attached to the signed-in admin by the
/// server) or edit one of your own staff.
class UserFormScreen extends StatefulWidget {
  const UserFormScreen({super.key, this.existing});
  final AppUser? existing;
  @override
  State<UserFormScreen> createState() => _UserFormScreenState();
}

class _UserFormScreenState extends State<UserFormScreen> {
  final _form = GlobalKey<FormState>();
  final _svc = ApiService.instance;
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _email = TextEditingController(text: widget.existing?.email);
  final _pw = TextEditingController();
  late bool _active = widget.existing?.isActive ?? true;
  late bool _canView = widget.existing?.canViewCustomerPhone ?? false;
  bool _busy = false, _hidePw = true;

  AppUser? get _e => widget.existing;
  bool get _editing => _e != null;

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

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
      if (_editing) {
        final body = <String, dynamic>{};
        if (_name.text.trim() != _e!.name) body['name'] = _name.text.trim();
        if (_pw.text.isNotEmpty) body['password'] = _pw.text;
        if (_active != _e!.isActive) body['isActive'] = _active;
        if (_canView != _e!.canViewCustomerPhone) {
          body['canViewCustomerPhone'] = _canView;
        }
        if (body.isNotEmpty) await _svc.updateUser(_e!.id, body);
        if (mounted) toast(context, 'Staff updated');
      } else {
        final u = await _svc.createUser(
          name: _name.text.trim(),
          email: _email.text.trim(),
          password: _pw.text,
        );
        if (_canView) {
          try {
            await _svc.updateUser(u.id, {'canViewCustomerPhone': true});
          } on ApiException catch (e) {
            if (mounted) {
              toast(context,
                  'Account created, but phone visibility was not set: ${e.message}',
                  error: true);
            }
          }
        }
        if (mounted) toast(context, 'Staff account created');
      }
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        toast(context, e.statusCode == 409 ? 'This email is already in use' : e.message,
            error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(
          t,
          style: AppFonts.style(
              fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textMuted),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Edit ${_e!.name}' : 'New Staff', style: AppFonts.h1()),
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
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    hintText: 'e.g. John Smith',
                    prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                ),
                _label('Email Address'),
                TextFormField(
                  controller: _email,
                  readOnly: _editing,
                  enabled: !_editing,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    hintText: 'name@company.com',
                    prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
                  ),
                  validator: (v) =>
                      (v == null || !_emailRe.hasMatch(v.trim())) ? 'Enter a valid email' : null,
                ),
                _label('Password'),
                TextFormField(
                  controller: _pw,
                  obscureText: _hidePw,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    hintText: _editing
                        ? 'New password (leave blank to keep)'
                        : 'Password (min 10 characters)',
                    prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _hidePw ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        size: 20,
                      ),
                      onPressed: () => setState(() => _hidePw = !_hidePw),
                    ),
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
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Can View Customer Phone Numbers', style: AppFonts.bodyMedium()),
                  subtitle: Text(
                    'Hidden numbers show as names only; messages are sent per conversation.',
                    style: AppFonts.caption(),
                  ),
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
                  label: _editing ? 'Save Changes' : 'Create Staff',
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
