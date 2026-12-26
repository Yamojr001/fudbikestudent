import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:latlong2/latlong.dart';
import '../data/student_trip_repository.dart';

class StudentActiveTripState {
  const StudentActiveTripState({
    this.isLoading = false,
    this.activeTrip,
    this.completedTripForRating,
    this.liveBikerLocation,
    this.liveTrail = const [],
    this.sosAlertSent = false,
    this.isSendingReminder = false,
    this.remindCooldownSeconds = 0,
    this.errorMessage,
  });

  final bool isLoading;
  final TripModel? activeTrip;
  final TripModel? completedTripForRating;
  final LiveBikerLocation? liveBikerLocation;
  final List<LatLng> liveTrail;
  final bool sosAlertSent;
  final bool isSendingReminder;
  final int remindCooldownSeconds;
  final String? errorMessage;

  StudentActiveTripState copyWith({
    bool? isLoading,
    TripModel? activeTrip,
    TripModel? completedTripForRating,
    LiveBikerLocation? liveBikerLocation,
    List<LatLng>? liveTrail,
    bool? sosAlertSent,
    bool? isSendingReminder,
    int? remindCooldownSeconds,
    String? errorMessage,
    bool clearActiveTrip = false,
    bool clearCompletedTrip = false,
    bool clearError = false,
  }) {
    return StudentActiveTripState(
      isLoading: isLoading ?? this.isLoading,
      activeTrip: clearActiveTrip ? null : (activeTrip ?? this.activeTrip),
      completedTripForRating: clearCompletedTrip
          ? null
          : (completedTripForRating ?? this.completedTripForRating),
      liveBikerLocation: liveBikerLocation ?? this.liveBikerLocation,
      liveTrail: liveTrail ?? this.liveTrail,
      sosAlertSent: sosAlertSent ?? this.sosAlertSent,
      isSendingReminder: isSendingReminder ?? this.isSendingReminder,
      remindCooldownSeconds: remindCooldownSeconds ?? this.remindCooldownSeconds,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Technical Design Guide Section 10:
/// Single source of truth for the current trip — hydrates via `GET /trips/active`
/// then listens to Socket.IO events (`trip:*` and `trip:biker_location`) and updates itself.
class StudentActiveTripController extends StateNotifier<StudentActiveTripState> {
  StudentActiveTripController({
    required this.repository,
    required this.socketClient,
    this.alertService,
  }) : super(const StudentActiveTripState()) {
    _listenToSocket();
  }

  final StudentTripRepository repository;
  final FudSocketClient socketClient;
  final FudAlertService? alertService;

  StreamSubscription<Map<String, dynamic>>? _tripSub;
  StreamSubscription<LiveBikerLocation>? _locationSub;
  Timer? _activeTripSyncTimer;
  Timer? _remindCooldownTimer;
  String? _rungAssignedTripId;
  String? _rungArrivingTripId;

  void _ensureSyncTimerRunning() {
    if (_activeTripSyncTimer != null) return;
    _activeTripSyncTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted && state.activeTrip != null && !state.isLoading) {
        hydrate(silent: true);
      }
    });
  }

  void _stopSyncTimer() {
    _activeTripSyncTimer?.cancel();
    _activeTripSyncTimer = null;
  }

