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
import '../screens/contact_form_screen.dart';
import 'common.dart';

/// WhatsApp-style "not in your contacts" strip shown at the top of a chat.
/// If the phone's own address book has this number it offers that name.
class NotInContactsBar extends StatelessWidget {
  const NotInContactsBar({super.key, required this.phone, required this.onAdd});
  final String phone;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: DeviceContacts.instance,
        builder: (_, __) {
          final s = DeviceContacts.instance.nameFor(phone);
          return Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: AppColors.green100,
              border: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              Icon(
                s != null ? Icons.contacts_rounded : Icons.person_add_alt_1_rounded,
                size: 20,
                color: AppColors.green800,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  s != null
                      ? 'In your phone contacts as "$s"'
                      : '${PhoneUtils.format(phone)} is not in your contacts',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.bodyMedium(color: AppColors.textDark).copyWith(fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: onAdd,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.green800,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
                child: Text(s != null ? 'Save' : 'Add', style: AppFonts.style(fontWeight: FontWeight.w700)),
              ),
            ]),
          );
        },
      );
}

/// Opens the save form for this chat's number. Returns the updated
/// conversation (with the saved name applied) or null if cancelled.
Future<Conversation?> saveConversationContact(
    BuildContext context, Conversation conv) async {
  final phone = conv.contact?.phoneNumber;
  if (phone == null || phone.isEmpty) return null;
  final r = await Navigator.push<SavedContact>(
    context,
    MaterialPageRoute(
      builder: (_) => ContactFormScreen(
        initialName: DeviceContacts.instance.nameFor(phone) ??
            conv.contact?.profileName,
        initialPhone: phone,
      ),
    ),
  );
  if (r == null) return null;
  SavedContactsStore.instance.reload();
  if (context.mounted) toast(context, 'Contact saved');
  return conv.withSaved(r);
}

/// WhatsApp-style contact info sheet for a chat. Returns the updated
/// conversation when the contact was saved / edited / deleted.
Future<Conversation?> showConversationContactSheet(
        BuildContext context, Conversation conv) =>
    showModalBottomSheet<Conversation>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ContactSheet(conv),
    );

class _ContactSheet extends StatefulWidget {
  const _ContactSheet(this.conv);
  final Conversation conv;
  @override
  State<_ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends State<_ContactSheet> {
  Conversation get conv => widget.conv;

  Future<void> _save() async {
    final u = await saveConversationContact(context, conv);
    if (u != null && mounted) Navigator.pop(context, u);
  }

  Future<void> _edit(SavedContact c) async {
    final r = await Navigator.push<SavedContact>(context,
        MaterialPageRoute(builder: (_) => ContactFormScreen(existing: c)));
    if (r == null) return;
    SavedContactsStore.instance.reload();
    if (!mounted) return;
    toast(context, 'Contact updated');
    Navigator.pop(context, conv.withSaved(r));
  }

  Future<void> _delete(SavedRef saved) async {
    final ok = await confirm(context, 'Delete contact',
        'Remove "${saved.name}" from contacts? This chat is kept.',
        action: 'Delete');
    if (!ok || !mounted) return;
    try {
      await ApiService.instance.deleteSavedContact(saved.id);
      SavedContactsStore.instance.reload();
      if (!mounted) return;
      toast(context, 'Contact deleted');
      Navigator.pop(context, conv.withSaved(null));
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  Future<void> _enableDevice() async {
    final ok = await DeviceContacts.instance.enable();
    if (!ok && mounted) {
      toast(context, 'Contacts permission was not granted', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final phone = conv.contact?.phoneNumber;
    final saved = conv.saved;
    final own = SavedContactsStore.instance.byId(saved?.id);
    final canEdit = saved != null && (auth.isSuper || own != null);
    final profile = conv.contact?.profileName?.trim();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Avatar(conv.title, radius: 40),
          const SizedBox(height: 16),
          Text(
            conv.title,
            textAlign: TextAlign.center,
            style: AppFonts.h1(color: AppColors.textDark),
          ),
          const SizedBox(height: 6),
          Text(
            phone != null
                ? (saved != null
                    ? PhoneUtils.format(phone)!
                    : 'Not in your contacts')
                : 'Phone number hidden for your account',
            style: AppFonts.sub(color: AppColors.textMuted),
          ),
          if (profile != null && profile.isNotEmpty && profile != conv.title) ...[
            const SizedBox(height: 4),
            Text(
              'WhatsApp profile: $profile',
              style: AppFonts.caption(color: AppColors.textLight),
            ),
          ],
          const SizedBox(height: 24),
          if (saved != null && canEdit) ...[
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit'),
                  onPressed: () => _edit(own ??
                      SavedContact(
                          id: saved.id,
                          userId: '',
                          name: saved.name,
                          phoneNumber: phone ?? '')),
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
                  onPressed: () => _delete(saved),
                ),
              ),
            ]),
          ] else if (saved != null) ...[
            const Pill('Saved by a teammate',
                color: AppColors.textMuted, bg: AppColors.surfaceVariant),
            const SizedBox(height: 8),
            Text(
              'Only they (or a super admin) can edit this name.',
              style: AppFonts.caption(color: AppColors.textLight),
            ),
          ] else if (phone != null) ...[
            ListenableBuilder(
              listenable: DeviceContacts.instance,
              builder: (_, __) {
                final d = DeviceContacts.instance;
                final s = d.nameFor(phone);
                return Column(children: [
                  if (s != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'In your phone contacts as "$s"',
                        style: AppFonts.bodyMedium(color: AppColors.green800),
                      ),
                    ),
                  PrimaryButton(
                    label: s != null ? 'Save as $s' : 'Save to contacts',
                    icon: Icons.person_add_alt_1_rounded,
                    onPressed: _save,
                  ),
                  if (d.supported && !d.enabled) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: d.loading ? null : _enableDevice,
                      icon: const Icon(Icons.contacts_outlined, size: 18),
                      label: const Text('Suggest names from phone contacts'),
                    ),
                  ],
                ]);
              },
            ),
          ] else
            Text(
              'This number is hidden for your account, so the chat can\'t be saved to contacts.',
              textAlign: TextAlign.center,
              style: AppFonts.sub(color: AppColors.textMuted),
            ),
        ]),
      ),
    );
  }
}
