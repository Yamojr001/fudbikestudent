import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../data/campus_booking_repository.dart';

class StudentHomeState {
  const StudentHomeState({
    this.isLoading = true,
    this.isRequesting = false,
    this.zones = const [],
    this.places = const [],
    this.nearbyBikes = const [],
    this.pickupLabel = 'Faculty of Computing',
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
    this.errorMessage,
  });

  final bool isLoading;
  final bool isRequesting;
  final List<CampusZone> zones;
  final List<CampusPlace> places;
  final List<NearbyBikeMarker> nearbyBikes;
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
  final String? errorMessage;

  String? get resolvedOriginZoneId => originZoneId ?? originPlace?.zoneId;
  String? get resolvedDestinationZoneId => destinationZoneId ?? destinationPlace?.zoneId;

  List<CampusPlace> get quickPlaces {
    final quick = places.where((p) => p.isQuickPick && p.id != originPlace?.id).toList();
    if (quick.length >= 4) return quick.take(4).toList();
    return places.where((p) => p.id != originPlace?.id).take(4).toList();
  }

  StudentHomeState copyWith({
    bool? isLoading,
    bool? isRequesting,
    List<CampusZone>? zones,
    List<CampusPlace>? places,
    List<NearbyBikeMarker>? nearbyBikes,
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
    String? errorMessage,
    bool clearOriginPlace = false,
    bool clearDestinationPlace = false,
    bool clearError = false,
    bool clearQuote = false,
  }) {
    return StudentHomeState(
      isLoading: isLoading ?? this.isLoading,
      isRequesting: isRequesting ?? this.isRequesting,
      zones: zones ?? this.zones,
      places: places ?? this.places,
      nearbyBikes: nearbyBikes ?? this.nearbyBikes,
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
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

typedef CampusGpsFetcher = Future<LatLng?> Function();

class StudentHomeController extends StateNotifier<StudentHomeState> {
  StudentHomeController({
    required this.repository,
    CampusGpsFetcher? gpsFetcher,
  })  : _gpsFetcher = gpsFetcher ?? _defaultGpsFetcher,
        super(const StudentHomeState());

  final CampusBookingRepository repository;
  final CampusGpsFetcher _gpsFetcher;

  static Future<LatLng?> _defaultGpsFetcher() async {
    final permission = await Geolocator.checkPermission();
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      return null;
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        timeLimit: Duration(seconds: 6),
      ),
    );
    return LatLng(pos.latitude, pos.longitude);
  }

  Future<void> loadCampusData() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final places = await repository.listCampusPlaces();
      List<CampusZone> zones = const [];
      try {
        zones = await repository.listCampusZones();
      } catch (_) {}

      var pickupPoint = FudCampusMap.fudCampusCenter;
      var pickupLabel = places.isNotEmpty ? places.first.name : 'Faculty of Computing';
      CampusPlace? snappedOrigin = places.isNotEmpty ? places.first : null;
      String? originZoneId = snappedOrigin?.zoneId;

      // Attempt high-accuracy GPS pickup auto-fill (supports BOTH campus & off-campus student lodges)
      try {
        final gpsPoint = await _gpsFetcher();
        if (gpsPoint != null) {
          pickupPoint = gpsPoint;
          final nearest = await repository.snapNearestPlace(
            lat: gpsPoint.latitude,
            lng: gpsPoint.longitude,
          );
          originZoneId = nearest.zone?.id ?? nearest.place.zoneId;
          if (nearest.distanceMeters <= 120) {
            snappedOrigin = nearest.place;
            pickupLabel = nearest.place.name;
          } else {
            // Preserve the student's actual off-campus or custom GPS coordinates & label by zone
            snappedOrigin = null;
            pickupLabel = nearest.zone != null
                ? 'My Location (${nearest.zone!.name})'
                : 'My Location (Off-Campus GPS)';
          }
        }
      } catch (_) {
        // Gracefully fall back to seeded campus center if GPS is disabled or indoors
      }

      final nearby = await repository.listNearbyBikes(
        lat: pickupPoint.latitude,
        lng: pickupPoint.longitude,
      );

      final defaultDest = places.where((p) => p.id != snappedOrigin?.id).firstOrNull;
      state = state.copyWith(
        isLoading: false,
        zones: zones,
        places: places,
        nearbyBikes: nearby,
        pickupPoint: pickupPoint,
        pickupLabel: pickupLabel,
        originPlace: snappedOrigin,
        clearOriginPlace: snappedOrigin == null,
        originZoneId: originZoneId,
        destinationPlace: defaultDest,
        destinationZoneId: defaultDest?.zoneId,
        dropoffLabel: defaultDest?.name,
        dropoffPoint: defaultDest != null ? LatLng(defaultDest.lat, defaultDest.lng) : null,
      );

      await _refreshQuotes();
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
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
      pickupLabel: nextLabel,
      pickupPoint: nextCoords,
      originPlace: resolvedOrigin,
      clearOriginPlace: resolvedOrigin == null,
      originZoneId: resolvedZoneId,
      clearError: true,
    );
    await _refreshQuotes();
  }

  Future<void> selectDestination(CampusPlace destination) async {
    state = state.copyWith(
      destinationPlace: destination,
      destinationZoneId: destination.zoneId,
      dropoffLabel: destination.name,
      dropoffPoint: LatLng(destination.lat, destination.lng),
      clearError: true,
    );
    await _refreshQuotes();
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
      clearError: true,
    );
    await _refreshQuotes();
  }

  void setPaymentMethod(PaymentMethod method) {
    state = state.copyWith(paymentMethod: method, clearError: true);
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
      final trip = await repository.createRideRequest(
        pickupLabel: state.pickupLabel.trim().isEmpty ? 'FUD Pickup' : state.pickupLabel,
        pickupLat: state.pickupPoint.latitude,
        pickupLng: state.pickupPoint.longitude,
        originPlaceId: state.originPlace?.id,
        originZoneId: state.resolvedOriginZoneId,
        destinationPlaceId: dest?.id,
        destinationZoneId: destZoneId,
        dropoffLabel: state.dropoffLabel ?? dest?.name ?? 'Selected Destination',
        dropoffLat: dropoffPoint.latitude,
        dropoffLng: dropoffPoint.longitude,
        paymentMethod: state.paymentMethod,
      );
      state = state.copyWith(isRequesting: false);
      return trip;
    } catch (e) {
      state = state.copyWith(
        isRequesting: false,
        errorMessage: 'Ride request failed. Check your wallet balance or connection.',
      );
      return null;
    }
  }

  Future<void> _refreshQuotes() async {
    final originZoneId = state.resolvedOriginZoneId;
    if (originZoneId == null) return;

    final quotes = <String, FareQuote>{};
    for (final quick in state.quickPlaces) {
      try {
        quotes[quick.id] = await repository.quoteFare(
          originZoneId: originZoneId,
          destinationZoneId: quick.zoneId,
        );
      } catch (_) {}
    }

    FareQuote? activeQuote;
    final dest = state.destinationPlace;
    final destZoneId = state.resolvedDestinationZoneId;
    if (dest != null) {
      activeQuote = quotes[dest.id];
    }
    if (activeQuote == null && destZoneId != null) {
      try {
        activeQuote = await repository.quoteFare(
          originZoneId: originZoneId,
          destinationZoneId: destZoneId,
        );
      } catch (_) {}
    }

    state = state.copyWith(
      quickQuotesByPlaceId: quotes,
      activeQuote: activeQuote,
      clearQuote: activeQuote == null,
    );
  }
}

final studentHomeProvider =
    StateNotifierProvider<StudentHomeController, StudentHomeState>((ref) {
  return StudentHomeController(repository: ref.watch(campusBookingRepositoryProvider));
});
