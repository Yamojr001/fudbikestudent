import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../auth/domain/student_auth_controller.dart';
import '../../profile/presentation/student_profile_screen.dart';

/// Matches Stitch screen: `Student — Safety Center`.
class StudentSafetyScreen extends ConsumerWidget {
  const StudentSafetyScreen({super.key});

  Future<void> _addContactDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final relCtrl = TextEditingController(text: 'Family');
    final phoneCtrl = TextEditingController();

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add Trusted Contact', style: FudTypography.titleMd()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Full Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: relCtrl,
              decoration: const InputDecoration(labelText: 'Relationship (e.g. Sister)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone Number'),
            ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.trim().length < 2 || phoneCtrl.text.trim().length < 10) return;
              await ref.read(fudApiClientProvider).rawDio.post<void>(
                '/student/trusted-contacts',
                data: {
                  'name': nameCtrl.text.trim(),
                  'relationship': relCtrl.text.trim(),
                  'phone': phoneCtrl.text.trim(),
                },
              );
              if (ctx.mounted) Navigator.of(ctx).pop(true);
            },
            child: const Text('Save Contact'),
          ),
        ],
      ),
    );

    nameCtrl.dispose();
    relCtrl.dispose();
    phoneCtrl.dispose();

    if (created == true) {
      ref.invalidate(studentProfileProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(studentProfileProvider);
    final auth = ref.watch(studentAuthProvider);

    return Scaffold(
      backgroundColor: FudColors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Safety Center', style: FudTypography.headlineSm()),
            Text('Backed by FUD Security Division', style: FudTypography.bodySm()),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                backgroundColor: FudColors.surfaceVariant,
              ),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const StudentProfileScreen()),
                );
              },
              icon: const Icon(Icons.settings, size: 16, color: FudColors.primary),
              label: Text('Settings', style: FudTypography.labelSm(color: FudColors.onSurface)),
            ),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: FudColors.outlineVariant),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Emergency SOS Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: FudColors.dangerContainer,
              borderRadius: BorderRadius.circular(FudTheme.radiusMd),
              border: Border.all(color: FudColors.danger),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.emergency, color: FudColors.danger, size: 22),
                    const SizedBox(width: 8),
                    Text(
                      'Campus Security SOS',
                      style: FudTypography.titleMd(color: FudColors.onDangerContainer),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Pressing SOS alerts the FUD Security Division immediately and unlocks your live trip route for rapid response.',
                  style: FudTypography.bodySm(color: FudColors.onDangerContainer),
                ),
                const SizedBox(height: 12),
                FudSosButton(
                  label: 'Call Security Dispatch',
                  onConfirmedSos: () async {
                    final uri = Uri(scheme: 'tel', path: '+2348000000002');
                    if (await canLaunchUrl(uri)) await launchUrl(uri);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Login PIN & Biometrics (Fingerprint / Face ID) right in Safety Center
          FudSecurityLoginCard(
            hasPin: auth.user?.hasPin ?? false,
            onPinSaved: () => ref.read(studentAuthProvider.notifier).markPinConfigured(),
          ),
          const SizedBox(height: 16),

          // Trusted Contacts Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Trusted Contacts', style: FudTypography.titleMd()),
                      TextButton(
                        onPressed: () => _addContactDialog(context, ref),
                        child: Text(
                          '+ Add Contact',
                          style: FudTypography.labelSm(color: FudColors.primary),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 12, color: FudColors.outlineVariant),
                  profileAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: LinearProgressIndicator(color: FudColors.primary),
                    ),
                    error: (_, _) => Text(
                      'Could not load contacts.',
                      style: FudTypography.bodySm(),
                    ),
                    data: (profile) {
                      if (profile.trustedContacts.isEmpty) {
                        return Text(
                          'No trusted contacts added yet. Add a family member or roommate to share live trips.',
                          style: FudTypography.bodySm(),
                        );
                      }
                      return Column(
                        children: profile.trustedContacts.map((contact) {
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              '${contact.name} (${contact.relationship})',
                              style: FudTypography.labelMd(),
                            ),
                            subtitle: Text(contact.phone, style: FudTypography.bodySm()),
                            trailing: IconButton(
                              tooltip: 'Remove contact',
                              icon: const Icon(Icons.delete_outline, color: FudColors.outline),
                              onPressed: () async {
                                await ref
                                    .read(fudApiClientProvider)
                                    .rawDio
                                    .delete<void>('/student/trusted-contacts/${contact.id}');
                                ref.invalidate(studentProfileProvider);
                              },
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // How FUD Verification Works
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('How FUD Verification Works', style: FudTypography.titleMd()),
                  const SizedBox(height: 12),
                  const _SafetyExplainerRow(
                    icon: Icons.verified_user,
                    text:
                        'Every biker is screened and registered by FUD Security before taking any ride.',
                  ),
                  const SizedBox(height: 10),
                  const _SafetyExplainerRow(
                    icon: Icons.pin,
                    text:
                        'A 4-digit Trip PIN ensures you only board the exact bike matched to your order.',
                  ),
                  const SizedBox(height: 10),
                  const _SafetyExplainerRow(
                    icon: Icons.lock,
                    text:
                        'Your trip details stay private and are only opened during a reported security incident.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SafetyExplainerRow extends StatelessWidget {
  const _SafetyExplainerRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: FudColors.primary),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: FudTypography.bodySm())),
      ],
    );
  }
}
