import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../../services/app_mode.dart';
import '../../services/credits_service.dart';
import '../../services/media_service.dart';

/// Settings doubles as the trust surface: data deletion and support are
/// one tap away. The incumbents' listings literally say "data can't be
/// deleted": ours says the opposite, in-app, working.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _deleteMyData(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete everything?'),
        content: const Text(
          'Your photos, designs and remaining credits will be '
          'permanently deleted. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    if (ref.read(appModeProvider) == AppMode.demo) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Demo mode: nothing stored.')),
      );
      return;
    }
    try {
      await FirebaseFunctions.instance.httpsCallable('deleteMyData').call();
      await FirebaseAuth.instance.signOut();
      messenger.showSnackBar(
        const SnackBar(content: Text('All your data has been deleted.')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Deletion failed, contact support: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final credits = ref.watch(creditBalanceProvider);

    Widget section(String title, List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
              child: Text(
                title.toUpperCase(),
                style: TextStyle(
                  fontSize: 12,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            Card(
              margin: EdgeInsets.zero,
              child: Column(children: children),
            ),
          ],
        );

    Widget row({
      required IconData icon,
      required String title,
      String? subtitle,
      required VoidCallback onTap,
      Color? color,
    }) =>
        ListTile(
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: (color ?? scheme.primary).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: color ?? scheme.primary),
          ),
          title: Text(title),
          subtitle: subtitle != null
              ? Text(subtitle, style: const TextStyle(fontSize: 12))
              : null,
          trailing:
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
          onTap: onTap,
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          // Credits card: the one thing users check here most.
          Card(
            margin: EdgeInsets.zero,
            color: scheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome, color: scheme.primary, size: 28),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${credits.valueOrNull ?? "·"} designs left',
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(color: scheme.onPrimaryContainer),
                        ),
                        Text(
                          'Credits never expire',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onPrimaryContainer
                                .withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => context.push('/paywall'),
                    child: const Text('Get more'),
                  ),
                ],
              ),
            ),
          ),

          section('Support', [
            row(
              icon: Icons.mail_outline,
              title: 'Contact support',
              subtitle: 'We answer fast. Real humans.',
              onTap: () => launchUrl(
                Uri.parse(
                  'mailto:${RenestConfig.supportEmail}?subject=Renest%20support',
                ),
              ),
            ),
          ]),

          section('Legal', [
            row(
              icon: Icons.privacy_tip_outlined,
              title: 'Privacy policy',
              onTap: () => launchUrl(
                Uri.parse(RenestConfig.privacyPolicyUrl),
                mode: LaunchMode.externalApplication,
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            row(
              icon: Icons.description_outlined,
              title: 'Terms of service',
              onTap: () => launchUrl(
                Uri.parse(RenestConfig.termsUrl),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ]),

          section('Your data', [
            const _AutoSaveTile(),
            Divider(height: 1, color: scheme.outlineVariant),
            row(
              icon: Icons.delete_outline,
              title: 'Delete my data',
              subtitle: 'Photos, designs and account. Immediate.',
              color: scheme.error,
              onTap: () => _deleteMyData(context, ref),
            ),
          ]),

          section('About', [
            row(
              icon: Icons.info_outline,
              title: 'About Renest',
              subtitle: 'Version 1.0.0',
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'Renest',
                applicationVersion: '1.0.0',
                children: const [
                  Text(
                    'AI room design that keeps your actual room. '
                    'Designs are AI-generated and may not be perfectly '
                    'accurate. Visualize before you buy.',
                  ),
                ],
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

/// Auto-save toggle: on by default, loaded from prefs.
class _AutoSaveTile extends StatefulWidget {
  const _AutoSaveTile();

  @override
  State<_AutoSaveTile> createState() => _AutoSaveTileState();
}

class _AutoSaveTileState extends State<_AutoSaveTile> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    MediaService.autoSaveEnabled().then((v) {
      if (mounted) setState(() => _enabled = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SwitchListTile(
      secondary: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.download_outlined, size: 20, color: scheme.primary),
      ),
      title: const Text('Auto-save designs'),
      subtitle: const Text(
        'Every design lands in Photos automatically',
        style: TextStyle(fontSize: 12),
      ),
      value: _enabled ?? true,
      onChanged: (v) {
        setState(() => _enabled = v);
        MediaService.setAutoSave(v);
      },
    );
  }
}
