import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fud_core/fud_core.dart';
import 'package:fud_student_app/app/student_app.dart';
import 'package:fud_student_app/features/auth/presentation/student_id_verification_screen.dart';
import 'package:fud_student_app/features/home/data/campus_booking_repository.dart';
import 'package:fud_student_app/features/home/domain/student_home_controller.dart';
import 'package:fud_student_app/features/home/presentation/student_home_screen.dart';
import 'package:fud_student_app/features/trip/data/student_trip_repository.dart';
import 'package:fud_student_app/features/trip/domain/student_active_trip_controller.dart';
import 'package:fud_student_app/features/trip/presentation/student_live_trip_screen.dart';
import 'package:google_fonts/google_fonts.dart';

class _FakeBookingRepo extends CampusBookingRepository {
  _FakeBookingRepo(FudApiClient client) : super(apiClient: client);

  @override
  Future<List<CampusPlace>> listCampusPlaces({String? query}) async => const [
        CampusPlace(
          id: 'p_comp',
          zoneId: 'z_comp',
          name: 'Faculty of Computing',
          category: 'FACULTY',
          lat: 11.7104,
          lng: 9.3826,
          isQuickPick: true,
        ),
        CampusPlace(
          id: 'p_edu',
          zoneId: 'z_edu',
          name: 'Faculty of Education',
          category: 'FACULTY',
          lat: 11.7131,
          lng: 9.3852,
          isQuickPick: true,
        ),
      ];

  @override
  Future<List<NearbyBikeMarker>> listNearbyBikes({
    required double lat,
    required double lng,
    VehicleType? vehicleType,
  }) async =>
      const [
        NearbyBikeMarker(
          lat: 11.7105,
          lng: 9.3827,
          headingDeg: 90,
          motionState: 'MOVING',
          distanceMeters: 45,
        ),
      ];

  @override
  Future<List<CandidateRider>> listCandidateBikers({
    required double lat,
    required double lng,
    int limit = 5,
    VehicleType? vehicleType,
  }) async =>
      const [
        CandidateRider(
          bikerId: 'b_cand_1',
          fullName: 'Sadiq Abubakar',
          plateNumber: 'JGW-412-QA',
          ratingAvg: 4.9,
          completedTripsCount: 28,
          lat: 11.7105,
          lng: 9.3827,
          headingDeg: 90,
          speedMps: 4.5,
          motionState: 'MOVING',
          distanceMeters: 60,
          etaMinutes: 2,
          availabilityStatus: 'AVAILABLE',
        ),
      ];

  @override
  Future<FareQuote> quoteFare({
    String? originPlaceId,
    String? destinationPlaceId,
    String? originZoneId,
    String? destinationZoneId,
    VehicleType? vehicleType,
  }) async =>
      const FareQuote(
        fareKobo: 15000,
        studentTotalKobo: 15000,
        appFeeKobo: 1000,
        bikerNetWalletKobo: 14000,
        estMinutes: 4,
        feeModel: 'BIKER_CHARGED',
      );
}

class _FakeTripRepo extends StudentTripRepository {
  _FakeTripRepo(FudApiClient client) : super(apiClient: client);

  bool sosCalled = false;

