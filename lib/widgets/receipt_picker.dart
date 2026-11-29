import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/contact_utils.dart';
import '../core/saved_contacts_store.dart';
import '../core/theme.dart';
import 'common.dart';

class _R {
  _R(this.name, this.phone);
  final String name, phone; // phone = digits only
  String get key => PhoneUtils.key(phone);
}

/// Checkbox picker over saved contacts + customers. Pops List<String> of
/// digits-only numbers (selected + any [initial] numbers not in the list).
class RecipientPickerScreen extends StatefulWidget {
  const RecipientPickerScreen({super.key, this.initial = const {}, this.max = 100});
  final Set<String> initial;
  final int max;

  @override
  State<RecipientPickerScreen> createState() => _RecipientPickerScreenState();
}

class _RecipientPickerScreenState extends State<RecipientPickerScreen> {
  final _q = TextEditingController();
  List<_R> _all = [];
  final _sel = <String>{}; // keys
  List<String> _extras = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final byKey = <String, _R>{};
      var saved = SavedContactsStore.instance.items;
      if (saved.isEmpty) saved = await SavedContactsStore.fetchAll();
      for (final c in saved) {
        final r = _R(c.name, c.phoneNumber);
        if (r.key.length >= 7) byKey[r.key] = r;
      }
      String? cursor;
      for (var i = 0; i < 20; i++) {
        final p = await ApiService.instance.contacts(after: cursor, limit: 50);
        for (final c in p.items) {
          final ph = c.phoneNumber;
          if (ph == null || ph.isEmpty) continue;
          final r = _R(c.displayName, ph.replaceAll(RegExp(r'\D'), ''));
          if (r.key.length >= 7) byKey.putIfAbsent(r.key, () => r);
        }
        cursor = p.nextCursor;
        if (cursor == null) break;
      }
      final list = byKey.values.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      final keys = list.map((e) => e.key).toSet();
      final extras = <String>[];
      for (final n in widget.initial) {
        final k = PhoneUtils.key(n);
        if (keys.contains(k)) {
          _sel.add(k);
        } else {
          extras.add(n);
        }
      }
      if (!mounted) return;
      setState(() {
        _all = list;
        _extras = extras;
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

  int get _cap => widget.max - _extras.length;

  List<_R> get _filtered {
    final q = _q.text.trim().toLowerCase();
    if (q.isEmpty) return _all;
    final qd = q.replaceAll(RegExp(r'\D'), '');
    return _all
        .where((r) =>
    r.name.toLowerCase().contains(q) ||
        (qd.isNotEmpty && r.phone.contains(qd)))
        .toList();
  }

  void _toggle(_R r) {
    setState(() {
      if (!_sel.remove(r.key)) {
        if (_sel.length >= _cap) {
          toast(context, 'Maximum ${widget.max} recipients', error: true);
          return;
        }
        _sel.add(r.key);
      }
    });
  }

  void _toggleAll() {
    final list = _filtered;
    final allSel = list.isNotEmpty && list.every((r) => _sel.contains(r.key));
    setState(() {
      if (allSel) {
        _sel.removeAll(list.map((r) => r.key));
      } else {
        for (final r in list) {
          if (_sel.length >= _cap) {
            toast(context, 'Limit of ${widget.max} reached', error: true);
            break;
          }
          _sel.add(r.key);
        }
      }
    });
  }

  void _done() {
    final out = <String>[
      ..._extras,
      for (final r in _all)
        if (_sel.contains(r.key)) r.phone,
    ];
    Navigator.pop(context, out);
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    final allSel = list.isNotEmpty && list.every((r) => _sel.contains(r.key));
    final someSel = list.any((r) => _sel.contains(r.key));
    return Scaffold(
      appBar: AppBar(title: Text('Select Recipients', style: AppFonts.h1())),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorState(_error!, onRetry: _load)
          : Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(
              hintText: 'Search name or number',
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
        CheckboxListTile(
          tristate: true,
          value: allSel ? true : (someSel ? null : false),
          onChanged: list.isEmpty ? null : (_) => _toggleAll(),
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: AppColors.green800,
          title: Text('Select all (${list.length})',
              style: AppFonts.bodyMedium()),
          secondary: Text('${_sel.length + _extras.length}/${widget.max}',
              style: AppFonts.caption()),
        ),
        const Divider(),
        Expanded(
          child: list.isEmpty
              ? const EmptyState('No contacts found.',
              icon: Icons.search_off_rounded)
              : ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) {
              final r = list[i];
              return CheckboxListTile(
                value: _sel.contains(r.key),
                onChanged: (_) => _toggle(r),
                activeColor: AppColors.green800,
                controlAffinity: ListTileControlAffinity.leading,
                secondary: Avatar(r.name, radius: 20),
                title: Text(r.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.style(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark)),
                subtitle: Text(PhoneUtils.format(r.phone) ?? r.phone,
                    style: AppFonts.sub()),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: PrimaryButton(
              label: 'Done (${_sel.length + _extras.length})',
              icon: Icons.check_rounded,
              onPressed: _done,
            ),
          ),
        ),
      ]),
    );
  }
}