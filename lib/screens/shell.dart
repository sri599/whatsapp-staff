import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/device_contacts.dart';
import '../core/saved_contacts_store.dart';
import '../core/theme.dart';
import '../providers/auth_provider.dart';
import '../widgets/common.dart';
import 'contacts_screen.dart';
import 'saved_contacts_screen.dart';
import 'conversations_screen.dart';
import 'profile_screen.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DeviceContacts.instance.ensureInit();
    final u = context.read<AuthProvider>().user;
    if (u != null) SavedContactsStore.instance.load(u);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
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

    final tabs = <_Tab>[
      const _Tab('Inbox', Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, ConversationsScreen()),
      const _Tab('Contacts', Icons.people_outline_rounded, Icons.people_rounded,
          ContactsHubScreen(customers: ContactsScreen(embedded: true))),
    ];
    if (!u.isStaff) {
      tabs.add(_Tab(u.isSuper ? 'Users' : 'Staff', Icons.badge_outlined, Icons.badge_rounded,
          const UsersScreen()));
    }
    tabs.add(const _Tab('Settings', Icons.settings_outlined, Icons.settings_rounded, SettingsScreen()));
    tabs.add(const _Tab('Profile', Icons.person_outline_rounded, Icons.person_rounded, ProfileScreen()));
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
  const _Tab(this.label, this.icon, this.activeIcon, this.page);
  final String label;
  final IconData icon, activeIcon;
  final Widget page;
}