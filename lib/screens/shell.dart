import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/device_contacts.dart';
import '../core/push_notifications.dart';
import '../core/saved_contacts_store.dart';
import '../core/theme.dart';
import '../providers/auth_provider.dart';
import '../widgets/common.dart';
import 'contacts_screen.dart';
import 'conversations_screen.dart';
import 'profile_screen.dart';
import 'saved_contacts_screen.dart';
import 'settings_screen.dart';
import 'users_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _i = 0;
  DateTime? _lastBack;
  List<String> _ids = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DeviceContacts.instance.ensureInit();
    final u = context.read<AuthProvider>().user;
    if (u != null) SavedContactsStore.instance.load(u);
    PushNotifications.instance.tabRequest.addListener(_onTabRequest);
    // Runs a notification tap that launched the app from a terminated state.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) PushNotifications.instance.markReady();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PushNotifications.instance.tabRequest.removeListener(_onTabRequest);
    PushNotifications.instance.markNotReady();
    super.dispose();
  }

  void _onTabRequest() {
    final id = PushNotifications.instance.tabRequest.value;
    if (id == null) return;
    final idx = _ids.indexOf(id);
    if (idx >= 0 && mounted) setState(() => _i = idx);
    PushNotifications.instance.tabRequest.value = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      // Phone visibility / assignment may have changed while in background.
      context.read<AuthProvider>().refreshUser();
      SavedContactsStore.instance.reload();
      // Force a repaint to avoid a stale/blank surface after resume.
      setState(() {});
      WidgetsBinding.instance.scheduleForcedFrame();
    }
  }

  void _onBack(bool didPop, Object? result) {
    if (didPop) return;
    if (_i != 0) {
      setState(() => _i = 0);
      return;
    }
    final now = DateTime.now();
    if (_lastBack == null || now.difference(_lastBack!) > const Duration(seconds: 2)) {
      _lastBack = now;
      toast(context, 'Press back again to exit');
      return;
    }
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final u = auth.user;
    if (u == null) return const SizedBox.shrink();
    if (auth.isUnassigned) return const _Unassigned();

    final tabs = <_Tab>[
      const _Tab('inbox', 'Inbox', Icons.chat_bubble_outline_rounded,
          Icons.chat_bubble_rounded, ConversationsScreen()),
      const _Tab('contacts', 'Contacts', Icons.people_outline_rounded, Icons.people_rounded,
          ContactsHubScreen(customers: ContactsScreen(embedded: true))),
      if (u.isAdmin)
        const _Tab('users', 'Staff', Icons.badge_outlined, Icons.badge_rounded, UsersScreen()),
      const _Tab('settings', 'Settings', Icons.settings_outlined, Icons.settings_rounded,
          SettingsScreen()),
      const _Tab('profile', 'Profile', Icons.person_outline_rounded, Icons.person_rounded,
          ProfileScreen()),
    ];
    _ids = [for (final t in tabs) t.id];
    final idx = _i.clamp(0, tabs.length - 1);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onBack,
      child: Scaffold(
        body: IndexedStack(index: idx, children: [for (final t in tabs) t.page]),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.border, width: 1)),
          ),
          child: NavigationBar(
            selectedIndex: idx,
            backgroundColor: AppColors.surface,
            indicatorColor: AppColors.green200,
            height: 66,
            onDestinationSelected: (v) => setState(() => _i = v),
            destinations: [
              for (final t in tabs)
                NavigationDestination(
                  icon: Icon(t.icon, color: AppColors.textMuted, size: 22),
                  selectedIcon: Icon(t.activeIcon, color: AppColors.green900, size: 22),
                  label: t.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab {
  const _Tab(this.id, this.label, this.icon, this.activeIcon, this.page);
  final String id, label;
  final IconData icon, activeIcon;
  final Widget page;
}

/// Staff whose admin is missing: they cannot use the team inbox until a
/// super admin assigns them to an active admin.
class _Unassigned extends StatefulWidget {
  const _Unassigned();
  @override
  State<_Unassigned> createState() => _UnassignedState();
}

class _UnassignedState extends State<_Unassigned> {
  bool _busy = false;

  Future<void> _recheck() async {
    setState(() => _busy = true);
    await context.read<AuthProvider>().refreshUser();
    if (!mounted) return;
    setState(() => _busy = false);
    if (context.read<AuthProvider>().isUnassigned) {
      toast(context, 'Still not assigned to a team', error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(
                      color: AppColors.card, shape: BoxShape.circle),
                  child: const Icon(Icons.group_off_outlined,
                      size: 36, color: AppColors.textLight),
                ),
                const SizedBox(height: 16),
                Text('Account not assigned', style: AppFonts.h1()),
                const SizedBox(height: 8),
                Text(
                  'Your account is not linked to a team admin yet. Ask a super admin to assign you, then check again.',
                  textAlign: TextAlign.center,
                  style: AppFonts.body(color: AppColors.textMuted).copyWith(height: 1.5),
                ),
                const SizedBox(height: 24),
                PrimaryButton(
                  label: 'Check again',
                  icon: Icons.refresh_rounded,
                  loading: _busy,
                  onPressed: _recheck,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => context.read<AuthProvider>().logout(),
                  child: const Text('Sign out'),
                ),
              ]),
            ),
          ),
        ),
      );
}
