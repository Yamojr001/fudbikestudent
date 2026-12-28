import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../auth/domain/student_auth_controller.dart';

class StudentProfileData {
  const StudentProfileData({
    required this.fullName,
    required this.email,
    required this.faculty,
    required this.idNumber,
    required this.verificationStatus,
    required this.defaultPaymentMethod,
    required this.notifyArrivalAlerts,
    required this.notifyCampusNotices,
    required this.trustedContacts,
  });

  final String fullName;
  final String email;
  final String faculty;
  final String idNumber;
  final String verificationStatus;
  final PaymentMethod defaultPaymentMethod;
  final bool notifyArrivalAlerts;
  final bool notifyCampusNotices;
  final List<TrustedContact> trustedContacts;
}

final studentProfileProvider = FutureProvider<StudentProfileData>((ref) async {
  final res = await ref.watch(fudApiClientProvider).rawDio.get<Map<String, dynamic>>(
        '/student/profile',
      );
  final data = res.data!;
  final profile = (data['profile'] as Map<String, dynamic>?) ?? const {};
  final contactsRaw = (data['trustedContacts'] as List<dynamic>?) ?? const [];

  return StudentProfileData(
    fullName: (data['fullName'] as String?) ?? 'FUD Student',
    email: (data['email'] as String?) ?? '',
    faculty: (profile['faculty'] as String?) ?? 'Computing',
    idNumber: (profile['idNumber'] as String?) ?? 'Not submitted',
    verificationStatus: (profile['verificationStatus'] as String?) ?? 'PENDING',
    defaultPaymentMethod: (profile['defaultPaymentMethod'] as String?) == 'CASH'
        ? PaymentMethod.cash
        : PaymentMethod.wallet,
    notifyArrivalAlerts: (profile['notifyArrivalAlerts'] as bool?) ?? true,
    notifyCampusNotices: (profile['notifyCampusNotices'] as bool?) ?? true,
    trustedContacts: contactsRaw
        .map((e) => TrustedContact.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
});

/// Matches Stitch screen: `Student — Profile & Settings`.
class StudentProfileScreen extends ConsumerWidget {
  const StudentProfileScreen({super.key});

  Future<void> _updateSetting(WidgetRef ref, Map<String, dynamic> patch) async {
    await ref.read(fudApiClientProvider).rawDio.patch<void>('/student/settings', data: patch);
    ref.invalidate(studentProfileProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(studentProfileProvider);
    final auth = ref.watch(studentAuthProvider);

    return Scaffold(
      backgroundColor: FudColors.background,
      appBar: AppBar(
        title: Text('Profile & Settings', style: FudTypography.headlineSm()),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: FudColors.outlineVariant),
        ),
      ),
      body: profileAsync.when(
        loading: () => const FudStateView.loading(message: 'Loading profile...'),
        error: (_, _) => FudStateView.error(
          message: 'Could not load student profile.',
          onRetry: () => ref.invalidate(studentProfileProvider),
        ),
        data: (profile) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Identity Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: FudColors.primaryContainer,
                      child: Text(
                        profile.fullName.substring(0, 1).toUpperCase(),
                        style: FudTypography.headlineSm(color: FudColors.onPrimaryContainer),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(profile.fullName, style: FudTypography.titleMd()),
                          const SizedBox(height: 2),
                          Text(
                            '${profile.idNumber} • ${profile.faculty}',
                            style: FudTypography.bodySm(),
                          ),
                          const SizedBox(height: 6),
                          FudStatusBadge(
                            label: profile.verificationStatus == 'VERIFIED'
                                ? 'ID Verified'
                                : 'Verification ${profile.verificationStatus}',
                            tone: profile.verificationStatus == 'VERIFIED'
                                ? FudBadgeTone.success
                                : FudBadgeTone.warning,
                            icon: Icons.verified,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Login PIN & Biometrics (Fingerprint / Face ID)
            FudSecurityLoginCard(
              hasPin: auth.user?.hasPin ?? false,
              onPinSaved: () => ref.read(studentAuthProvider.notifier).markPinConfigured(),
            ),
            const SizedBox(height: 14),

            // Ringtone Alert Sound Toggle + Preview
            const FudRingtoneSettingsCard(
              subtitle: 'Ring audibly when your driver accepts or arrives at pickup',
            ),
            const SizedBox(height: 14),

            // Account Details
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.badge, color: FudColors.primary),
                    title: Text('Student ID & NIN', style: FudTypography.labelMd()),
                    subtitle: Text(
                      '${profile.idNumber} & photo evidence on file',
                      style: FudTypography.bodySm(),
                    ),
                  ),
                  const Divider(height: 1, color: FudColors.outlineVariant),
                  ListTile(
                    leading: const Icon(Icons.account_balance_wallet, color: FudColors.primary),
                    title: Text('Default Payment', style: FudTypography.labelMd()),
                    subtitle: Text(
                      profile.defaultPaymentMethod == PaymentMethod.wallet
                          ? 'Prepaid Campus Wallet'
                          : 'Cash on Campus',
                      style: FudTypography.bodySm(),
                    ),
                    trailing: Switch(
                      value: profile.defaultPaymentMethod == PaymentMethod.wallet,
                      activeThumbColor: FudColors.primary,
                      onChanged: (useWallet) => _updateSetting(ref, {
                        'defaultPaymentMethod': useWallet ? 'WALLET' : 'CASH',
                      }),
                    ),
                  ),
                  const Divider(height: 1, color: FudColors.outlineVariant),
                  ListTile(
                    leading: const Icon(Icons.contact_emergency, color: FudColors.primary),
                    title: Text('Emergency Contact', style: FudTypography.labelMd()),
                    subtitle: Text(
                      profile.trustedContacts.isEmpty
                          ? 'Add a trusted contact in Safety Center'
                          : '${profile.trustedContacts.first.name} • ${profile.trustedContacts.first.phone}',
                      style: FudTypography.bodySm(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Notifications
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Text('Notifications', style: FudTypography.labelMd()),
                    ),
                    CheckboxListTile(
                      value: profile.notifyArrivalAlerts,
                      activeColor: FudColors.primary,
                      title: Text('Biker arrival & trip alerts', style: FudTypography.bodyMd()),
                      onChanged: (v) {
                        if (v != null) _updateSetting(ref, {'notifyArrivalAlerts': v});
                      },
                    ),
                    CheckboxListTile(
                      value: profile.notifyCampusNotices,
                      activeColor: FudColors.primary,
                      title: Text('Campus fare & security notices', style: FudTypography.bodyMd()),
                      onChanged: (v) {
                        if (v != null) _updateSetting(ref, {'notifyCampusNotices': v});
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            const FudLegalLinksCard(),
            const SizedBox(height: 14),

            OutlinedButton.icon(
              onPressed: () async {
                final uri = Uri(scheme: 'tel', path: '+2348000000002');
                if (await canLaunchUrl(uri)) await launchUrl(uri);
              },
              icon: const Icon(Icons.support_agent, size: 18, color: FudColors.primary),
              label: Text('Support & Report a Problem', style: FudTypography.labelLg()),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 44,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: FudColors.dangerContainer,
                  foregroundColor: FudColors.onDangerContainer,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                  ),
                ),
                onPressed: () async {
                  Navigator.of(context).pop();
                  await ref.read(studentAuthProvider.notifier).logout();
                },
                icon: const Icon(Icons.logout, size: 18),
                label: Text(
                  'Log Out',
                  style: FudTypography.labelLg(color: FudColors.onDangerContainer),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
