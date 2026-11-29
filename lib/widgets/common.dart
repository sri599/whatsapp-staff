import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/api_client.dart';
import '../core/theme.dart';

void toast(BuildContext c, String m, {bool error = false}) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(
          error ? Icons.error_outline : Icons.check_circle_outline,
          color: Colors.white,
          size: 20,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            m,
            style: AppFonts.body(color: Colors.white),
          ),
        ),
      ]),
      backgroundColor: error ? AppColors.danger : AppColors.green800,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 3),
    ));
}

String errMsg(Object e) =>
    e is ApiException ? e.message : 'Something went wrong, try again';

String fmtTime(DateTime? d) {
  if (d == null) return '';
  final now = DateTime.now();
  if (d.year == now.year && d.month == now.month && d.day == now.day) {
    return DateFormat.jm().format(d);
  }
  if (now.difference(d).inDays < 7) return DateFormat.E().format(d);
  return DateFormat('d MMM yy').format(d);
}

/// Error message, or null if allowed (16 MB overall, images 5 MB).
String? validateAttachment(PlatformFile f) {
  if (f.size > 16 * 1024 * 1024) return 'File is larger than 16 MB';
  final ext = (f.extension ?? '').toLowerCase();
  if (['jpg', 'jpeg', 'png'].contains(ext) && f.size > 5 * 1024 * 1024) {
    return 'Images must be 5 MB or smaller';
  }
  return null;
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.radius = 22});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = name.trim();
    final isNumber = t.startsWith('+') || RegExp(r'^\d').hasMatch(t);
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.green200,
            AppColors.green400.withValues(alpha: 0.6),
          ],
        ),
        border: Border.all(
          color: AppColors.surface,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: isNumber
          ? Icon(Icons.person, size: radius * 1.1, color: AppColors.green900)
          : Text(
              t.isEmpty ? '?' : t[0].toUpperCase(),
              style: AppFonts.style(
                fontSize: radius * 0.8,
                fontWeight: FontWeight.w700,
                color: AppColors.green900,
              ),
            ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.color = AppColors.green800, this.bg});
  final String label;
  final Color color;
  final Color? bg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg ?? color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: AppFonts.style(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
            letterSpacing: 0.2,
          ),
        ),
      );
}

class RolePill extends StatelessWidget {
  const RolePill(this.role, {super.key});
  final String role;

  @override
  Widget build(BuildContext context) {
    String label;
    Color color;
    Color bg;

    switch (role) {
      case 'superadmin':
        label = 'Super admin';
        color = AppColors.green900;
        bg = AppColors.lime;
        break;
      case 'admin':
        label = 'Admin';
        color = AppColors.green800;
        bg = AppColors.green200;
        break;
      default:
        label = 'Staff';
        color = AppColors.textMuted;
        bg = AppColors.surfaceVariant;
    }

    return Pill(label, color: color, bg: bg);
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.inbox_outlined, this.action});
  final String text;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: AppColors.card,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 36, color: AppColors.textLight),
              ),
              const SizedBox(height: 16),
              Text(
                text,
                textAlign: TextAlign.center,
                style: AppFonts.body(color: AppColors.textMuted).copyWith(height: 1.5),
              ),
              if (action != null) ...[
                const SizedBox(height: 20),
                action!,
              ],
            ],
          ),
        ),
      );
}

class ErrorState extends StatelessWidget {
  const ErrorState(this.message, {super.key, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.cloud_off_rounded, size: 36, color: AppColors.danger),
              ),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: AppFonts.body(color: AppColors.textMuted).copyWith(height: 1.4),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 50,
        child: ElevatedButton(
          onPressed: loading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.green800,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 18),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      label,
                      style: AppFonts.h3(color: Colors.white),
                    ),
                  ],
                ),
        ),
      );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String body, {
  String action = 'Confirm',
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: action == 'Delete' || action == 'Sign out'
                  ? AppColors.danger.withValues(alpha: 0.1)
                  : AppColors.green200,
              shape: BoxShape.circle,
            ),
            child: Icon(
              action == 'Delete' || action == 'Sign out'
                  ? Icons.warning_amber_rounded
                  : Icons.help_outline_rounded,
              color: action == 'Delete' || action == 'Sign out'
                  ? AppColors.danger
                  : AppColors.green900,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(title, style: AppFonts.h2())),
        ],
      ),
      content: Text(body, style: AppFonts.body(color: AppColors.textMuted)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogCtx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: action == 'Delete' || action == 'Sign out'
                ? AppColors.danger
                : AppColors.green800,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            minimumSize: const Size(80, 40),
          ),
          onPressed: () => Navigator.pop(dialogCtx, true),
          child: Text(action, style: AppFonts.style(fontWeight: FontWeight.w600, color: Colors.white)),
        ),
      ],
    ),
  );
  return r == true;
}