  @override
  Future<void> triggerSos({
    required String tripId,
    double? lat,
    double? lng,
    String? description,
  }) async {
    sosCalled = true;
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  final testConfig = AppConfig.forEnvironment(
    FudEnvironment.dev,
    baseAppName: 'FUD Bike Student',
  );

  testWidgets('FudStudentApp routes unauthenticated users to Google + Email OTP sign-in',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(testConfig),
          tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
        ],
        child: FudStudentApp(config: testConfig, useNetworkMapTiles: false),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with Email / PIN'), findsOneWidget);
  });

  testWidgets('StudentIdVerificationScreen switches between FUD Reg Number and NIN',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(testConfig),
          tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
        ],
        child: MaterialApp(
          theme: FudTheme.light(),
          home: const StudentIdVerificationScreen(),
        ),
      ),
    );

    expect(find.text('FUD Reg Number'), findsAtLeastNWidgets(1));
    await tester.tap(find.text('NIN'));
    await tester.pump();
    expect(find.text('11-Digit NIN'), findsOneWidget);
  });

  testWidgets('StudentHomeScreen shows editable pickup, fixed fare ₦150, and Request a Bike CTA',
      (tester) async {
    final storage = InMemoryTokenStorage();
    final api = FudApiClient(config: testConfig, tokenStorage: storage);
    final fakeRepo = _FakeBookingRepo(api);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(testConfig),
          tokenStorageProvider.overrideWithValue(storage),
          campusBookingRepositoryProvider.overrideWithValue(fakeRepo),
          studentHomeProvider.overrideWith(
            (ref) => StudentHomeController(
              repository: fakeRepo,
              gpsFetcher: () async => null,
              enableLocationStream: false,
            ),
          ),
        ],
        child: MaterialApp(
          theme: FudTheme.light(),
          home: Scaffold(
            body: StudentHomeScreen(
              useNetworkMapTiles: false,
              onTripCreated: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Where to?'), findsOneWidget);
    expect(find.text('Pickup (GPS — Editable)'), findsOneWidget);
    // Prices must NOT appear on places before the passenger selects a destination
    expect(find.text('₦150'), findsNothing);
    expect(find.text('1 bikes nearby'), findsOneWidget);

    // Open Destination dropdown and select Faculty of Education -> fixed fare + closest riders + saved favorite appear
    await tester.tap(find.text('Destination'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Faculty of Education'));
    await tester.pumpAndSettle();

    expect(find.text('₦150'), findsAtLeastNWidgets(1));
    expect(find.text('Sadiq Abubakar'), findsOneWidget);
    expect(find.text('4.9'), findsAtLeastNWidgets(1));
    expect(find.text('Favorites & Most Visited'), findsOneWidget);
    expect(find.text('Request a Bike'), findsOneWidget);
  });

  testWidgets('StudentLiveTripScreen displays 4-digit PIN, verified biker, and confirmed SOS guard',
      (tester) async {
    final storage = InMemoryTokenStorage();
    final api = FudApiClient(config: testConfig, tokenStorage: storage);
    final socket = FudSocketClient(config: testConfig, tokenStorage: storage);
    final fakeTripRepo = _FakeTripRepo(api);
    final tripController = StudentActiveTripController(
      repository: fakeTripRepo,
      socketClient: socket,
    );

    tripController.setActiveTrip(
      TripModel(
        id: 'trip_live_1',
        status: TripStatus.assigned,
        pickupLabel: 'Computing',
        pickupLat: 11.7104,
        pickupLng: 9.3826,
        dropoffLabel: 'Education',
        dropoffLat: 11.7131,
        dropoffLng: 9.3852,
        originZoneId: 'z_comp',
        destinationZoneId: 'z_edu',
        fareKobo: 15000,
        appFeeKobo: 1000,
        bikerNetWalletKobo: 14000,
        estMinutes: 3,
        paymentMethod: PaymentMethod.wallet,
        pinCode: '4829',
        createdAt: DateTime.utc(2026, 12, 22, 6, 0),
        biker: const TripParticipantBiker(
          id: 'b_1',
          fullName: 'Sadiq Abubakar',
          plateNumber: 'JGW-412-QA',
          verified: true,
        ),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(testConfig),
          tokenStorageProvider.overrideWithValue(storage),
          studentActiveTripProvider.overrideWith((_) => tripController),
        ],
        child: MaterialApp(
          theme: FudTheme.light(),
          home: const StudentLiveTripScreen(useNetworkMapTiles: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('4829'), findsOneWidget);
    expect(find.text('Sadiq Abubakar'), findsOneWidget);
    expect(find.text('JGW-412-QA'), findsOneWidget);
    expect(find.text('Remind Biker'), findsOneWidget);

    // Tapping Security SOS opens confirmation dialog before firing API
    await tester.ensureVisible(find.text('Security SOS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Security SOS'));
    await tester.pumpAndSettle();
    expect(fakeTripRepo.sosCalled, isFalse);

    await tester.tap(find.text('Send SOS Now'));
    await tester.pumpAndSettle();
    expect(fakeTripRepo.sosCalled, isTrue);

    socket.dispose();
  });
}
