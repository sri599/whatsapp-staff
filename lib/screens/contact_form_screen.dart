import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/contact_utils.dart';
import '../core/device_contacts.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/saved_contact.dart';
import '../providers/auth_provider.dart';
import '../widgets/common.dart';

/// Create / edit a saved contact. Pops with the resulting [SavedContact].
/// - [existing]: edit mode (only changed fields are sent).
/// - [initialName]/[initialPhone]: prefill when saving from a chat/customer.
/// - [owners]: superadmin only, lets them save into another user's book.
class ContactFormScreen extends StatefulWidget {
  const ContactFormScreen({
    super.key,
    this.existing,
    this.initialName,
    this.initialPhone,
    this.owners = const [],
    this.initialOwnerId,
  });

  final SavedContact? existing;
  final String? initialName, initialPhone, initialOwnerId;
  final List<AppUser> owners;

  @override
  State<ContactFormScreen> createState() => _ContactFormScreenState();
}

class _ContactFormScreenState extends State<ContactFormScreen> {
  final _svc = ApiService.instance;
  final _dc = DeviceContacts.instance;
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _phone;
  String? _owner;
  bool _saving = false;

  bool get _edit => widget.existing != null;

  /// Staff without phone visibility only ever get the name back, so only the
  /// name can be edited.
  bool get _phoneHidden => _edit && widget.existing!.phoneHidden;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? widget.initialName ?? '');
    final p = e?.phoneNumber ?? widget.initialPhone ?? '';
    _phone = TextEditingController(
        text: p.isEmpty ? '' : (p.startsWith('+') ? p : '+$p'));
    _owner = widget.initialOwnerId;
    _dc.ensureInit();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pickDevice() async {
    if (!_dc.enabled) {
      final ok = await _dc.enable();
      if (!ok) {
        if (mounted) {
          toast(context, 'Allow contacts access to pick from your phone',
              error: true);
        }
        return;
      }
    }
    if (!mounted) return;
    final r = await showDevicePicker(context);
    if (r == null) return;
    final n = PhoneUtils.normalize(r.$2);
    setState(() {
      _name.text = r.$1;
      _phone.text = n != null ? '+$n' : r.$2;
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final name = _name.text.trim();
    final String? phone =
        _phoneHidden ? null : PhoneUtils.normalize(_phone.text);
    if (!_phoneHidden && phone == null) return;
    final e = widget.existing;
    if (e != null && name == e.name && (phone == null || phone == e.phoneNumber)) {
      Navigator.pop(context, e);
      return;
    }
    setState(() => _saving = true);
    try {
      final SavedContact r = e != null
          ? await _svc.updateSavedContact(e.id,
              name: name != e.name ? name : null,
              phoneNumber: (phone != null && phone != e.phoneNumber) ? phone : null)
          : await _svc.createSavedContact(
              name: name, phoneNumber: phone!, userId: _owner);
      if (mounted) Navigator.pop(context, r);
    } on ApiException catch (err) {
      if (mounted) {
        toast(
            context,
            err.statusCode == 409
                ? 'This number is already saved'
                : err.message,
            error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 6),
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
    final auth = context.read<AuthProvider>();
    final norm = PhoneUtils.normalize(_phone.text);
    final owners = widget.owners.where((u) => u.id != auth.user?.id).toList();

    return Scaffold(
      appBar: AppBar(title: Text(_edit ? 'Edit Contact' : 'New Contact', style: AppFonts.h1())),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Form(
            key: _form,
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
              Center(child: Avatar(_name.text, radius: 40)),
              const SizedBox(height: 12),
              _label('Full Name'),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                maxLength: 100,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  hintText: 'e.g. John Doe',
                  counterText: '',
                  prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
                ),
                onChanged: (_) => setState(() {}),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a name' : null,
              ),
              if (_phoneHidden)
                Padding(
                  padding: const EdgeInsets.only(top: 14, left: 4),
                  child: Text(
                    'The phone number is hidden for your account. You can only rename this contact.',
                    style: AppFonts.caption(color: AppColors.textMuted),
                  ),
                )
              else ...[
              _label('Phone Number'),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                maxLength: 30,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s().\-]')),
                ],
                decoration: const InputDecoration(
                  hintText: '+1 555 123 4567',
                  counterText: '',
                  prefixIcon: Icon(Icons.phone_outlined, size: 20),
                ),
                onChanged: (_) => setState(() {}),
                validator: (v) => PhoneUtils.validate(v ?? ''),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  norm != null
                      ? 'Saved as ${PhoneUtils.format(norm)}'
                      : 'Include country code. 10 digits gets +${PhoneUtils.defaultCountryCode}.',
                  style: AppFonts.caption(color: AppColors.textMuted),
                ),
              ),
              // Suggestion from the phone's own address book (optional).
              ListenableBuilder(
                listenable: _dc,
                builder: (_, __) {
                  final s = _dc.nameFor(norm);
                  if (s == null || s == _name.text.trim()) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        avatar: const Icon(Icons.contacts_rounded, size: 16, color: AppColors.green800),
                        label: Text('Phone contact: $s · use name', style: AppFonts.caption(color: AppColors.green900)),
                        backgroundColor: AppColors.green100,
                        side: BorderSide.none,
                        onPressed: () => setState(() => _name.text = s),
                      ),
                    ),
                  );
                },
              ),
              if (_dc.supported) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _pickDevice,
                  icon: const Icon(Icons.contacts_rounded, size: 18),
                  label: const Text('Pick from phone contacts'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ],
              ],
              if (!_edit && auth.isSuper && owners.isNotEmpty) ...[
                _label('Save To'),
                DropdownButtonFormField<String?>(
                  initialValue: _owner,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.account_circle_outlined, size: 20),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                        value: null, child: Text('My contacts')),
                    for (final u in owners)
                      DropdownMenuItem<String?>(
                          value: u.id, child: Text('${u.name} (${u.role})')),
                  ],
                  onChanged: (v) => setState(() => _owner = v),
                ),
              ],
              const SizedBox(height: 32),
              PrimaryButton(
                label: _edit ? 'Save Changes' : 'Save Contact',
                icon: Icons.check_rounded,
                loading: _saving,
                onPressed: _save,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Searchable picker over the phone's address book. Returns (name, number).
Future<(String, String)?> showDevicePicker(BuildContext context) =>
    showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _DevicePicker(),
    );

