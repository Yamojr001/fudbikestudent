import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../data/campus_booking_repository.dart';
import '../data/favorite_places_store.dart';

class StudentHomeState {
  const StudentHomeState({
    this.isLoading = true,
    this.isRequesting = false,
    this.isLocatingUser = false,
    this.isLoadingRiders = false,
    this.zones = const [],
    this.places = const [],
    this.placeVisitCounts = const {},
    this.pinnedPlaceIds = const {},
    this.nearbyBikes = const [],
    this.candidateRiders = const [],
    this.selectedBikerId,
    this.userLocation,
    this.userAccuracyMeters,
    this.locationStatusMessage,
    this.hasCustomPickup = false,
    this.pickupLabel = 'Locating your GPS...',
    this.pickupPoint = FudCampusMap.fudCampusCenter,
    this.originPlace,
    this.originZoneId,
    this.destinationPlace,
    this.destinationZoneId,
    this.dropoffLabel,
    this.dropoffPoint,
    this.activeQuote,
    this.quickQuotesByPlaceId = const {},
    this.paymentMethod = PaymentMethod.wallet,
    this.vehicleType = VehicleType.motorcycle,
    this.errorMessage,
  });

  final bool isLoading;
  final bool isRequesting;
  final bool isLocatingUser;
  final bool isLoadingRiders;
  final List<CampusZone> zones;
  final List<CampusPlace> places;
  final Map<String, int> placeVisitCounts;
  final Set<String> pinnedPlaceIds;
  final List<NearbyBikeMarker> nearbyBikes;
  final List<CandidateRider> candidateRiders;
  final String? selectedBikerId;
  final LatLng? userLocation;
  final double? userAccuracyMeters;
  final String? locationStatusMessage;
  final bool hasCustomPickup;
  final String pickupLabel;
  final LatLng pickupPoint;
  final CampusPlace? originPlace;
  final String? originZoneId;
  final CampusPlace? destinationPlace;
  final String? destinationZoneId;
  final String? dropoffLabel;
  final LatLng? dropoffPoint;
  final FareQuote? activeQuote;
  final Map<String, FareQuote> quickQuotesByPlaceId;
  final PaymentMethod paymentMethod;
  final VehicleType vehicleType;
  final String? errorMessage;

  String? get resolvedOriginZoneId => originZoneId ?? originPlace?.zoneId;
  String? get resolvedDestinationZoneId => destinationZoneId ?? destinationPlace?.zoneId;

  CandidateRider? get selectedCandidateRider {
    if (selectedBikerId == null) return null;
    for (final rider in candidateRiders) {
      if (rider.bikerId == selectedBikerId) return rider;
    }
    return null;
  }

  /// Combines explicit Campus Places with admin-drawn Circle/Polygon Zones so every
  /// area mapped in the Admin Portal is immediately searchable and selectable.
  List<CampusPlace> get allDestinations {
    final existingNames = places.map((p) => p.name.trim().toLowerCase()).toSet();
    final combined = <CampusPlace>[...places];
    for (final z in zones) {
      if (!existingNames.contains(z.name.trim().toLowerCase())) {
        combined.add(
          CampusPlace(
            id: 'zone:${z.id}',
            zoneId: z.id,
            name: z.name,
            category: 'AREA',
            lat: z.centerLat,
            lng: z.centerLng,
            isQuickPick: true,
            zone: ZoneRef(id: z.id, code: z.code, name: z.name),
          ),
        );
      }
    }
    return combined;
  }

