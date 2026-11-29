import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/device_contacts.dart';
import '../core/saved_contacts_store.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/saved_contact.dart';
import '../widgets/common.dart';
import 'contact_form_screen.dart';
import 'compose_screen.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  final _svc = ApiService.instance;
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;
  List<Contact> _items = [];
  String? _cursor, _error;
  bool _loading = true, _more = false;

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
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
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
      final p = await _svc.contacts(search: _search.text.trim());
      if (!mounted) return;
      setState(() {
        _items = p.items;
        _cursor = p.nextCursor;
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

  Future<void> _loadMore() async {
    setState(() => _more = true);
    try {
      final p = await _svc.contacts(search: _search.text.trim(), after: _cursor);
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...p.items];
        _cursor = p.nextCursor;
      });
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _more = false);
    }
  }

  void _details(Contact c) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Avatar(c.displayName, radius: 36),
              const SizedBox(height: 14),
              Text(
                c.displayName,
                textAlign: TextAlign.center,
                style: AppFonts.h1(color: AppColors.textDark),
              ),
              const SizedBox(height: 6),
              if (c.name != null && c.name != c.displayName)
                Text('Name: ${c.name}', style: AppFonts.sub(color: AppColors.textMuted)),
              if (c.profileName != null && c.profileName != c.displayName)
                Text('WhatsApp profile: ${c.profileName}', style: AppFonts.caption(color: AppColors.textLight)),
              Text(
                c.phoneNumber != null ? '+${c.phoneNumber}' : 'Phone number hidden',
                style: AppFonts.sub(color: AppColors.textMuted),
              ),
              const SizedBox(height: 24),
              if (c.phoneNumber != null)
                PrimaryButton(
                  label: 'Send Message',
                  icon: Icons.send_rounded,
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ComposeScreen(initialNumber: c.phoneNumber),
                      ),
                    );
                  },
                ),
              if (c.phoneNumber != null &&
                  SavedContactsStore.instance.byPhone(c.phoneNumber) == null) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: const Text('Save to Contacts'),
                    onPressed: () async {
                      Navigator.pop(context);
                      final r = await Navigator.push<SavedContact>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ContactFormScreen(
                            initialName: DeviceContacts.instance
                                    .nameFor(c.phoneNumber) ??
                                c.profileName,
                            initialPhone: c.phoneNumber,
                          ),
                        ),
                      );
                      if (r != null && mounted) {
                        SavedContactsStore.instance.reload();
                        toast(context, 'Contact saved');
                      }
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
        child: TextField(
          controller: _search,
          decoration: InputDecoration(
            hintText: 'Search customers',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _search.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () {
                      _search.clear();
                      _load();
                    },
                  )
                : null,
          ),
          onChanged: (_) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 400), _load);
          },
        ),
      ),
      Expanded(child: _body()),
    ]);
    return widget.embedded
        ? body
        : Scaffold(appBar: AppBar(title: Text('Customers', style: AppFonts.h1())), body: body);
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorState(_error!, onRetry: _load);
    if (_items.isEmpty) {
      return const EmptyState('No customers found.', icon: Icons.people_outline_rounded);
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _items.length + (_more ? 1 : 0),
        separatorBuilder: (_, __) => const Divider(indent: 76),
        itemBuilder: (_, i) {
          if (i >= _items.length) {
            return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
          }
          final c = _items[i];
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            leading: Avatar(c.displayName, radius: 22),
            title: Text(
              c.displayName,
              style: AppFonts.style(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textDark),
            ),
            subtitle: c.phoneNumber != null
                ? Text(
                    '+${c.phoneNumber}',
                    style: AppFonts.sub(color: AppColors.textMuted),
                  )
                : null,
            onTap: () => _details(c),
          );
        },
      ),
    );
  }
}
