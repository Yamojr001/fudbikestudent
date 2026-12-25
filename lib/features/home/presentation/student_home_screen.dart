import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:latlong2/latlong.dart';
import '../domain/student_home_controller.dart';

/// Matches Stitch screen: `Student — Home & Ride Request`
/// Plus Technical Guide Section 10 upgrades:
/// - Editable GPS Pickup field (indoor GPS drift resilience)
/// - Street / Satellite high-accuracy map toggle
/// - Wallet vs. Cash payment toggle & transparent fixed fare breakdown
class StudentHomeScreen extends ConsumerStatefulWidget {
  const StudentHomeScreen({
    super.key,
    required this.onTripCreated,
    this.useNetworkMapTiles = true,
  });

  final ValueChanged<TripModel> onTripCreated;
  final bool useNetworkMapTiles;

  @override
  ConsumerState<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends ConsumerState<StudentHomeScreen>
    with WidgetsBindingObserver {
  final _pickupController = TextEditingController();
  final _destinationSearchController = TextEditingController();
  bool _pickingDestination = false;
  bool _mapTapSetsDropoff = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(studentHomeProvider.notifier).loadCampusData();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(studentHomeProvider.notifier).refreshCatalogSilently();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pickupController.dispose();
    _destinationSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final home = ref.watch(studentHomeProvider);
    final controller = ref.read(studentHomeProvider.notifier);

    if (_pickupController.text != home.pickupLabel && !FocusScope.of(context).hasFocus) {
      _pickupController.text = home.pickupLabel;
    }

    final searchQuery = _destinationSearchController.text.trim().toLowerCase();
    final allDestinations = home.allDestinations;
    final filteredPlaces = searchQuery.isEmpty
        ? allDestinations
        : allDestinations
            .where(
              (p) =>
                  p.name.toLowerCase().contains(searchQuery) ||
                  p.aliases.any((a) => a.toLowerCase().contains(searchQuery)),
            )
            .toList();

    return Column(
      children: [
        // Top Interactive High-Accuracy FUD Campus Map
        Expanded(
          flex: 5,
          child: Stack(
            children: [
              FudCampusMap(
                useNetworkTiles: widget.useNetworkMapTiles,
                zones: home.zones,
                places: home.places,
                nearbyBikes: home.activeQuote != null && home.candidateRiders.isNotEmpty
                    ? const []
                    : home.nearbyBikes,
                candidateRiders: home.activeQuote != null ? home.candidateRiders : const [],
                selectedCandidateBikerId: home.selectedBikerId,
                onCandidateRiderSelected: (rider) =>
                    controller.selectCandidateRider(rider.bikerId),
                userLocation: home.userLocation,
                userAccuracyMeters: home.userAccuracyMeters,
                isLocatingUser: home.isLocatingUser,
                onRequestCurrentLocation: controller.refreshLiveLocation,
                pickupPoint: home.pickupPoint,
                dropoffPoint: home.dropoffPoint ??
                    (home.destinationPlace != null
                        ? LatLng(home.destinationPlace!.lat, home.destinationPlace!.lng)
                        : null),
                onPlaceSelected: (place) {
                  controller.selectDestination(place);
                  _destinationSearchController.text = place.name;
                },
                onZoneSelected: (zone) {
                  controller.selectZoneDestination(zone);
                  _destinationSearchController.text = zone.name;
                },
                onMapTap: (latLng) {
                  final coordsLabel =
                      '(${latLng.latitude.toStringAsFixed(4)}, ${latLng.longitude.toStringAsFixed(4)})';
                  if (_mapTapSetsDropoff) {
                    controller.setCustomDropoff(
                      label: 'Drop-off Pin $coordsLabel',
                      coordinates: latLng,
                    );
                    _destinationSearchController.text = 'Drop-off Pin $coordsLabel';
                  } else {
                    controller.setCustomPickup(
                      label: 'Map Pin $coordsLabel',
                      coordinates: latLng,
                    );
                  }
                },
              ),
              if (home.locationStatusMessage != null || home.userAccuracyMeters != null)
                Positioned(
                  left: 12,
                  top: 58,
                  child: GestureDetector(
                    onTap: controller.refreshLiveLocation,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: home.locationStatusMessage != null
                            ? FudColors.warningContainer
                            : FudColors.surface,
                        borderRadius: BorderRadius.circular(FudTheme.radiusSm),
                        border: Border.all(
                          color: home.locationStatusMessage != null
                              ? FudColors.warning
                              : FudColors.outlineVariant,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            home.locationStatusMessage != null
                                ? Icons.location_disabled
                                : Icons.gps_fixed,
                            size: 14,
                            color: home.locationStatusMessage != null
                                ? FudColors.onWarningContainer
                                : const Color(0xFF1A73E8),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            home.locationStatusMessage ??
                                (home.userAccuracyMeters! >= 1000
                                    ? 'Live Location ±${(home.userAccuracyMeters! / 1000).toStringAsFixed(1)}km'
                                    : 'Live GPS ±${home.userAccuracyMeters!.round()}m'),
                            style: FudTypography.labelSm(
                              color: home.locationStatusMessage != null
                                  ? FudColors.onWarningContainer
                                  : FudColors.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              // Floating bottom-left map pin mode toggle (Pickup vs Off-Campus / Custom Drop-off)
              Positioned(
                left: 12,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: FudColors.surface,
                    borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                    border: Border.all(color: FudColors.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _MapTapModeButton(
                        label: 'Pin Pickup',
                        active: !_mapTapSetsDropoff,
                        onTap: () => setState(() => _mapTapSetsDropoff = false),
                      ),
                      _MapTapModeButton(
                        label: 'Pin Drop-off',
                        active: _mapTapSetsDropoff,
                        onTap: () => setState(() => _mapTapSetsDropoff = true),
                      ),
                    ],
                  ),
                ),
              ),
              // Floating Top Header (FUD BIKE + Nearby Bikes Pill)
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: FudColors.surface,
                        borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                        border: Border.all(color: FudColors.outlineVariant),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.two_wheeler, size: 18, color: FudColors.primary),
                          const SizedBox(width: 6),
                          Text('FUD BIKE', style: FudTypography.labelLg()),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: FudColors.surface,
                        borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                        border: Border.all(color: FudColors.outlineVariant),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: FudColors.success,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${home.nearbyBikes.length} bikes nearby',
                            style: FudTypography.labelSm(color: FudColors.onSurface),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Bottom Booking Sheet
        Expanded(
          flex: 6,
          child: Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: FudColors.surface,
              border: Border(top: BorderSide(color: FudColors.outlineVariant)),
            ),
            child: home.isLoading
                ? const FudStateView.loading(message: 'Loading FUD campus map & fixed fares...')
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Where to?', style: FudTypography.headlineSm()),
                            const FudStatusBadge(
                              label: 'Fixed Fares',
                              tone: FudBadgeTone.primary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        if (home.errorMessage != null) ...[
                          Container(
                            padding: const EdgeInsets.all(10),
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: FudColors.dangerContainer,
                              borderRadius: BorderRadius.circular(FudTheme.radiusSm),
                              border: Border.all(color: FudColors.danger),
                            ),
                            child: Text(
                              home.errorMessage!,
                              style: FudTypography.bodySm(color: FudColors.onDangerContainer),
                            ),
                          ),
                        ],

                        // Editable Pickup Field (GPS autofilled, editable for indoor drift)
                        TextField(
                          controller: _pickupController,
                          onSubmitted: (val) => controller.setCustomPickup(label: val),
                          onChanged: (val) => controller.setCustomPickup(label: val),
                          decoration: InputDecoration(
                            labelText: 'Pickup (GPS — Editable)',
                            prefixIcon: const Icon(
                              Icons.radio_button_checked,
                              size: 18,
                              color: FudColors.primary,
                            ),
                            suffixIcon: IconButton(
                              tooltip: 'Use my live GPS location',
                              icon: const Icon(Icons.my_location, size: 18),
                              onPressed: controller.refreshLiveLocation,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Destination Search Field
                        TextField(
                          controller: _destinationSearchController,
                          onTap: () => setState(() => _pickingDestination = true),
                          onChanged: (_) => setState(() => _pickingDestination = true),
                          decoration: InputDecoration(
                            labelText: 'Destination',
                            hintText: home.dropoffLabel ??
                                home.destinationPlace?.name ??
                                'Search faculty, gate, hostel, or off-campus area',
                            prefixIcon: const Icon(
                              Icons.location_on,
                              size: 18,
                              color: FudColors.accent,
                            ),
                            suffixIcon: _pickingDestination
                                ? IconButton(
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed: () {
                                      _destinationSearchController.clear();
                                      setState(() => _pickingDestination = false);
                                    },
                                  )
                                : const Icon(Icons.search, size: 18),
                          ),
                        ),

                        if (_pickingDestination) ...[
                          const SizedBox(height: 8),
                          Container(
                            constraints: const BoxConstraints(maxHeight: 160),
                            decoration: BoxDecoration(
                              color: FudColors.background,
                              borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                              border: Border.all(color: FudColors.outlineVariant),
                            ),
                            child: filteredPlaces.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Text(
                                      'No campus place matches that search.',
                                      style: FudTypography.bodySm(),
                                    ),
                                  )
                                : ListView.separated(
                                    shrinkWrap: true,
                                    itemCount: filteredPlaces.length,
                                    separatorBuilder: (_, _) =>
                                        const Divider(height: 1, color: FudColors.outlineVariant),
                                    itemBuilder: (context, index) {
                                      final place = filteredPlaces[index];
                                      return ListTile(
                                        dense: true,
                                        leading: const Icon(
                                          Icons.location_on,
                                          size: 18,
                                          color: FudColors.primary,
                                        ),
                                        title: Text(place.name, style: FudTypography.labelMd()),
                                        subtitle: Text(
                                          place.zone?.name ?? place.category,
                                          style: FudTypography.bodySm(),
                                        ),
                                        onTap: () {
                                          controller.selectDestination(place);
                                          _destinationSearchController.text = place.name;
                                          setState(() => _pickingDestination = false);
                                        },
                                      );
                                    },
                                  ),
                          ),
                        ],
                        const SizedBox(height: 12),

                        // 2x2 Quick Campus Destinations (prices appear only after Pickup + Destination are selected)
                        if (home.quickPlaces.isNotEmpty)
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: home.quickPlaces.length,
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                              childAspectRatio: 2.75,
                            ),
                            itemBuilder: (context, index) {
                              final place = home.quickPlaces[index];
                              final selected = home.destinationPlace?.id == place.id;

                              return InkWell(
                                onTap: () {
                                  controller.selectDestination(place);
                                  _destinationSearchController.text = place.name;
                                  setState(() => _pickingDestination = false);
                                },
                                borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? FudColors.surfaceVariant
                                        : FudColors.background,
                                    borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                                    border: Border.all(
                                      color:
                                          selected ? FudColors.primary : FudColors.outlineVariant,
                                      width: selected ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.location_on_outlined,
                                        size: 16,
                                        color: selected
                                            ? FudColors.primary
                                            : FudColors.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              place.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: FudTypography.labelMd(),
                                            ),
                                            Text(
                                              place.zone?.name ?? place.category,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: FudTypography.bodySm(),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),

                        // Closest 5 Riders Picker (shown after Pickup + Destination are chosen)
                        if (home.activeQuote != null) ...[
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Choose a Rider (Closest ${home.candidateRiders.length})',
                                style: FudTypography.labelMd(),
                              ),
                              Text(
                                'Live tracking',
                                style: FudTypography.bodySm(color: FudColors.primary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (home.isLoadingRiders && home.candidateRiders.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Column(
                                children: [
                                  const FudBikeLoader(width: 72, height: 36),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Finding closest verified riders...',
                                    style: FudTypography.bodySm(),
                                  ),
                                ],
                              ),
                            )
                          else if (home.candidateRiders.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: FudColors.background,
                                borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                                border: Border.all(color: FudColors.outlineVariant),
                              ),
                              child: Text(
                                'No riders currently online nearby — requesting will still notify the next available verified FUD biker.',
                                style: FudTypography.bodySm(),
                              ),
                            )
                          else
                            Column(
                              children: home.candidateRiders.map((rider) {
                                final isSelected = home.selectedBikerId == rider.bikerId;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: InkWell(
                                    onTap: () => controller.selectCandidateRider(rider.bikerId),
                                    borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? FudColors.primaryContainer
                                            : FudColors.background,
                                        borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                                        border: Border.all(
                                          color: isSelected
                                              ? FudColors.primary
                                              : FudColors.outlineVariant,
                                          width: isSelected ? 1.5 : 1,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 16,
                                            backgroundColor: isSelected
                                                ? FudColors.primary
                                                : FudColors.surfaceVariant,
                                            child: Icon(
                                              Icons.two_wheeler,
                                              size: 16,
                                              color: isSelected
                                                  ? FudColors.onPrimary
                                                  : FudColors.primary,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        rider.fullName,
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: FudTypography.labelMd(),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    const Icon(
                                                      Icons.star_rounded,
                                                      size: 14,
                                                      color: FudColors.accent,
                                                    ),
                                                    Text(
                                                      rider.ratingAvg.toStringAsFixed(1),
                                                      style: FudTypography.labelSm(
                                                        color: FudColors.onSurface,
                                                      ),
                                                    ),
                                                    Text(
                                                      ' (${rider.completedTripsCount})',
                                                      style: FudTypography.bodySm(),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  rider.isFinishingSoon
                                                      ? '${rider.plateNumber} · Finishing drop-off near ${rider.finishingDropoffLabel ?? 'nearby'}'
                                                      : '${rider.plateNumber} · Available now · ${rider.distanceMeters}m away',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: FudTypography.bodySm(
                                                    color: rider.isFinishingSoon
                                                        ? FudColors.onWarningContainer
                                                        : FudColors.onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Text(
                                                '${rider.etaMinutes} min',
                                                style: FudTypography.labelMd(
                                                  color: FudColors.primary,
                                                ),
                                              ),
                                              Text(
                                                isSelected ? 'Selected' : 'Tap to pick',
                                                style: FudTypography.labelSm(
                                                  color: isSelected
                                                      ? FudColors.primary
                                                      : FudColors.onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                        ],
                        const SizedBox(height: 12),

                        // Payment Method Toggle (Campus Wallet vs Cash)
                        Row(
                          children: [
                            Expanded(
                              child: _PaymentChip(
                                label: 'Campus Wallet',
                                icon: Icons.account_balance_wallet,
                                selected: home.paymentMethod == PaymentMethod.wallet,
                                onTap: () => controller.setPaymentMethod(PaymentMethod.wallet),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _PaymentChip(
                                label: 'Cash',
                                icon: Icons.payments,
                                selected: home.paymentMethod == PaymentMethod.cash,
                                onTap: () => controller.setPaymentMethod(PaymentMethod.cash),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Transparent Price Summary + Single Amber CTA
                        Row(
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  home.activeQuote != null
                                      ? 'Fixed fare • ₦0 student surcharge'
                                      : 'Choose campus or off-campus destination',
                                  style: FudTypography.bodySm(),
                                ),
                                if (home.activeQuote != null)
                                  NairaText(
                                    kobo: home.activeQuote!.studentTotalKobo,
                                    style: FudTypography.metricMd(),
                                  )
                                else
                                  Text(
                                    'Select destination',
                                    style: FudTypography.labelLg(
                                      color: FudColors.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: FudPrimaryButton(
                                label: home.selectedCandidateRider != null
                                    ? 'Request ${home.selectedCandidateRider!.fullName.split(' ').first}'
                                    : 'Request a Bike',
                                icon: Icons.two_wheeler,
                                isLoading: home.isRequesting,
                                onPressed: home.activeQuote == null
                                    ? null
                                    : () async {
                                        final created = await controller.requestBike();
                                        if (created != null) {
                                          widget.onTripCreated(created);
                                        }
                                      },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _PaymentChip extends StatelessWidget {
  const _PaymentChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(FudTheme.radiusMd),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? FudColors.primaryContainer : FudColors.background,
          borderRadius: BorderRadius.circular(FudTheme.radiusMd),
          border: Border.all(
            color: selected ? FudColors.primary : FudColors.outlineVariant,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? FudColors.primary : FudColors.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: FudTypography.labelSm(
                color: selected ? FudColors.onPrimaryContainer : FudColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapTapModeButton extends StatelessWidget {
  const _MapTapModeButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: active ? FudColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(FudTheme.radiusSm),
        ),
        child: Text(
          label,
          style: FudTypography.labelSm(
            color: active ? FudColors.onPrimary : FudColors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