  /// Places sorted with starred favorites first, then most visited, then alphabetical.
  List<CampusPlace> get sortedDestinations {
    final list = List<CampusPlace>.from(allDestinations);
    list.sort((a, b) {
      final aPinned = pinnedPlaceIds.contains(a.id) ? 1 : 0;
      final bPinned = pinnedPlaceIds.contains(b.id) ? 1 : 0;
      if (aPinned != bPinned) return bPinned - aPinned;
      final aVisits = placeVisitCounts[a.id] ?? 0;
      final bVisits = placeVisitCounts[b.id] ?? 0;
      if (aVisits != bVisits) return bVisits - aVisits;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  /// Auto-saved favorite places based on most visited + manually starred places.
  List<CampusPlace> get favoritePlaces {
    return sortedDestinations
        .where((p) => pinnedPlaceIds.contains(p.id) || (placeVisitCounts[p.id] ?? 0) > 0)
        .take(6)
        .toList();
  }

  List<CampusPlace> get quickPlaces {
    final all = allDestinations;
    final quick = all.where((p) => p.isQuickPick && p.id != originPlace?.id).toList();
    if (quick.length >= 4) return quick.take(4).toList();
    return all.where((p) => p.id != originPlace?.id).take(4).toList();
  }

  StudentHomeState copyWith({
    bool? isLoading,
    bool? isRequesting,
    bool? isLocatingUser,
    bool? isLoadingRiders,
    List<CampusZone>? zones,
    List<CampusPlace>? places,
    Map<String, int>? placeVisitCounts,
    Set<String>? pinnedPlaceIds,
    List<NearbyBikeMarker>? nearbyBikes,
    List<CandidateRider>? candidateRiders,
    String? selectedBikerId,
    LatLng? userLocation,
    double? userAccuracyMeters,
    String? locationStatusMessage,
    bool? hasCustomPickup,
    String? pickupLabel,
    LatLng? pickupPoint,
    CampusPlace? originPlace,
    String? originZoneId,
    CampusPlace? destinationPlace,
    String? destinationZoneId,
    String? dropoffLabel,
    LatLng? dropoffPoint,
    FareQuote? activeQuote,
    Map<String, FareQuote>? quickQuotesByPlaceId,
    PaymentMethod? paymentMethod,
    VehicleType? vehicleType,
    String? errorMessage,
    bool clearOriginPlace = false,
    bool clearDestinationPlace = false,
    bool clearLocationStatus = false,
    bool clearError = false,
    bool clearQuote = false,
    bool clearSelectedBiker = false,
  }) {
    return StudentHomeState(
      isLoading: isLoading ?? this.isLoading,
      isRequesting: isRequesting ?? this.isRequesting,
      isLocatingUser: isLocatingUser ?? this.isLocatingUser,
      isLoadingRiders: isLoadingRiders ?? this.isLoadingRiders,
      zones: zones ?? this.zones,
      places: places ?? this.places,
      placeVisitCounts: placeVisitCounts ?? this.placeVisitCounts,
      pinnedPlaceIds: pinnedPlaceIds ?? this.pinnedPlaceIds,
      nearbyBikes: nearbyBikes ?? this.nearbyBikes,
      candidateRiders: candidateRiders ?? this.candidateRiders,
      selectedBikerId: clearSelectedBiker ? null : (selectedBikerId ?? this.selectedBikerId),
      userLocation: userLocation ?? this.userLocation,
      userAccuracyMeters: userAccuracyMeters ?? this.userAccuracyMeters,
      locationStatusMessage:
          clearLocationStatus ? null : (locationStatusMessage ?? this.locationStatusMessage),
      hasCustomPickup: hasCustomPickup ?? this.hasCustomPickup,
      pickupLabel: pickupLabel ?? this.pickupLabel,
      pickupPoint: pickupPoint ?? this.pickupPoint,
      originPlace: clearOriginPlace ? null : (originPlace ?? this.originPlace),
      originZoneId: originZoneId ?? this.originZoneId,
      destinationPlace:
          clearDestinationPlace ? null : (destinationPlace ?? this.destinationPlace),
      destinationZoneId: destinationZoneId ?? this.destinationZoneId,
      dropoffLabel: dropoffLabel ?? this.dropoffLabel,
      dropoffPoint: dropoffPoint ?? this.dropoffPoint,
      activeQuote: clearQuote ? null : (activeQuote ?? this.activeQuote),
      quickQuotesByPlaceId: quickQuotesByPlaceId ?? this.quickQuotesByPlaceId,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      vehicleType: vehicleType ?? this.vehicleType,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

typedef CampusGpsFetcher = Future<LatLng?> Function();

class StudentHomeController extends StateNotifier<StudentHomeState> {
  StudentHomeController({
    required this.repository,
    this.favoritePlacesStore,
    this.socketClient,
    this.gpsFetcher,
    this.enableLocationStream = true,
  }) : super(const StudentHomeState()) {
    if (socketClient != null) {
      _catalogSub = socketClient!.catalogUpdatedStream.listen((_) => refreshCatalogSilently());
      _bikesSub = socketClient!.bikesChangedStream.listen((_) => _refreshNearbyBikesSilently());
      _socketStatusSub = socketClient!.statusStream.listen((status) {
        if (status == SocketConnectionStatus.connected && state.userLocation != null) {
          _emitAnonymousPresencePing(
            state.userLocation!,
            accuracyMeters: state.userAccuracyMeters,
            force: true,
          );
        }
      });
      if (enableLocationStream) {
        // Fallback in case a push is missed (e.g. socket reconnecting on campus Wi-Fi)
        _catalogPollTimer = Timer.periodic(
          const Duration(seconds: 60),
          (_) => refreshCatalogSilently(),
        );
        _presenceHeartbeatTimer = Timer.periodic(const Duration(seconds: 30), (_) {
          if (mounted && state.userLocation != null) {
            _emitAnonymousPresencePing(
              state.userLocation!,
              accuracyMeters: state.userAccuracyMeters,
              force: true,
            );
          }
        });
      }
    }
  }

  final CampusBookingRepository repository;
  final FavoritePlacesStore? favoritePlacesStore;
  final FudSocketClient? socketClient;
  final CampusGpsFetcher? gpsFetcher;
  final bool enableLocationStream;
  StreamSubscription<Position>? _gpsSub;
  StreamSubscription<SocketConnectionStatus>? _socketStatusSub;
  StreamSubscription<Map<String, dynamic>>? _catalogSub;
  StreamSubscription<void>? _bikesSub;
  Timer? _catalogPollTimer;
  bool _refreshingCatalog = false;
  Timer? _presenceHeartbeatTimer;
  DateTime? _lastPresencePingAt;

  Future<void> _refreshNearbyBikesSilently() async {
    if (state.isLoading) return;
    try {
      final point = state.pickupPoint;
      final nearby = await repository.listNearbyBikes(
        lat: point.latitude,
        lng: point.longitude,
        vehicleType: state.vehicleType,
      );
      List<CandidateRider> candidates = state.candidateRiders;
      if (state.resolvedDestinationZoneId != null) {
        try {
          candidates = await repository.listCandidateBikers(
            lat: point.latitude,
            lng: point.longitude,
            limit: 5,
            vehicleType: state.vehicleType,
          );
        } catch (_) {}
      }
      if (mounted) {
        final stillSelected = state.selectedBikerId != null &&
            candidates.any((r) => r.bikerId == state.selectedBikerId);
        state = state.copyWith(
          nearbyBikes: nearby,
          candidateRiders: candidates,
          clearSelectedBiker: state.selectedBikerId != null && !stillSelected,
        );
      }
    } catch (_) {}
  }

  Future<void> _refreshCandidateRiders() async {
    if (state.resolvedDestinationZoneId == null) return;
    state = state.copyWith(isLoadingRiders: true);
    try {
      final candidates = await repository.listCandidateBikers(
        lat: state.pickupPoint.latitude,
        lng: state.pickupPoint.longitude,
        limit: 5,
        vehicleType: state.vehicleType,
      );
      if (!mounted) return;
      final stillSelected = state.selectedBikerId != null &&
          candidates.any((r) => r.bikerId == state.selectedBikerId);
      state = state.copyWith(
        isLoadingRiders: false,
        candidateRiders: candidates,
        clearSelectedBiker: state.selectedBikerId != null && !stillSelected,
      );
    } catch (_) {
      if (mounted) {
        state = state.copyWith(isLoadingRiders: false);
      }
    }
  }

  void selectCandidateRider(String? bikerId) {
    if (bikerId == null || state.selectedBikerId == bikerId) {
      state = state.copyWith(clearSelectedBiker: true);
    } else {
      state = state.copyWith(selectedBikerId: bikerId);
    }
  }

  void _emitAnonymousPresencePing(
    LatLng point, {
    double? accuracyMeters,
    double speedMps = 0,
    double headingDeg = 0,
    bool force = false,
  }) {
    final socket = socketClient;
    if (socket == null) return;

    final now = DateTime.now();
    if (!force &&
        _lastPresencePingAt != null &&
        now.difference(_lastPresencePingAt!) < const Duration(seconds: 6)) {
      return;
    }

    final safeAccuracy = (accuracyMeters ?? 25.0).clamp(1.0, 5000.0).toDouble();
    final safeSpeed = speedMps.isFinite ? speedMps.clamp(0.0, 60.0).toDouble() : 0.0;
    final safeHeading = headingDeg.isFinite ? headingDeg.clamp(0.0, 360.0).toDouble() : 0.0;

    final sample = MotionSample(
      latitude: point.latitude,
      longitude: point.longitude,
      accuracyMeters: safeAccuracy,
      speedMps: safeSpeed,
      headingDeg: safeHeading,
      motionState: safeSpeed >= 0.7 ? MotionState.moving : MotionState.stationary,
      recordedAt: now.toUtc(),
    );

    final sent = socket.emitLocationUpdate(sample);
    if (sent) {
      _lastPresencePingAt = now;
    } else {
      // Fallback to REST telemetry batch if socket is still handshaking or blocked on campus Wi-Fi
      _lastPresencePingAt = now;
      unawaited(repository.apiClient.uploadMotionBatch([sample]).catchError((_) {}));
    }
  }

  Future<({LatLng point, double? accuracy})?> _acquireLiveDeviceGps({
    bool openSettingsIfBlocked = false,
  }) async {
    if (gpsFetcher != null) {
      final point = await gpsFetcher!();
      return point == null ? null : (point: point, accuracy: 8.0);
    }

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      state = state.copyWith(
        locationStatusMessage: 'Device GPS is turned off — tap to enable Location.',
      );
      if (openSettingsIfBlocked) {
        await Geolocator.openLocationSettings();
      }
      return null;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      state = state.copyWith(
        locationStatusMessage: 'Location permission denied — tap to allow live GPS.',
      );
      return null;
    }

    if (permission == LocationPermission.deniedForever) {
      state = state.copyWith(
        locationStatusMessage: 'Location blocked in settings — tap to open App Settings.',
      );
      if (openSettingsIfBlocked) {
        await Geolocator.openAppSettings();
      }
      return null;
    }

    state = state.copyWith(clearLocationStatus: true);

    ({LatLng point, double? accuracy})? bestFix;

    // Tier 0: instant last-known location (0ms, accepts any accuracy indoors or outdoors)
    try {
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) {
        bestFix = (
          point: LatLng(lastKnown.latitude, lastKnown.longitude),
          accuracy: lastKnown.accuracy > 0 ? lastKnown.accuracy : null,
        );
        if (mounted) {
          state = state.copyWith(
            userLocation: bestFix.point,
            userAccuracyMeters: bestFix.accuracy,
            pickupPoint: state.hasCustomPickup ? state.pickupPoint : bestFix.point,
          );
          _emitAnonymousPresencePing(bestFix.point, accuracyMeters: bestFix.accuracy, force: true);
        }
      }
    } catch (_) {}

    // Tier 1: low-power/coarse fix (works deep indoors, on Wi-Fi/cell towers, and with
    // Android "Approximate" permission — never drops low-accuracy locations)
    try {
      final lowPos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 6),
        ),
      );
      bestFix = (
        point: LatLng(lowPos.latitude, lowPos.longitude),
        accuracy: lowPos.accuracy > 0 ? lowPos.accuracy : null,
      );
      if (mounted) {
        state = state.copyWith(
          userLocation: bestFix.point,
          userAccuracyMeters: bestFix.accuracy,
          pickupPoint: state.hasCustomPickup ? state.pickupPoint : bestFix.point,
        );
        _emitAnonymousPresencePing(bestFix.point, accuracyMeters: bestFix.accuracy);
      }
    } catch (_) {
      // Android fallback via platform LocationManager if Fused provider timed out
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          final lmPos = await Geolocator.getCurrentPosition(
            locationSettings: AndroidSettings(
              accuracy: LocationAccuracy.low,
              forceLocationManager: true,
              timeLimit: const Duration(seconds: 6),
            ),
          );
          bestFix = (
            point: LatLng(lmPos.latitude, lmPos.longitude),
            accuracy: lmPos.accuracy > 0 ? lmPos.accuracy : null,
          );
        } catch (_) {}
      }
    }

