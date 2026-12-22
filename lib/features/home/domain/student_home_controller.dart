import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../data/campus_booking_repository.dart';

class StudentHomeState {
  const StudentHomeState({
    this.isLoading = true,
    this.isRequesting = false,
    this.places = const [],
    this.nearbyBikes = const [],
    this.pickupLabel = 'Faculty of Computing',
    this.pickupPoint = FudCampusMap.fudCampusCenter,
    this.originPlace,
    this.destinationPlace,
    this.activeQuote,
    this.quickQuotesByPlaceId = const {},
    this.paymentMethod = PaymentMethod.wallet,
    this.errorMessage,
  });

  final bool isLoading;
  final bool isRequesting;
  final List<CampusPlace> places;
  final List<NearbyBikeMarker> nearbyBikes;
  final String pickupLabel;
  final LatLng pickupPoint;
  final CampusPlace? originPlace;
  final CampusPlace? destinationPlace;
  final FareQuote? activeQuote;
  final Map<String, FareQuote> quickQuotesByPlaceId;
  final PaymentMethod paymentMethod;
  final String? errorMessage;

  List<CampusPlace> get quickPlaces {
    final quick = places.where((p) => p.isQuickPick && p.id != originPlace?.id).toList();
    if (quick.length >= 4) return quick.take(4).toList();
    return places.where((p) => p.id != originPlace?.id).take(4).toList();
  }

  StudentHomeState copyWith({
    bool? isLoading,
    bool? isRequesting,
    List<CampusPlace>? places,
    List<NearbyBikeMarker>? nearbyBikes,
    String? pickupLabel,
    LatLng? pickupPoint,
    CampusPlace? originPlace,
    CampusPlace? destinationPlace,
    FareQuote? activeQuote,
    Map<String, FareQuote>? quickQuotesByPlaceId,
    PaymentMethod? paymentMethod,
    String? errorMessage,
    bool clearError = false,
    bool clearQuote = false,
  }) {
    return StudentHomeState(
      isLoading: isLoading ?? this.isLoading,
      isRequesting: isRequesting ?? this.isRequesting,
      places: places ?? this.places,
      nearbyBikes: nearbyBikes ?? this.nearbyBikes,
      pickupLabel: pickupLabel ?? this.pickupLabel,
      pickupPoint: pickupPoint ?? this.pickupPoint,
      originPlace: originPlace ?? this.originPlace,
      destinationPlace: destinationPlace ?? this.destinationPlace,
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
      var pickupPoint = FudCampusMap.fudCampusCenter;
      var pickupLabel = places.isNotEmpty ? places.first.name : 'Faculty of Computing';
      CampusPlace? snappedOrigin = places.isNotEmpty ? places.first : null;

      // Attempt high-accuracy GPS pickup auto-fill (always remains editable by student)
      try {
        final gpsPoint = await _gpsFetcher();
        if (gpsPoint != null) {
          pickupPoint = gpsPoint;
          final nearest = await repository.snapNearestPlace(
            lat: gpsPoint.latitude,
            lng: gpsPoint.longitude,
          );
          snappedOrigin = nearest.place;
          pickupLabel = nearest.place.name;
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
        places: places,
        nearbyBikes: nearby,
        pickupPoint: pickupPoint,
        pickupLabel: pickupLabel,
        originPlace: snappedOrigin,
        destinationPlace: defaultDest,
      );

      await _refreshQuotes();
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Could not load FUD campus places. Pull or tap Retry.',
      );
    }
  }

  /// Lets student manually edit pickup label or tap on map when indoor GPS drifts.
  Future<void> setCustomPickup({
    required String label,
    LatLng? coordinates,
    CampusPlace? place,
  }) async {
    final nextCoords =
        coordinates ?? (place != null ? LatLng(place.lat, place.lng) : state.pickupPoint);

    CampusPlace? resolvedOrigin = place ?? state.originPlace;
    if (place == null && coordinates != null) {
      try {
        final snapped = await repository.snapNearestPlace(
          lat: coordinates.latitude,
          lng: coordinates.longitude,
        );
        resolvedOrigin = snapped.place;
      } catch (_) {}
    }

    state = state.copyWith(
      pickupLabel: label,
      pickupPoint: nextCoords,
      originPlace: resolvedOrigin,
      clearError: true,
    );
    await _refreshQuotes();
  }

  Future<void> selectDestination(CampusPlace destination) async {
    state = state.copyWith(destinationPlace: destination, clearError: true);
    await _refreshQuotes();
  }

  void setPaymentMethod(PaymentMethod method) {
    state = state.copyWith(paymentMethod: method, clearError: true);
  }

  Future<TripModel?> requestBike() async {
    final dest = state.destinationPlace;
    if (dest == null) {
      state = state.copyWith(errorMessage: 'Choose a destination on campus first.');
      return null;
    }

    state = state.copyWith(isRequesting: true, clearError: true);
    try {
      final trip = await repository.createRideRequest(
        pickupLabel: state.pickupLabel.trim().isEmpty ? 'FUD Campus Pickup' : state.pickupLabel,
        pickupLat: state.pickupPoint.latitude,
        pickupLng: state.pickupPoint.longitude,
        originPlaceId: state.originPlace?.id,
        originZoneId: state.originPlace?.zoneId,
        destinationPlaceId: dest.id,
        destinationZoneId: dest.zoneId,
        dropoffLabel: dest.name,
        dropoffLat: dest.lat,
        dropoffLng: dest.lng,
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
    final origin = state.originPlace;
    if (origin == null) return;

    final quotes = <String, FareQuote>{};
    for (final quick in state.quickPlaces) {
      try {
        quotes[quick.id] = await repository.quoteFare(
          originZoneId: origin.zoneId,
          destinationZoneId: quick.zoneId,
        );
      } catch (_) {}
    }

    FareQuote? activeQuote;
    final dest = state.destinationPlace;
    if (dest != null) {
      activeQuote = quotes[dest.id];
      if (activeQuote == null) {
        try {
          activeQuote = await repository.quoteFare(
            originZoneId: origin.zoneId,
            destinationZoneId: dest.zoneId,
          );
        } catch (_) {}
      }
    }

    state = state.copyWith(
      quickQuotesByPlaceId: quotes,
      activeQuote: activeQuote,
    );
  }
}

final studentHomeProvider =
    StateNotifierProvider<StudentHomeController, StudentHomeState>((ref) {
  return StudentHomeController(repository: ref.watch(campusBookingRepositoryProvider));
});
