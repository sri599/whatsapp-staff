import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/push_notifications.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Per-device push settings. Turning one device off never affects the others.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  final _svc = ApiService.instance;
  final _push = PushNotifications.instance;
  List<PushDevice> _devices = [];
  String? _thisId, _error;
  bool _loading = true, _busy = false;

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
      await _push.refreshPermission();
      _thisId = await _push.currentDeviceId();
      final d = await _svc.pushDevices();
      if (mounted) {
        setState(() {
          _devices = d;
          _loading = false;
          _error = null;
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

  Future<void> _toggleThis(bool v) async {
    setState(() => _busy = true);
    final err = await _push.setEnabled(v);
    if (mounted) {
      if (err != null) toast(context, err, error: true);
      setState(() => _busy = false);
      await _load(silent: true);
    }
  }

  Future<void> _toggleOther(PushDevice d, bool v) async {
    setState(() => _busy = true);
    try {
      await _svc.setDeviceEnabled(d.id, v);
    } on ApiException catch (e) {
      if (mounted) {
        toast(context,
            e.statusCode == 503 ? 'Push notifications are not configured on the server yet.' : e.message,
            error: true);
      }
    }
    if (mounted) {
      setState(() => _busy = false);
      await _load(silent: true);
    }
  }

  Future<void> _remove(PushDevice d) async {
    final ok = await confirm(context, 'Remove device',
        'This device will stop receiving notifications until it signs in again.',
        action: 'Delete');
    if (!ok || !mounted) return;
    try {
      await _svc.unregisterDevice(d.id);
      if (mounted) {
        toast(context, 'Device removed');
        _load(silent: true);
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Notifications', style: AppFonts.h1())),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ErrorState(_error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: () => _load(silent: true),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 540),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                        children: [
                          if (!_push.osPermissionGranted)
                            Container(
                              margin: const EdgeInsets.only(bottom: 14),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.warning.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(children: [
                                const Icon(Icons.notifications_off_outlined,
                                    color: AppColors.warning, size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Notifications are blocked for this app in your phone settings. '
                                    'Allow them there, then come back and turn them on.',
                                    style: AppFonts.body(color: AppColors.textDark)
                                        .copyWith(fontSize: 13),
                                  ),
                                ),
                              ]),
                            ),
                          Card(
                            child: SwitchListTile(
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                              title: Text('Notifications on this device',
                                  style: AppFonts.bodyMedium()),
                              subtitle: Text(
                                'New messages, failed deliveries, status and account changes.',
                                style: AppFonts.caption(color: AppColors.textMuted),
                              ),
                              value: _push.enabled,
                              activeThumbColor: Colors.white,
                              activeTrackColor: AppColors.green800,
                              onChanged: _busy ? null : _toggleThis,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
                            child: Text(
                              'Notifications never include message text or phone numbers. '
                              'Open the app to read the details.',
                              style: AppFonts.caption(color: AppColors.textMuted),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 12, bottom: 8, left: 4),
                            child: Text('Your registered devices',
                                style: AppFonts.h3(color: AppColors.textDark)),
                          ),
                          if (_devices.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text('No devices registered yet.',
                                  style: AppFonts.sub(color: AppColors.textMuted)),
                            )
                          else
                            Card(
                              child: Column(children: [
                                for (var i = 0; i < _devices.length; i++) ...[
                                  if (i > 0) const Divider(indent: 16),
                                  _deviceTile(_devices[i]),
                                ],
                              ]),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
    );
  }

  Widget _deviceTile(PushDevice d) {
    final mine = d.id == _thisId;
    final label = d.platform == 'ios' ? 'iPhone / iPad' : 'Android device';
    final when = d.lastRegisteredAt == null
        ? ''
        : 'Last active ${DateFormat('d MMM y, h:mm a').format(d.lastRegisteredAt!.toLocal())}';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Icon(d.platform == 'ios' ? Icons.phone_iphone_rounded : Icons.phone_android_rounded,
          color: AppColors.green800),
      title: Row(children: [
        Flexible(child: Text(label, style: AppFonts.bodyMedium())),
        if (mine) ...[const SizedBox(width: 8), const Pill('This device')],
      ]),
      subtitle: when.isEmpty ? null : Text(when, style: AppFonts.caption(color: AppColors.textMuted)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (!mine)
          IconButton(
            tooltip: 'Remove device',
            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 20),
            onPressed: _busy ? null : () => _remove(d),
          ),
        Switch(
          value: mine ? _push.enabled : d.enabled,
          activeThumbColor: Colors.white,
          activeTrackColor: AppColors.green800,
          onChanged: _busy ? null : (v) => mine ? _toggleThis(v) : _toggleOther(d, v),
        ),
      ]),
    );
  }
}