class _DevicePicker extends StatefulWidget {
  const _DevicePicker();
  @override
  State<_DevicePicker> createState() => _DevicePickerState();
}

class _DevicePickerState extends State<_DevicePicker> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim().toLowerCase();
    final qd = q.replaceAll(RegExp(r'\D'), '');
    final rows = <(String, String)>[];
    for (final e in DeviceContacts.instance.entries) {
      for (final p in e.phones) {
        if (q.isEmpty ||
            e.name.toLowerCase().contains(q) ||
            (qd.isNotEmpty && p.replaceAll(RegExp(r'\D'), '').contains(qd))) {
          rows.add((e.name, p));
        }
      }
    }
    return SizedBox(
      height: MediaQuery.of(context).size.height * .8,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: TextField(
            controller: _q,
            autofocus: false,
            decoration: InputDecoration(
              hintText: 'Search phone contacts',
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
        Expanded(
          child: rows.isEmpty
              ? const EmptyState('No phone contacts found.',
                  icon: Icons.contacts_outlined)
              : ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const Divider(indent: 72),
                  itemBuilder: (_, i) {
                    final r = rows[i];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      leading: Avatar(r.$1, radius: 20),
                      title: Text(
                        r.$1,
                        style: AppFonts.style(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textDark),
                      ),
                      subtitle: Text(
                        r.$2,
                        style: AppFonts.sub(color: AppColors.textMuted),
                      ),
                      onTap: () => Navigator.pop(context, r),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
