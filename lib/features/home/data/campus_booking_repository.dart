import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';

class CampusBookingRepository {
  CampusBookingRepository({required this.apiClient});

  final FudApiClient apiClient;

  Future<List<CampusZone>> listCampusZones() {
    return apiClient.listCampusZones();
  }

  Future<List<CampusPlace>> listCampusPlaces({String? query}) {
    return apiClient.listCampusPlaces(query: query);
  }

  Future<NearestPlaceMatch> snapNearestPlace({
    required double lat,
    required double lng,
  }) {
    return apiClient.findNearestCampusPlace(lat: lat, lng: lng);
  }

  Future<List<NearbyBikeMarker>> listNearbyBikes({
    required double lat,
    required double lng,
    VehicleType? vehicleType,
  }) {
    return apiClient.getNearbyBikes(lat: lat, lng: lng, vehicleType: vehicleType);
  }

  Future<List<CandidateRider>> listCandidateBikers({
    required double lat,
    required double lng,
    int limit = 5,
    VehicleType? vehicleType,
  }) {
    return apiClient.getCandidateBikers(
      lat: lat,
      lng: lng,
      limit: limit,
      vehicleType: vehicleType,
    );
  }

  Future<FareQuote> quoteFare({
    String? originPlaceId,
    String? destinationPlaceId,
    String? originZoneId,
    String? destinationZoneId,
    VehicleType? vehicleType,
  }) {
    return apiClient.getFareQuote(
      originPlaceId: originPlaceId,
      destinationPlaceId: destinationPlaceId,
      originZoneId: originZoneId,
      destinationZoneId: destinationZoneId,
      vehicleType: vehicleType,
    );
  }

  Future<TripModel> createRideRequest({
    required String pickupLabel,
    required double pickupLat,
    required double pickupLng,
    required PaymentMethod paymentMethod,
    VehicleType vehicleType = VehicleType.motorcycle,
    String? originPlaceId,
    String? originZoneId,
    String? destinationPlaceId,
    String? destinationZoneId,
    String? dropoffLabel,
    double? dropoffLat,
    double? dropoffLng,
    String? preferredBikerId,
  }) async {
    final res = await apiClient.rawDio.post<Map<String, dynamic>>(
      '/trips',
      data: {
        'pickupLabel': pickupLabel,
        'pickupLat': double.parse(pickupLat.toStringAsFixed(7)),
        'pickupLng': double.parse(pickupLng.toStringAsFixed(7)),
        'paymentMethod': paymentMethod == PaymentMethod.wallet ? 'WALLET' : 'CASH',
        'vehicleType': vehicleType.apiValue,
        'originPlaceId': ?originPlaceId,
        'originZoneId': ?originZoneId,
        'destinationPlaceId': ?destinationPlaceId,
        'destinationZoneId': ?destinationZoneId,
        'dropoffLabel': ?dropoffLabel,
        'dropoffLat': ?(dropoffLat != null ? double.parse(dropoffLat.toStringAsFixed(7)) : null),
        'dropoffLng': ?(dropoffLng != null ? double.parse(dropoffLng.toStringAsFixed(7)) : null),
        'preferredBikerId': ?preferredBikerId,
      },
    );
    return TripModel.fromJson(res.data!);
  }
}

final campusBookingRepositoryProvider = Provider<CampusBookingRepository>((ref) {
  return CampusBookingRepository(apiClient: ref.watch(fudApiClientProvider));
});
