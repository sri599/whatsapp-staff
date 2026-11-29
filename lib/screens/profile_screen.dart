import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_config.dart';
import '../core/theme.dart';
import '../providers/auth_provider.dart';
import '../widgets/common.dart';
import 'notification_settings_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final u = auth.user;
    if (u == null) return const SizedBox.shrink();

    Widget tile(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.green800, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppFonts.caption(color: AppColors.textMuted)),
                    const SizedBox(height: 2),
                    Text(value, style: AppFonts.bodyMedium(color: AppColors.textDark)),
                  ],
                ),
              ),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text('Profile', style: AppFonts.h1())),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Center(child: Avatar(u.name, radius: 42)),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  u.name,
                  style: AppFonts.h1(color: AppColors.textDark),
                ),
              ),
              const SizedBox(height: 8),
              Center(child: RolePill(u.role)),
              const SizedBox(height: 28),
              Card(
                child: Column(
                  children: [
                    tile(Icons.mail_outline_rounded, 'Email Address', u.email),
                    const Divider(indent: 60),
                    if (u.isStaff) ...[
                      tile(
                        Icons.phone_outlined,
                        'Customer Phone Numbers',
                        u.canViewCustomerPhone ? 'Visible' : 'Hidden',
                      ),
                      const Divider(indent: 60),
                    ],
                    tile(Icons.dns_rounded, 'Server API URL', AppConfig.apiBaseUrl),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.notifications_none_rounded,
                        color: AppColors.green800, size: 20),
                  ),
                  title: Text('Push notifications', style: AppFonts.bodyMedium()),
                  subtitle: Text('Manage notifications on your devices',
                      style: AppFonts.caption(color: AppColors.textMuted)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.danger, width: 1),
                  minimumSize: const Size.fromHeight(50),
                ),
                icon: const Icon(Icons.logout_rounded, size: 20),
                label: const Text('Sign Out'),
                onPressed: () async {
                  if (await confirm(context, 'Sign out?', 'You will need to sign in again.',
                      action: 'Sign out')) {
                    await auth.logout();
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
