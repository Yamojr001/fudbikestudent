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
  bool _pickingPickup = false;
  bool _pickupSearchDirty = false;
  bool _pickingDestination = false;
  bool _destSearchDirty = false;
  bool _mapTapSetsDropoff = false;
  String? _mapPickPrompt;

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

    if (_pickupController.text != home.pickupLabel && !_pickingPickup) {
      _pickupController.text = home.pickupLabel;
    }

    final sortedPlaces = home.sortedDestinations;
    final pickupQuery =
        (_pickingPickup && _pickupSearchDirty) ? _pickupController.text.trim().toLowerCase() : '';
    final filteredPickupPlaces = pickupQuery.isEmpty
        ? sortedPlaces
        : sortedPlaces
            .where(
              (p) =>
                  p.name.toLowerCase().contains(pickupQuery) ||
                  (p.zone?.name.toLowerCase().contains(pickupQuery) ?? false) ||
                  p.aliases.any((a) => a.toLowerCase().contains(pickupQuery)),
            )
            .toList();

    final destQuery = (_pickingDestination && _destSearchDirty)
        ? _destinationSearchController.text.trim().toLowerCase()
        : '';
    final filteredDestPlaces = destQuery.isEmpty
        ? sortedPlaces
        : sortedPlaces
            .where(
              (p) =>
                  p.name.toLowerCase().contains(destQuery) ||
                  (p.zone?.name.toLowerCase().contains(destQuery) ?? false) ||
                  p.aliases.any((a) => a.toLowerCase().contains(destQuery)),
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
                routePhase: home.activeQuote != null
                    ? CampusRoutePhase.inProgressTrip
                    : CampusRoutePhase.none,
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
                  if (_mapTapSetsDropoff) {
                    controller.selectDestination(place);
                    _destinationSearchController.text = place.name;
                  } else if (_mapPickPrompt != null) {
                    controller.selectPickupPlace(place);
                    _pickupController.text = place.name;
                  } else {
                    controller.selectDestination(place);
                    _destinationSearchController.text = place.name;
                  }
                  setState(() {
                    _pickingPickup = false;
                    _pickingDestination = false;
                    _mapPickPrompt = null;
                  });
                },
                onZoneSelected: (zone) {
                  if (_mapPickPrompt != null && !_mapTapSetsDropoff) {
                    controller.setCustomPickup(
                      label: zone.name,
                      coordinates: LatLng(zone.centerLat, zone.centerLng),
                    );
                    _pickupController.text = zone.name;
                  } else {
                    controller.selectZoneDestination(zone);
                    _destinationSearchController.text = zone.name;
                  }
                  setState(() {
                    _pickingPickup = false;
                    _pickingDestination = false;
                    _mapPickPrompt = null;
                  });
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
                  setState(() {
                    _pickingPickup = false;
                    _pickingDestination = false;
                    _mapPickPrompt = null;
                  });
                },
              ),
              if (_mapPickPrompt != null)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 52,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: FudColors.primaryDark,
                      borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.touch_app, size: 16, color: FudColors.accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _mapPickPrompt!,
                            style: FudTypography.labelSm(color: FudColors.onPrimaryDark),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => setState(() => _mapPickPrompt = null),
                          child: const Icon(Icons.close, size: 16, color: FudColors.onPrimaryDark),
                        ),
                      ],
                    ),
                  ),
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

                        // Searchable Pickup Dropdown (All listed locations + Live GPS + Pick on Map)
                        TextField(
                          controller: _pickupController,
                          onTap: () => setState(() {
                            _pickingPickup = true;
                            _pickupSearchDirty = false;
                            _pickingDestination = false;
                            _pickupController.selection = TextSelection(
                              baseOffset: 0,
                              extentOffset: _pickupController.text.length,
                            );
                          }),
                          onSubmitted: (val) {
                            if (val.trim().isNotEmpty) {
                              controller.setCustomPickup(label: val.trim());
                            }
                            setState(() {
                              _pickingPickup = false;
                              _pickupSearchDirty = false;
                            });
                          },
                          onChanged: (_) => setState(() {
                            _pickingPickup = true;
                            _pickupSearchDirty = true;
                            _pickingDestination = false;
                          }),
                          decoration: InputDecoration(
                            labelText: 'Pickup (GPS — Editable)',
                            hintText: 'Select or search pickup location',
                            prefixIcon: const Icon(
                              Icons.radio_button_checked,
                              size: 18,
                              color: FudColors.primary,
                            ),
                            suffixIcon: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_pickingPickup)
                                  IconButton(
                                    tooltip: 'Close pickup list',
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed: () {
                                      _pickupController.text = home.pickupLabel;
                                      setState(() {
                                        _pickingPickup = false;
                                        _pickupSearchDirty = false;
                                      });
                                    },
                                  )
                                else ...[
                                  IconButton(
                                    tooltip: 'Use my live GPS location',
                                    icon: const Icon(Icons.my_location, size: 18),
                                    onPressed: controller.refreshLiveLocation,
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.only(right: 8),
                                    child: Icon(Icons.keyboard_arrow_down, size: 20),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),

                        if (_pickingPickup) ...[
                          const SizedBox(height: 6),
                          _PlacesDropdownPanel(
                            places: filteredPickupPlaces,
                            visitCounts: home.placeVisitCounts,
                            pinnedPlaceIds: home.pinnedPlaceIds,
                            showUseGpsAction: true,
                            mapActionLabel: 'Pick Pickup on Map',
                            onUseGps: () {
                              setState(() {
                                _pickingPickup = false;
                                _pickupSearchDirty = false;
                                _mapPickPrompt = null;
                              });
                              controller.refreshLiveLocation();
                            },
                            onPickOnMap: () {
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _pickingPickup = false;
                                _pickupSearchDirty = false;
                                _mapTapSetsDropoff = false;
                                _mapPickPrompt = 'Tap anywhere on the map above to pin Pickup';
                              });
                            },
                            onToggleFavorite: controller.toggleFavoritePlace,
                            onSelectPlace: (place) {
                              FocusScope.of(context).unfocus();
                              controller.selectPickupPlace(place);
                              _pickupController.text = place.name;
                              setState(() {
                                _pickingPickup = false;
                                _pickupSearchDirty = false;
                                _mapPickPrompt = null;
                              });
                            },
                          ),
                        ],
                        const SizedBox(height: 10),

                        // Searchable Destination Dropdown (All listed locations + Pick on Map)
                        TextField(
                          controller: _destinationSearchController,
                          onTap: () => setState(() {
                            _pickingDestination = true;
                            _destSearchDirty = false;
                            _pickingPickup = false;
                            _destinationSearchController.selection = TextSelection(
                              baseOffset: 0,
                              extentOffset: _destinationSearchController.text.length,
                            );
                          }),
                          onChanged: (_) => setState(() {
                            _pickingDestination = true;
                            _destSearchDirty = true;
                            _pickingPickup = false;
                          }),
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
                                      setState(() {
                                        _pickingDestination = false;
                                        _destSearchDirty = false;
                                      });
                                    },
                                  )
                                : const Icon(Icons.keyboard_arrow_down, size: 20),
                          ),
                        ),

                        if (_pickingDestination) ...[
                          const SizedBox(height: 6),
                          _PlacesDropdownPanel(
                            places: filteredDestPlaces,
                            visitCounts: home.placeVisitCounts,
                            pinnedPlaceIds: home.pinnedPlaceIds,
                            showUseGpsAction: false,
                            mapActionLabel: 'Pick Destination on Map',
                            onPickOnMap: () {
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _pickingDestination = false;
                                _destSearchDirty = false;
                                _mapTapSetsDropoff = true;
                                _mapPickPrompt =
                                    'Tap anywhere on the map above to pin Destination';
                              });
                            },
                            onToggleFavorite: controller.toggleFavoritePlace,
                            onSelectPlace: (place) {
                              FocusScope.of(context).unfocus();
                              controller.selectDestination(place);
                              _destinationSearchController.text = place.name;
                              setState(() {
                                _pickingDestination = false;
                                _destSearchDirty = false;
                                _mapPickPrompt = null;
                              });
                            },
                          ),
                        ],

                        // Saved Favorites & Most Visited Places (auto-learned from passenger's rides)
                        if (home.favoritePlaces.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Favorites & Most Visited', style: FudTypography.labelSm()),
                              Text(
                                _pickingPickup ? 'Tap for Pickup' : 'Tap for Destination',
                                style: FudTypography.bodySm(color: FudColors.primary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: home.favoritePlaces.map((place) {
                                final isSelected = _pickingPickup
                                    ? home.originPlace?.id == place.id
                                    : home.destinationPlace?.id == place.id;
                                final isPinned = home.pinnedPlaceIds.contains(place.id);
                                final visits = home.placeVisitCounts[place.id] ?? 0;

                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: InkWell(
                                    onTap: () {
                                      FocusScope.of(context).unfocus();
                                      if (_pickingPickup) {
                                        controller.selectPickupPlace(place);
                                        _pickupController.text = place.name;
                                      } else {
                                        controller.selectDestination(place);
                                        _destinationSearchController.text = place.name;
                                      }
                                      setState(() {
                                        _pickingPickup = false;
                                        _pickingDestination = false;
                                      });
                                    },
                                    borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 7,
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
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isPinned ? Icons.star_rounded : Icons.history,
                                            size: 14,
                                            color: isPinned
                                                ? FudColors.accent
                                                : FudColors.primary,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            place.name,
                                            style: FudTypography.labelSm(
                                              color: FudColors.onSurface,
                                            ),
                                          ),
                                          if (visits > 0) ...[
                                            const SizedBox(width: 4),
                                            Text(
                                              '· ${visits}x',
                                              style: FudTypography.bodySm(),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],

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

                        // Vehicle Type Selector (Motorcycle vs Tricycle)
                        Row(
                          children: [
                            Expanded(
                              child: _PaymentChip(
                                label: 'Motorcycle',
                                icon: Icons.two_wheeler,
                                selected: home.vehicleType == VehicleType.motorcycle,
                                onTap: () => controller.setVehicleType(VehicleType.motorcycle),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _PaymentChip(
                                label: 'Tricycle',
                                icon: Icons.electric_rickshaw,
                                selected: home.vehicleType == VehicleType.tricycle,
                                onTap: () => controller.setVehicleType(VehicleType.tricycle),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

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
                                    : (home.vehicleType == VehicleType.tricycle
                                        ? 'Request a Tricycle'
                                        : 'Request a Bike'),
                                icon: home.vehicleType == VehicleType.tricycle
                                    ? Icons.electric_rickshaw
                                    : Icons.two_wheeler,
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

class _PlacesDropdownPanel extends StatelessWidget {
  const _PlacesDropdownPanel({
    required this.places,
    required this.visitCounts,
    required this.pinnedPlaceIds,
    required this.showUseGpsAction,
    required this.mapActionLabel,
    required this.onPickOnMap,
    required this.onToggleFavorite,
    required this.onSelectPlace,
    this.onUseGps,
  });

  final List<CampusPlace> places;
  final Map<String, int> visitCounts;
  final Set<String> pinnedPlaceIds;
  final bool showUseGpsAction;
  final String mapActionLabel;
  final VoidCallback? onUseGps;
  final VoidCallback onPickOnMap;
  final ValueChanged<String> onToggleFavorite;
  final ValueChanged<CampusPlace> onSelectPlace;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: FudColors.background,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FudTheme.radiusMd),
        side: const BorderSide(color: FudColors.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 220),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                if (showUseGpsAction && onUseGps != null) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onUseGps,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        minimumSize: const Size(0, 34),
                      ),
                      icon: const Icon(Icons.my_location, size: 15),
                      label: Text('Use Live GPS', style: FudTypography.labelSm()),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onPickOnMap,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      minimumSize: const Size(0, 34),
                    ),
                    icon: const Icon(Icons.add_location_alt_outlined, size: 15),
                    label: Text(mapActionLabel, style: FudTypography.labelSm()),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: FudColors.outlineVariant),
          if (places.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'No campus or off-campus place matches your search.',
                style: FudTypography.bodySm(),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: places.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, color: FudColors.outlineVariant),
                itemBuilder: (context, index) {
                  final place = places[index];
                  final isPinned = pinnedPlaceIds.contains(place.id);
                  final visits = visitCounts[place.id] ?? 0;

                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.only(left: 12, right: 4),
                    leading: Icon(
                      isPinned ? Icons.star_rounded : Icons.location_on_outlined,
                      size: 18,
                      color: isPinned ? FudColors.accent : FudColors.primary,
                    ),
                    title: Text(place.name, style: FudTypography.labelMd()),
                    subtitle: Text(
                      visits > 0
                          ? '${place.zone?.name ?? place.category} · Visited ${visits}x'
                          : (place.zone?.name ?? place.category),
                      style: FudTypography.bodySm(),
                    ),
                    trailing: IconButton(
                      tooltip: isPinned ? 'Remove favorite' : 'Save favorite',
                      icon: Icon(
                        isPinned ? Icons.star_rounded : Icons.star_border_rounded,
                        size: 18,
                        color: isPinned ? FudColors.accent : FudColors.onSurfaceVariant,
                      ),
                      onPressed: () => onToggleFavorite(place.id),
                    ),
                    onTap: () => onSelectPlace(place),
                  );
                },
              ),
            ),
        ],
        ),
      ),
    );
  }
}