  void _listenToSocket() {
    _tripSub = socketClient.tripEventStream.listen((payload) {
      final event = payload['event'] as String?;
      if (event == 'trip:completed') {
        _stopSyncTimer();
        final rawTrip = payload['trip'];
        final completed = rawTrip is Map
            ? TripModel.fromJson(Map<String, dynamic>.from(rawTrip))
            : state.activeTrip;
        state = state.copyWith(
          clearActiveTrip: true,
          completedTripForRating: completed,
          sosAlertSent: false,
        );
      } else if (event == 'trip:cancelled') {
        _stopSyncTimer();
        state = state.copyWith(clearActiveTrip: true, sosAlertSent: false);
      } else if (event == 'trip:no_bikers_available') {
        _stopSyncTimer();
        state = state.copyWith(
          clearActiveTrip: true,
          sosAlertSent: false,
          errorMessage: payload['reason']?.toString() ??
              'No verified campus biker accepted in time. Tap Request a Bike to try again.',
        );
      } else {
        if (event == 'trip:started') {
          final current = state.activeTrip;
          if (current != null && current.status != TripStatus.inProgress) {
            state = state.copyWith(
              activeTrip: TripModel(
                id: current.id,
                status: TripStatus.inProgress,
                pickupLabel: current.pickupLabel,
                pickupLat: current.pickupLat,
                pickupLng: current.pickupLng,
                dropoffLabel: current.dropoffLabel,
                dropoffLat: current.dropoffLat,
                dropoffLng: current.dropoffLng,
                originZoneId: current.originZoneId,
                destinationZoneId: current.destinationZoneId,
                fareKobo: current.fareKobo,
                appFeeKobo: current.appFeeKobo,
                bikerNetWalletKobo: current.bikerNetWalletKobo,
                estMinutes: current.estMinutes,
                paymentMethod: current.paymentMethod,
                pinCode: current.pinCode,
                shareToken: current.shareToken,
                createdAt: current.createdAt,
                biker: current.biker,
                student: current.student,
                motionTrail: current.motionTrail,
              ),
            );
          }
        } else if (event == 'trip:assigned') {
          final tripId = payload['tripId']?.toString() ?? state.activeTrip?.id;
          if (tripId != null && _rungAssignedTripId != tripId) {
            _rungAssignedTripId = tripId;
            unawaited(
              alertService?.ringAlert(
                title: 'Driver Confirmed & On The Way!',
                body: 'Your verified FUD Campus Bike rider is heading to your pickup.',
              ),
            );
          }
        } else if (event == 'trip:updated' &&
            payload['status']?.toString().toUpperCase() == 'ARRIVED') {
          final tripId = payload['tripId']?.toString() ?? state.activeTrip?.id;
          if (tripId != null && _rungArrivingTripId != tripId) {
            _rungArrivingTripId = tripId;
            unawaited(
              alertService?.ringAlert(
                title: 'Your FUD Bike Driver Is Around!',
                body: 'Head to your pickup point and share your 4-digit boarding PIN.',
              ),
            );
          }
        }
        hydrate(silent: true);
      }
    });

    _locationSub = socketClient.bikerLocationStream.listen((loc) {
      final nextTrail = <LatLng>[...state.liveTrail, LatLng(loc.lat, loc.lng)];
      state = state.copyWith(
        liveBikerLocation: loc,
        liveTrail: nextTrail,
      );
      final trip = state.activeTrip;
      if (trip != null &&
          (trip.status == TripStatus.assigned || trip.status == TripStatus.arrived) &&
          _rungArrivingTripId != trip.id) {
        final distMeters = MotionRecorder.haversineMeters(
          loc.lat,
          loc.lng,
          trip.pickupLat,
          trip.pickupLng,
        );
        if (distMeters <= 120) {
          _rungArrivingTripId = trip.id;
          unawaited(
            alertService?.ringAlert(
              title: 'Your FUD Bike Driver Is Around!',
              body: 'Your rider is within ${distMeters.round()}m of your pickup.',
            ),
          );
        }
      }
    });
  }

