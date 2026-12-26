import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../domain/student_active_trip_controller.dart';

/// Matches Stitch screen: `Student — Biker Found & Live Trip`
/// Displays live approach/in-progress map with motion trail, ETA, prominent 4-digit Trip PIN,
/// verified biker card + call button, Share Trip, pre-pickup Cancel, and always-reachable confirmed SOS.
class StudentLiveTripScreen extends ConsumerWidget {
  const StudentLiveTripScreen({
    super.key,
    this.useNetworkMapTiles = true,
  });

  final bool useNetworkMapTiles;

  String _statusLabel(TripStatus status) {
    return switch (status) {
      TripStatus.requested || TripStatus.matching => 'Finding nearby verified biker...',
      TripStatus.assigned => 'Biker arriving',
      TripStatus.arrived => 'Biker arrived at pickup',
      TripStatus.inProgress => 'Ride in progress',
      TripStatus.completed => 'Trip completed',
      TripStatus.cancelled => 'Trip cancelled',
    };
  }

  Future<void> _callPhone(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tripState = ref.watch(studentActiveTripProvider);
    final controller = ref.read(studentActiveTripProvider.notifier);
    final trip = tripState.activeTrip;

    if (trip == null) {
      return const SizedBox.shrink();
    }

    final etaMinutes = tripState.liveBikerLocation?.etaMinutes ?? trip.estMinutes;
    final canCancel = trip.status == TripStatus.matching ||
        trip.status == TripStatus.assigned ||
        trip.status == TripStatus.arrived;

    return Scaffold(
      backgroundColor: FudColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Live Tracking Map + Top Status Pill & Always-Reachable Confirmed SOS
            Expanded(
              flex: 5,
              child: Stack(
                children: [
                  FudCampusMap(
                    useNetworkTiles: useNetworkMapTiles,
                    initialCenter: LatLng(trip.pickupLat, trip.pickupLng),
                    pickupPoint: LatLng(trip.pickupLat, trip.pickupLng),
                    dropoffPoint: LatLng(trip.dropoffLat, trip.dropoffLng),
                    liveBikerLocation: tripState.liveBikerLocation,
                    motionTrail: tripState.liveTrail,
                    routePhase: trip.status == TripStatus.inProgress
                        ? CampusRoutePhase.inProgressTrip
                        : CampusRoutePhase.approachingPickup,
                  ),
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: FudColors.surface,
                              borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                              border: Border.all(color: FudColors.outlineVariant),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: const BoxDecoration(
                                    color: FudColors.success,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    _statusLabel(trip.status),
                                    style: FudTypography.labelMd(),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FudSosButton(
                          label: 'SOS',
                          compact: true,
                          onConfirmedSos: controller.sendConfirmedSos,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Bottom Sheet: ETA + 4-Digit Trip PIN + Verified Biker + Actions
            Expanded(
              flex: 6,
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: FudColors.surface,
                  border: Border(top: BorderSide(color: FudColors.outlineVariant)),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (tripState.sosAlertSent) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: FudColors.dangerContainer,
                            borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                            border: Border.all(color: FudColors.danger),
                          ),
                          child: Text(
                            'SOS Sent: FUD Security Division has been alerted and your live route is unlocked for response.',
                            style: FudTypography.labelSm(color: FudColors.onDangerContainer),
                          ),
                        ),
                      ],

                      if (tripState.errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: FudColors.warningContainer,
                            borderRadius: BorderRadius.circular(FudTheme.radiusSm),
                            border: Border.all(color: FudColors.warning),
                          ),
                          child: Text(
                            tripState.errorMessage!,
                            style: FudTypography.bodySm(color: FudColors.onWarningContainer),
                          ),
                        ),
                      ],

                      // In-Progress Ride Banner (PIN hidden once picked up) OR Pre-Pickup ETA + 4-Digit PIN Row
                      if (trip.status == TripStatus.inProgress) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: FudColors.primaryContainer,
                            borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                            border: Border.all(color: FudColors.primary, width: 1.4),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: FudColors.primary,
                                  borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                                ),
                                child: const Icon(
                                  Icons.two_wheeler,
                                  color: FudColors.onPrimary,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'On Trip — Heading to ${trip.dropoffLabel}',
                                      style: FudTypography.labelLg(
                                        color: FudColors.onPrimaryContainer,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Live route tracking active until drop-off',
                                      style: FudTypography.bodySm(
                                        color: FudColors.onPrimaryContainer,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'Drop-off',
                                    style: FudTypography.labelSm(
                                      color: FudColors.onPrimaryContainer,
                                    ),
                                  ),
                                  Text(
                                    '$etaMinutes min',
                                    style: FudTypography.metricMd(color: FudColors.primary),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: FudColors.background,
                                  borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                                  border: Border.all(color: FudColors.outlineVariant),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Arriving in', style: FudTypography.labelSm()),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$etaMinutes min',
                                      style: FudTypography.metricLg(color: FudColors.primary),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: FudColors.accentContainer,
                                  borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                                  border: Border.all(color: FudColors.accent),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Your Trip PIN',
                                      style: FudTypography.labelSm(
                                        color: FudColors.onAccentContainer,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      trip.pinCode ?? '----',
                                      style: FudTypography.metricLg(
                                        color: FudColors.onAccentContainer,
                                      ).copyWith(letterSpacing: 3),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Read this 4-digit PIN to your biker before starting the ride.',
                          style: FudTypography.bodySm(),
                        ),
                      ],
                      const SizedBox(height: 14),

                      // Verified Biker Card (or Matching indicator)
                      if (trip.biker != null)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: FudColors.primaryContainer,
                                  child: Text(
                                    (trip.biker!.fullName ?? 'B').substring(0, 1).toUpperCase(),
                                    style: FudTypography.titleMd(
                                      color: FudColors.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        trip.biker!.fullName ?? 'Verified FUD Biker',
                                        style: FudTypography.titleMd(),
                                      ),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          const FudStatusBadge(
                                            label: 'Verified',
                                            tone: FudBadgeTone.success,
                                            icon: Icons.verified,
                                          ),
                                          if (trip.biker!.plateNumber != null)
                                            Text(
                                              trip.biker!.plateNumber!,
                                              style: FudTypography.labelMd(),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                if (trip.biker!.phone != null)
                                  SizedBox(
                                    width: 44,
                                    height: 44,
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: FudColors.primary,
                                        foregroundColor: FudColors.onPrimary,
                                        padding: EdgeInsets.zero,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                                        ),
                                      ),
                                      onPressed: () => _callPhone(trip.biker!.phone!),
                                      child: const Icon(Icons.call, size: 20),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        )
                      else
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                const FudBikeLoader(width: 60, height: 30),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Notifying nearby FUD Security-verified bikers...',
                                    style: FudTypography.bodyMd(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),

                      // Route & Fixed Fare Bar
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: FudColors.background,
                          borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                          border: Border.all(color: FudColors.outlineVariant),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${trip.pickupLabel} → ${trip.dropoffLabel}',
                                    style: FudTypography.labelMd(),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    trip.paymentMethod == PaymentMethod.wallet
                                        ? 'Campus Wallet • Fixed fare'
                                        : 'Cash • Pay exact fixed fare',
                                    style: FudTypography.bodySm(),
                                  ),
                                ],
                              ),
                            ),
                            NairaText(kobo: trip.fareKobo, style: FudTypography.metricMd()),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      if (trip.status == TripStatus.assigned ||
                          trip.status == TripStatus.arrived) ...[
                        SizedBox(
                          height: 44,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: tripState.remindCooldownSeconds > 0
                                  ? FudColors.surfaceVariant
                                  : FudColors.accent,
                              foregroundColor: tripState.remindCooldownSeconds > 0
                                  ? FudColors.onSurfaceVariant
                                  : FudColors.onAccent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                              ),
                            ),
                            onPressed: (tripState.isSendingReminder ||
                                    tripState.remindCooldownSeconds > 0)
                                ? null
                                : () async {
                                    final sent = await controller.sendBikerReminder();
                                    if (!context.mounted || !sent) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Reminder sent — your biker has been alerted.',
                                        ),
                                      ),
                                    );
                                  },
                            icon: tripState.isSendingReminder
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.notifications_active_outlined, size: 18),
                            label: Text(
                              tripState.remindCooldownSeconds > 0
                                  ? 'Reminder Sent (${tripState.remindCooldownSeconds}s)'
                                  : 'Remind Biker',
                              style: FudTypography.labelMd(
                                color: tripState.remindCooldownSeconds > 0
                                    ? FudColors.onSurfaceVariant
                                    : FudColors.onAccent,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],

                      // Share Trip + Confirmed Security SOS
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 44,
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  final token = trip.shareToken ?? trip.id;
                                  Clipboard.setData(
                                    ClipboardData(
                                      text: 'Live FUD Bike trip: /trips/share/$token',
                                    ),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Live trip share link copied for trusted contacts.'),
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.share_location,
                                  size: 18,
                                  color: FudColors.primary,
                                ),
                                label: Text('Share Trip', style: FudTypography.labelMd()),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FudSosButton(
                              label: 'Security SOS',
                              onConfirmedSos: controller.sendConfirmedSos,
                            ),
                          ),
                        ],
                      ),

                      if (canCancel) ...[
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: () => controller.cancelCurrentTrip(
                            reason: 'Cancelled by student before pickup',
                          ),
                          child: Text(
                            'Cancel Ride (₦0 fee)',
                            style: FudTypography.labelMd(color: FudColors.danger),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
