import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';

final studentTripHistoryProvider = FutureProvider<List<TripModel>>((ref) {
  return ref.watch(fudApiClientProvider).getTripHistory();
});

/// Matches Stitch screen: `Student — Trip History & Receipts`.
class StudentHistoryScreen extends ConsumerWidget {
  const StudentHistoryScreen({super.key});

  Future<void> _showRateRiderSheet(
    BuildContext context,
    WidgetRef ref,
    TripModel trip,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FudColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(FudTheme.radiusMd)),
      ),
      builder: (_) => FudRateRiderSheet(
        riderName: trip.bikerName ?? 'Verified FUD Biker',
        plateNumber: trip.bikerPlate,
        routeLabel: '${trip.pickupLabel} → ${trip.dropoffLabel}',
        onSubmit: (rating, note) async {
          await ref.read(fudApiClientProvider).rateTrip(
                tripId: trip.id,
                rating: rating,
                note: note,
              );
          ref.invalidate(studentTripHistoryProvider);
        },
      ),
    );
  }

  void _showReceipt(BuildContext context, TripModel trip) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FudColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => FudTripReceiptSheet(trip: trip, isBikerView: false),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(studentTripHistoryProvider);

    return Scaffold(
      backgroundColor: FudColors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your Trips', style: FudTypography.headlineSm()),
            Text(
              'Fixed campus zone fares — zero hidden student charges',
              style: FudTypography.bodySm(),
            ),
          ],
        ),
        actions: [
          historyAsync.maybeWhen(
            data: (trips) => Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: FudStatusBadge(
                  label: '${trips.length} Rides',
                  tone: FudBadgeTone.primary,
                ),
              ),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: FudColors.outlineVariant),
        ),
      ),
      body: historyAsync.when(
        loading: () => const FudStateView.loading(message: 'Loading trip receipts...'),
        error: (_, _) => FudStateView.error(
          message: 'Could not load your ride history.',
          onRetry: () => ref.invalidate(studentTripHistoryProvider),
        ),
        data: (trips) {
          if (trips.isEmpty) {
            return const FudStateView.empty(
              title: 'No trips taken yet',
              message:
                  'Your completed FUD Campus Bike rides and digital receipts will appear here.',
            );
          }

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(studentTripHistoryProvider),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: trips.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final trip = trips[index];
                final isCancelled = trip.status == TripStatus.cancelled;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    trip.createdAt.toLocal().toString().substring(0, 16),
                                    style: FudTypography.labelSm(
                                      color: index == 0
                                          ? FudColors.primary
                                          : FudColors.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${trip.pickupLabel} → ${trip.dropoffLabel}',
                                    style: FudTypography.titleMd(),
                                  ),
                                ],
                              ),
                            ),
                            NairaText(
                              kobo: isCancelled ? 0 : trip.fareKobo,
                              style: FudTypography.metricMd(),
                            ),
                          ],
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Divider(height: 1, color: FudColors.outlineVariant),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  isCancelled ? Icons.cancel : Icons.check_circle,
                                  size: 16,
                                  color: isCancelled ? FudColors.outline : FudColors.success,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  isCancelled
                                      ? 'Cancelled before pickup'
                                      : '${trip.bikerName ?? 'Verified Biker'} • ${trip.bikerPlate ?? 'FUD'}',
                                  style: FudTypography.bodySm(),
                                ),
                              ],
                            ),
                            if (!isCancelled)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (trip.studentRating != null)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.star_rounded,
                                            size: 16,
                                            color: FudColors.accent,
                                          ),
                                          const SizedBox(width: 2),
                                          Text(
                                            '${trip.studentRating}/5',
                                            style: FudTypography.labelSm(
                                              color: FudColors.onSurface,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else if (trip.status == TripStatus.completed)
                                    TextButton(
                                      onPressed: () =>
                                          _showRateRiderSheet(context, ref, trip),
                                      child: Text(
                                        'Rate Rider',
                                        style: FudTypography.labelSm(
                                          color: FudColors.accent,
                                        ),
                                      ),
                                    ),
                                  TextButton(
                                    onPressed: () => _showReceipt(context, trip),
                                    child: Text(
                                      'Receipt',
                                      style: FudTypography.labelSm(color: FudColors.primary),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