  Future<void> hydrate({bool silent = false}) async {
    if (!silent) {
      state = state.copyWith(isLoading: true, clearError: true);
    }
    try {
      final trip = await repository.fetchActiveTrip();
      if (trip == null) {
        _stopSyncTimer();
        state = state.copyWith(isLoading: false, clearActiveTrip: true);
        return;
      }
      _ensureSyncTimerRunning();
      final prevStatus = state.activeTrip?.status;
      if (trip.status == TripStatus.assigned &&
          prevStatus != TripStatus.assigned &&
          _rungAssignedTripId != trip.id) {
        _rungAssignedTripId = trip.id;
        unawaited(
          alertService?.ringAlert(
            title: 'Driver Confirmed & On The Way!',
            body: 'Your verified FUD Campus Bike rider is heading to your pickup.',
          ),
        );
      } else if (trip.status == TripStatus.arrived &&
          prevStatus != TripStatus.arrived &&
          _rungArrivingTripId != trip.id) {
        _rungArrivingTripId = trip.id;
        unawaited(
          alertService?.ringAlert(
            title: 'Your FUD Bike Driver Is Around!',
            body: 'Head to your pickup point and share your 4-digit boarding PIN.',
          ),
        );
      }
      final trail = trip.motionTrail.map((pt) => LatLng(pt.lat, pt.lng)).toList();
      state = state.copyWith(
        isLoading: false,
        activeTrip: trip,
        liveBikerLocation: trip.biker?.liveLocation ?? state.liveBikerLocation,
        liveTrail: trail.isNotEmpty ? trail : state.liveTrail,
      );
    } catch (_) {
      if (!silent) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Unable to sync live trip. Tap refresh.',
        );
      }
    }
  }

  void setActiveTrip(TripModel trip) {
    _ensureSyncTimerRunning();
    state = StudentActiveTripState(
      activeTrip: trip,
      liveBikerLocation: trip.biker?.liveLocation,
      liveTrail: trip.motionTrail.map((pt) => LatLng(pt.lat, pt.lng)).toList(),
    );
  }

  Future<void> cancelCurrentTrip({String? reason}) async {
    final trip = state.activeTrip;
    if (trip == null) return;
    try {
      await repository.cancelTrip(trip.id, reason: reason);
      state = state.copyWith(clearActiveTrip: true, sosAlertSent: false, clearError: true);
    } catch (_) {
      state = state.copyWith(errorMessage: 'Could not cancel trip right now.');
    }
  }

  Future<void> sendConfirmedSos() async {
    final trip = state.activeTrip;
    if (trip == null) return;
    try {
      await repository.triggerSos(
        tripId: trip.id,
        lat: state.liveBikerLocation?.lat ?? trip.pickupLat,
        lng: state.liveBikerLocation?.lng ?? trip.pickupLng,
        description: 'Student triggered Campus Security SOS during active trip',
      );
      state = state.copyWith(sosAlertSent: true, clearError: true);
    } catch (_) {
      state = state.copyWith(
        errorMessage: 'SOS network send failed — please call FUD Security Dispatch directly.',
      );
    }
  }

  Future<bool> sendBikerReminder({String? message}) async {
    final trip = state.activeTrip;
    if (trip == null || state.isSendingReminder || state.remindCooldownSeconds > 0) {
      return false;
    }
    state = state.copyWith(isSendingReminder: true, clearError: true);
    try {
      final cooldown = await repository.remindBiker(trip.id, message: message);
      _startRemindCooldown(cooldown);
      state = state.copyWith(isSendingReminder: false);
      return true;
    } catch (e) {
      String err = 'Could not send reminder right now.';
      if (e is DioException && e.response?.data is Map) {
        final msg = (e.response!.data as Map)['message'];
        if (msg is String && msg.isNotEmpty) err = msg;
      }
      state = state.copyWith(isSendingReminder: false, errorMessage: err);
      return false;
    }
  }

  void _startRemindCooldown(int seconds) {
    _remindCooldownTimer?.cancel();
    final initial = seconds > 0 ? seconds : 30;
    state = state.copyWith(remindCooldownSeconds: initial);
    _remindCooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = state.remindCooldownSeconds - 1;
      if (next <= 0) {
        timer.cancel();
        state = state.copyWith(remindCooldownSeconds: 0);
      } else {
        state = state.copyWith(remindCooldownSeconds: next);
      }
    });
  }

  Future<void> submitRating(int rating, {String? note}) async {
    final completed = state.completedTripForRating;
    if (completed == null) return;
    try {
      await repository.rateTrip(tripId: completed.id, rating: rating, note: note);
    } finally {
      state = state.copyWith(clearCompletedTrip: true);
    }
  }

  void dismissRating() {
    state = state.copyWith(clearCompletedTrip: true);
  }

  @override
  void dispose() {
    _stopSyncTimer();
    _remindCooldownTimer?.cancel();
    _tripSub?.cancel();
    _locationSub?.cancel();
    super.dispose();
  }
}

final studentActiveTripProvider =
    StateNotifierProvider<StudentActiveTripController, StudentActiveTripState>((ref) {
  return StudentActiveTripController(
    repository: ref.watch(studentTripRepositoryProvider),
    socketClient: ref.watch(fudSocketClientProvider),
    alertService: ref.watch(fudAlertServiceProvider),
  );
});
