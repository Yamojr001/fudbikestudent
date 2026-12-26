import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';

class StudentTripRepository {
  StudentTripRepository({required this.apiClient});

  final FudApiClient apiClient;

  Future<TripModel?> fetchActiveTrip() => apiClient.getActiveTrip();

  Future<void> cancelTrip(String tripId, {String? reason}) async {
    await apiClient.rawDio.post<void>(
      '/trips/$tripId/cancel',
      data: {'reason': ?reason},
    );
  }

  Future<void> triggerSos({
    required String tripId,
    double? lat,
    double? lng,
    String? description,
  }) async {
    await apiClient.rawDio.post<void>(
      '/trips/$tripId/sos',
      data: {
        'lat': ?lat,
        'lng': ?lng,
        'description': ?description,
      },
    );
  }

  Future<void> rateTrip({
    required String tripId,
    required int rating,
    String? note,
  }) async {
    await apiClient.rawDio.post<void>(
      '/trips/$tripId/rate',
      data: {
        'rating': rating,
        'note': ?note,
      },
    );
  }

  Future<int> remindBiker(String tripId, {String? message}) async {
    final res = await apiClient.rawDio.post<Map<String, dynamic>>(
      '/trips/$tripId/remind-biker',
      data: {
        if (message != null && message.trim().isNotEmpty) 'message': message.trim(),
      },
    );
    return (res.data?['cooldownSeconds'] as num?)?.toInt() ?? 30;
  }
}

final studentTripRepositoryProvider = Provider<StudentTripRepository>((ref) {
  return StudentTripRepository(apiClient: ref.watch(fudApiClientProvider));
});