    // Tier 2: background high-accuracy refinement (upgrades precision without blocking coarse fix)
    unawaited(_refineToHighAccuracyGps());

    return bestFix;
  }

  Future<void> _refineToHighAccuracyGps() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      if (!mounted) return;
      final refined = LatLng(pos.latitude, pos.longitude);
      state = state.copyWith(
        userLocation: refined,
        userAccuracyMeters: pos.accuracy > 0 ? pos.accuracy : state.userAccuracyMeters,
        pickupPoint: state.hasCustomPickup ? state.pickupPoint : refined,
        clearLocationStatus: true,
      );
      _emitAnonymousPresencePing(
        refined,
        accuracyMeters: pos.accuracy > 0 ? pos.accuracy : state.userAccuracyMeters,
        speedMps: pos.speed,
        headingDeg: pos.heading,
      );
    } catch (_) {
      // Keep the coarse/network location already shown on the map
    }
  }

  void _startLiveGpsStream() {
    if (!enableLocationStream || gpsFetcher != null || _gpsSub != null) return;
    final LocationSettings settings = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.medium,
            distanceFilter: 0,
            intervalDuration: const Duration(seconds: 4),
          )
        : const LocationSettings(
            accuracy: LocationAccuracy.medium,
            distanceFilter: 0,
          );

    _gpsSub = Geolocator.getPositionStream(locationSettings: settings).listen(
      (pos) {
        if (!mounted) return;
        final livePoint = LatLng(pos.latitude, pos.longitude);
        state = state.copyWith(
          userLocation: livePoint,
          userAccuracyMeters: pos.accuracy > 0 ? pos.accuracy : state.userAccuracyMeters,
          pickupPoint: state.hasCustomPickup ? state.pickupPoint : livePoint,
          clearLocationStatus: true,
        );
        _emitAnonymousPresencePing(
          livePoint,
          accuracyMeters: pos.accuracy > 0 ? pos.accuracy : state.userAccuracyMeters,
          speedMps: pos.speed,
          headingDeg: pos.heading,
        );
      },
      onError: (_) {},
    );
  }

  Future<void> refreshLiveLocation() async {
    state = state.copyWith(isLocatingUser: true, clearError: true);
    try {
      final fix = await _acquireLiveDeviceGps(openSettingsIfBlocked: true);
      if (fix == null) {
        state = state.copyWith(isLocatingUser: false);
        return;
      }

      _startLiveGpsStream();

      CampusPlace? snappedOrigin;
      String? originZoneId = state.originZoneId;
      var pickupLabel =
          'My Location (${fix.point.latitude.toStringAsFixed(4)}, ${fix.point.longitude.toStringAsFixed(4)})';

      try {
        final nearest = await repository.snapNearestPlace(
          lat: fix.point.latitude,
          lng: fix.point.longitude,
        );
        originZoneId = nearest.zone?.id ?? nearest.place.zoneId;
        if (nearest.distanceMeters <= 120) {
          snappedOrigin = nearest.place;
          pickupLabel = nearest.place.name;
        } else if (nearest.zone != null && nearest.distanceMeters <= 15000) {
          pickupLabel = 'My Location (${nearest.zone!.name})';
        }
      } catch (_) {}

      List<NearbyBikeMarker> nearby = state.nearbyBikes;
      try {
        nearby = await repository.listNearbyBikes(
          lat: fix.point.latitude,
          lng: fix.point.longitude,
          vehicleType: state.vehicleType,
        );
      } catch (_) {}

      state = state.copyWith(
        isLocatingUser: false,
        userLocation: fix.point,
        userAccuracyMeters: fix.accuracy,
        hasCustomPickup: false,
        pickupPoint: fix.point,
        pickupLabel: pickupLabel,
        originPlace: snappedOrigin,
        clearOriginPlace: snappedOrigin == null,
        originZoneId: originZoneId,
        nearbyBikes: nearby,
        clearLocationStatus: true,
      );
      await _refreshQuotes();
      if (state.resolvedDestinationZoneId != null) {
        await _refreshCandidateRiders();
      }
    } catch (_) {
      state = state.copyWith(
        isLocatingUser: false,
        locationStatusMessage: 'Could not get GPS fix yet — step outdoors or tap GPS again.',
      );
    }
  }

  /// Re-fetches zones, places and fares after Super Admin edits the map, without
  /// resetting the student's pickup, destination or GPS position.
  Future<void> refreshCatalogSilently() async {
    if (_refreshingCatalog || state.isLoading || state.isRequesting) return;
    _refreshingCatalog = true;
    try {
      final places = await repository.listCampusPlaces();
      var zones = state.zones;
      try {
        zones = await repository.listCampusZones();
      } catch (_) {}
      if (!mounted) return;

      // Keep the current selections only if they still exist after the admin's change
      CampusPlace? stillThere(CampusPlace? current) {
        if (current == null) return null;
        for (final p in places) {
          if (p.id == current.id) return p;
        }
        return null;
      }

      final origin = stillThere(state.originPlace);
      final dest = stillThere(state.destinationPlace);
      final destGone = state.destinationPlace != null && dest == null;

      state = state.copyWith(
        zones: zones,
        places: places,
        originPlace: origin,
        clearOriginPlace: origin == null,
        destinationPlace: dest,
        clearDestinationPlace: dest == null,
        dropoffLabel: destGone ? null : state.dropoffLabel,
        clearError: true,
      );
      await _refreshQuotes();
    } catch (_) {
      // Keep the last known catalog quietly on a transient network error
    } finally {
      _refreshingCatalog = false;
    }
  }

  Future<void> loadCampusData() async {
    state = state.copyWith(isLoading: true, isLocatingUser: true, clearError: true);
    try {
      final places = await repository.listCampusPlaces();
      List<CampusZone> zones = const [];
      try {
        zones = await repository.listCampusZones();
      } catch (_) {}

      final pickupPointDefault = places.isNotEmpty
          ? LatLng(places.first.lat, places.first.lng)
          : (zones.isNotEmpty
              ? LatLng(zones.first.centerLat, zones.first.centerLng)
              : FudCampusMap.fudCampusCenter);
      var pickupPoint = pickupPointDefault;
      var pickupLabel = places.isNotEmpty
          ? places.first.name
          : (zones.isNotEmpty ? zones.first.name : 'FUD Campus');
      CampusPlace? snappedOrigin = places.isNotEmpty ? places.first : null;
      String? originZoneId =
          snappedOrigin?.zoneId ?? (zones.isNotEmpty ? zones.first.id : null);
      LatLng? userLocation;
      double? userAccuracyMeters;

      // Actively request permission and lock onto the user's real live GPS location
      try {
        final fix = await _acquireLiveDeviceGps(openSettingsIfBlocked: false);
        if (fix != null) {
          userLocation = fix.point;
          userAccuracyMeters = fix.accuracy;
          pickupPoint = fix.point;
          _startLiveGpsStream();

          final nearest = await repository.snapNearestPlace(
            lat: fix.point.latitude,
            lng: fix.point.longitude,
          );
          originZoneId = nearest.zone?.id ?? nearest.place.zoneId;
          if (nearest.distanceMeters <= 120) {
            snappedOrigin = nearest.place;
            pickupLabel = nearest.place.name;
          } else if (nearest.zone != null && nearest.distanceMeters <= 15000) {
            snappedOrigin = null;
            pickupLabel = 'My Location (${nearest.zone!.name})';
          } else {
            snappedOrigin = null;
            pickupLabel =
                'My Location (${fix.point.latitude.toStringAsFixed(4)}, ${fix.point.longitude.toStringAsFixed(4)})';
          }
        }
      } catch (_) {
        // Gracefully fall back if GPS is temporarily unavailable
      }

      final nearby = await repository.listNearbyBikes(
        lat: pickupPoint.latitude,
        lng: pickupPoint.longitude,
        vehicleType: state.vehicleType,
      );

      final savedFavorites = await (favoritePlacesStore?.load() ??
          Future.value(const FavoritePlacesData()));

      // Do NOT auto-select a destination or show prices until the passenger picks Pickup + Destination
      state = state.copyWith(
        isLoading: false,
        isLocatingUser: false,
        zones: zones,
        places: places,
        placeVisitCounts: savedFavorites.visitCounts,
        pinnedPlaceIds: savedFavorites.pinnedPlaceIds,
        nearbyBikes: nearby,
        candidateRiders: const [],
        clearSelectedBiker: true,
        userLocation: userLocation,
        userAccuracyMeters: userAccuracyMeters,
        hasCustomPickup: false,
        pickupPoint: pickupPoint,
        pickupLabel: pickupLabel,
        originPlace: snappedOrigin,
        clearOriginPlace: snappedOrigin == null,
        originZoneId: originZoneId,
        clearDestinationPlace: true,
        clearQuote: true,
        quickQuotesByPlaceId: const {},
      );
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        isLocatingUser: false,
        errorMessage: 'Could not load FUD campus & off-campus places. Pull or tap Retry.',
      );
    }
  }

  /// Lets student manually edit pickup label or tap on map (works both inside FUD & off-campus).
  Future<void> setCustomPickup({
    required String label,
    LatLng? coordinates,
    CampusPlace? place,
  }) async {
    final nextCoords =
        coordinates ?? (place != null ? LatLng(place.lat, place.lng) : state.pickupPoint);

    CampusPlace? resolvedOrigin = place ?? state.originPlace;
    String? resolvedZoneId = place?.zoneId ?? state.originZoneId;
    var nextLabel = label;

    if (place == null && coordinates != null) {
      resolvedOrigin = null;
      try {
        final snapped = await repository.snapNearestPlace(
          lat: coordinates.latitude,
          lng: coordinates.longitude,
        );
        resolvedZoneId = snapped.zone?.id ?? snapped.place.zoneId;
        if (snapped.distanceMeters <= 100) {
          resolvedOrigin = snapped.place;
        }
        if (snapped.zone != null && label.startsWith('Map Pin')) {
          nextLabel = 'Pickup Pin (${snapped.zone!.name})';
        }
      } catch (_) {}
    }

    state = state.copyWith(
      hasCustomPickup: true,
      pickupLabel: nextLabel,
      pickupPoint: nextCoords,
      originPlace: resolvedOrigin,
      clearOriginPlace: resolvedOrigin == null,
      originZoneId: resolvedZoneId,
      clearError: true,
    );
    await _refreshQuotes();
    if (state.resolvedDestinationZoneId != null) {
      await _refreshCandidateRiders();
    }
  }

  Future<void> toggleFavoritePlace(String placeId) async {
    final store = favoritePlacesStore;
    if (store != null) {
      final updated = await store.togglePin(placeId);
      if (mounted) {
        state = state.copyWith(
          placeVisitCounts: updated.visitCounts,
          pinnedPlaceIds: updated.pinnedPlaceIds,
        );
      }
      return;
    }
    final nextPinned = Set<String>.from(state.pinnedPlaceIds);
    if (nextPinned.contains(placeId)) {
      nextPinned.remove(placeId);
    } else {
      nextPinned.add(placeId);
    }
    state = state.copyWith(pinnedPlaceIds: nextPinned);
  }

  Future<void> _recordPlaceVisit(String placeId) async {
    final store = favoritePlacesStore;
    if (store != null) {
      final updated = await store.recordVisit(placeId);
      if (mounted) {
        state = state.copyWith(
          placeVisitCounts: updated.visitCounts,
          pinnedPlaceIds: updated.pinnedPlaceIds,
        );
      }
      return;
    }
    final nextVisits = Map<String, int>.from(state.placeVisitCounts);
    nextVisits[placeId] = (nextVisits[placeId] ?? 0) + 1;
    state = state.copyWith(placeVisitCounts: nextVisits);
  }

  /// Selects a campus or off-campus place from the searchable Pickup dropdown.
  Future<void> selectPickupPlace(CampusPlace place) async {
    state = state.copyWith(
      hasCustomPickup: true,
      pickupLabel: place.name,
      pickupPoint: LatLng(place.lat, place.lng),
      originPlace: place,
      originZoneId: place.zoneId,
      clearError: true,
    );
    unawaited(_recordPlaceVisit(place.id));
    await _refreshQuotes();
    if (state.resolvedDestinationZoneId != null) {
      await _refreshCandidateRiders();
    }
  }

  Future<void> selectDestination(CampusPlace destination) async {
    state = state.copyWith(
      destinationPlace: destination,
      destinationZoneId: destination.zoneId,
      dropoffLabel: destination.name,
      dropoffPoint: LatLng(destination.lat, destination.lng),
      clearSelectedBiker: true,
      clearError: true,
    );
    unawaited(_recordPlaceVisit(destination.id));
    await Future.wait([
      _refreshQuotes(),
      _refreshCandidateRiders(),
    ]);
  }

  Future<void> selectZoneDestination(CampusZone zone) async {
    await selectDestination(
      CampusPlace(
        id: 'zone:${zone.id}',
        zoneId: zone.id,
        name: zone.name,
        category: 'AREA',
        lat: zone.centerLat,
        lng: zone.centerLng,
        isQuickPick: true,
        zone: ZoneRef(id: zone.id, code: zone.code, name: zone.name),
      ),
    );
  }

  /// Lets a student tap any off-campus lodge or custom spot on the map as their Drop-off destination.
  Future<void> setCustomDropoff({
    required String label,
    required LatLng coordinates,
  }) async {
    String? resolvedDestZoneId = state.destinationZoneId;
    var nextLabel = label;
    try {
      final snapped = await repository.snapNearestPlace(
        lat: coordinates.latitude,
        lng: coordinates.longitude,
      );
      resolvedDestZoneId = snapped.zone?.id ?? snapped.place.zoneId;
      if (snapped.zone != null) {
        nextLabel = 'Drop-off Pin (${snapped.zone!.name})';
      }
    } catch (_) {}

    state = state.copyWith(
      clearDestinationPlace: true,
      destinationZoneId: resolvedDestZoneId,
      dropoffLabel: nextLabel,
      dropoffPoint: coordinates,
      clearSelectedBiker: true,
      clearError: true,
    );
    await Future.wait([
      _refreshQuotes(),
      _refreshCandidateRiders(),
    ]);
  }

  void setPaymentMethod(PaymentMethod method) {
    state = state.copyWith(paymentMethod: method, clearError: true);
  }

  Future<void> setVehicleType(VehicleType type) async {
    if (state.vehicleType == type) return;
    state = state.copyWith(
      vehicleType: type,
      clearSelectedBiker: true,
      clearError: true,
    );
    await Future.wait([
      _refreshQuotes(),
      _refreshNearbyBikesSilently(),
    ]);
  }

  Future<TripModel?> requestBike() async {
    final dest = state.destinationPlace;
    final destZoneId = state.resolvedDestinationZoneId;
    final dropoffPoint =
        state.dropoffPoint ?? (dest != null ? LatLng(dest.lat, dest.lng) : null);

    if (destZoneId == null || dropoffPoint == null) {
      state = state.copyWith(errorMessage: 'Choose a campus or off-campus destination first.');
      return null;
    }

    state = state.copyWith(isRequesting: true, clearError: true);
    try {
      final originPlaceId =
          state.originPlace?.id.startsWith('zone:') == true ? null : state.originPlace?.id;
      final destinationPlaceId = dest?.id.startsWith('zone:') == true ? null : dest?.id;
      final trip = await repository.createRideRequest(
        pickupLabel: state.pickupLabel.trim().isEmpty ? 'FUD Pickup' : state.pickupLabel,
        pickupLat: state.pickupPoint.latitude,
        pickupLng: state.pickupPoint.longitude,
        originPlaceId: originPlaceId,
        originZoneId: state.resolvedOriginZoneId,
        destinationPlaceId: destinationPlaceId,
        destinationZoneId: destZoneId,
        dropoffLabel: state.dropoffLabel ?? dest?.name ?? 'Selected Destination',
        dropoffLat: dropoffPoint.latitude,
        dropoffLng: dropoffPoint.longitude,
        paymentMethod: state.paymentMethod,
        vehicleType: state.vehicleType,
        preferredBikerId: state.selectedBikerId,
      );
      state = state.copyWith(isRequesting: false);
      if (state.originPlace != null) {
        unawaited(_recordPlaceVisit(state.originPlace!.id));
      }
      if (dest != null) {
        unawaited(_recordPlaceVisit(dest.id));
      }
      return trip;
    } catch (e) {
      String message = 'Ride request failed. Check your wallet balance or connection.';
      if (e is DioException) {
        final data = e.response?.data;
        if (data is Map && data['message'] != null) {
          final raw = data['message'];
          if (raw is String && raw.isNotEmpty) {
            message = raw;
          } else if (raw is List && raw.isNotEmpty) {
            message = raw.first.toString();
          }
        } else if (e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout) {
          message = 'Cannot reach FUD Bike API server. Make sure you are connected.';
        }
      }
      state = state.copyWith(
        isRequesting: false,
        errorMessage: message,
      );
      return null;
    }
  }

  Future<void> _refreshQuotes() async {
    final originZoneId = state.resolvedOriginZoneId;
    final destZoneId = state.resolvedDestinationZoneId;
    if (originZoneId == null || destZoneId == null) {
      state = state.copyWith(
        quickQuotesByPlaceId: const {},
        clearQuote: true,
      );
      return;
    }

    FareQuote? activeQuote;
    try {
      activeQuote = await repository.quoteFare(
        originZoneId: originZoneId,
        destinationZoneId: destZoneId,
        vehicleType: state.vehicleType,
      );
    } catch (_) {}

    if (!mounted) return;
    state = state.copyWith(
      quickQuotesByPlaceId: const {},
      activeQuote: activeQuote,
      clearQuote: activeQuote == null,
    );
  }

  @override
  void dispose() {
    _gpsSub?.cancel();
    _socketStatusSub?.cancel();
    _catalogSub?.cancel();
    _bikesSub?.cancel();
    _catalogPollTimer?.cancel();
    _presenceHeartbeatTimer?.cancel();
    super.dispose();
  }
}

final studentHomeProvider =
    StateNotifierProvider<StudentHomeController, StudentHomeState>((ref) {
  return StudentHomeController(
    repository: ref.watch(campusBookingRepositoryProvider),
    favoritePlacesStore: ref.watch(favoritePlacesStoreProvider),
    socketClient: ref.watch(fudSocketClientProvider),
  );
});
