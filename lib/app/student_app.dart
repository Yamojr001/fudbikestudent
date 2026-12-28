import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import '../features/auth/domain/student_auth_controller.dart';
import '../features/auth/presentation/student_id_verification_screen.dart';
import '../features/auth/presentation/student_sign_in_screen.dart';
import '../features/history/presentation/student_history_screen.dart';
import '../features/home/presentation/student_home_screen.dart';
import '../features/safety/presentation/student_safety_screen.dart';
import '../features/trip/domain/student_active_trip_controller.dart';
import '../features/trip/presentation/student_live_trip_screen.dart';
import '../features/wallet/presentation/student_wallet_screen.dart';

class FudStudentApp extends StatelessWidget {
  const FudStudentApp({
    super.key,
    required this.config,
    this.useNetworkMapTiles = true,
  });

  final AppConfig config;
  final bool useNetworkMapTiles;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: config.appName,
      debugShowCheckedModeBanner: false,
      theme: FudTheme.light(),
      home: _StudentRootRouter(useNetworkMapTiles: useNetworkMapTiles),
    );
  }
}

class _StudentRootRouter extends ConsumerStatefulWidget {
  const _StudentRootRouter({required this.useNetworkMapTiles});

  final bool useNetworkMapTiles;

  @override
  ConsumerState<_StudentRootRouter> createState() => _StudentRootRouterState();
}

class _StudentRootRouterState extends ConsumerState<_StudentRootRouter> {
  int _tabIndex = 0;
  String? _shownRatingTripId;
  bool _splashHoldActive = false;
  StreamSubscription<List<String>>? _realtimeSub;
  StreamSubscription<Map<String, dynamic>>? _walletSub;
  StreamSubscription<Map<String, dynamic>>? _tripEventSub;

  @override
  void initState() {
    super.initState();
    _splashHoldActive = widget.useNetworkMapTiles;
    final socket = ref.read(fudSocketClientProvider);
    _realtimeSub = socket.realtimeChangedStream.listen((topics) {
      if (!mounted) return;
      if (topics.contains('trips') || topics.contains('*')) {
        ref.invalidate(studentTripHistoryProvider);
      }
      if (topics.contains('overview') || topics.contains('*')) {
        ref.invalidate(studentWalletProvider);
      }
    });
    _walletSub = socket.walletUpdatedStream.listen((_) {
      if (mounted) ref.invalidate(studentWalletProvider);
    });
    _tripEventSub = socket.tripEventStream.listen((payload) {
      final event = payload['event'] as String?;
      if (mounted && (event == 'trip:completed' || event == 'trip:cancelled')) {
        ref.invalidate(studentTripHistoryProvider);
        ref.invalidate(studentWalletProvider);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      ref.read(fudAlertServiceProvider).ensureInitialized();
      final minSplash = _splashHoldActive
          ? Future<void>.delayed(const Duration(milliseconds: 1800))
          : Future<void>.value();
      await Future.wait([
        ref.read(studentAuthProvider.notifier).bootstrap(),
        minSplash,
      ]);
      if (mounted && _splashHoldActive) {
        setState(() => _splashHoldActive = false);
      }
      if (ref.read(studentAuthProvider).stage == StudentAuthStage.authenticated) {
        await ref.read(studentActiveTripProvider.notifier).hydrate();
      }
    });
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    _walletSub?.cancel();
    _tripEventSub?.cancel();
    super.dispose();
  }

  Future<void> _openPostTripRatingSheet(TripModel trip) async {
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FudColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(FudTheme.radiusMd)),
      ),
      builder: (_) => FudRateRiderSheet(
        riderName: trip.bikerName ?? 'Your FUD Rider',
        plateNumber: trip.bikerPlate,
        routeLabel: '${trip.pickupLabel} → ${trip.dropoffLabel}',
        onSubmit: (rating, note) async {
          await ref
              .read(studentActiveTripProvider.notifier)
              .submitRating(rating, note: note);
          ref.invalidate(studentTripHistoryProvider);
        },
      ),
    );
    if (mounted) {
      ref.read(studentActiveTripProvider.notifier).dismissRating();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(studentAuthProvider);
    final tripState = ref.watch(studentActiveTripProvider);

    ref.listen<StudentActiveTripState>(studentActiveTripProvider, (prev, next) {
      final completed = next.completedTripForRating;
      if (completed != null && _shownRatingTripId != completed.id) {
        _shownRatingTripId = completed.id;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _openPostTripRatingSheet(completed);
        });
      }
    });

    if (_splashHoldActive || auth.stage == StudentAuthStage.loading) {
      return const FudSplashScreen(
        roleLabel: 'Student Mobility',
        statusMessage: 'Connecting to Federal University Dutse...',
      );
    }

    return switch (auth.stage) {
      StudentAuthStage.loading => const FudSplashScreen(
          roleLabel: 'Student Mobility',
        ),
      StudentAuthStage.unauthenticated => const StudentSignInScreen(),
      StudentAuthStage.locked => FudQuickUnlockScreen(
          user: auth.user!,
          appRoleLabel: 'Student',
          onUnlocked: () => ref.read(studentAuthProvider.notifier).completeQuickUnlock(),
          onSwitchAccount: () => ref.read(studentAuthProvider.notifier).logout(),
        ),
      StudentAuthStage.needsIdVerification => const StudentIdVerificationScreen(),
      StudentAuthStage.authenticated => tripState.activeTrip != null
          ? StudentLiveTripScreen(useNetworkMapTiles: widget.useNetworkMapTiles)
          : Scaffold(
              body: IndexedStack(
                index: _tabIndex,
                children: [
                  StudentHomeScreen(
                    useNetworkMapTiles: widget.useNetworkMapTiles,
                    onTripCreated: (trip) {
                      ref.read(studentActiveTripProvider.notifier).setActiveTrip(trip);
                    },
                  ),
                  const StudentHistoryScreen(),
                  const StudentWalletScreen(),
                  const FudTransactionsScreen(
                    title: 'Transactions',
                    isBiker: false,
                  ),
                  const StudentSafetyScreen(),
                ],
              ),
              bottomNavigationBar: NavigationBar(
                selectedIndex: _tabIndex,
                backgroundColor: FudColors.surface,
                indicatorColor: FudColors.primaryContainer,
                onDestinationSelected: (idx) {
                  setState(() => _tabIndex = idx);
                  if (idx == 2 || idx == 3) {
                    ref.read(fudSocketClientProvider).requestWalletCheck();
                    ref.invalidate(studentWalletProvider);
                  }
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.two_wheeler_outlined),
                    selectedIcon: Icon(Icons.two_wheeler, color: FudColors.primary),
                    label: 'Ride',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.history_outlined),
                    selectedIcon: Icon(Icons.history, color: FudColors.primary),
                    label: 'Trips',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.account_balance_wallet_outlined),
                    selectedIcon: Icon(Icons.account_balance_wallet, color: FudColors.primary),
                    label: 'Wallet',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.receipt_long_outlined),
                    selectedIcon: Icon(Icons.receipt_long, color: FudColors.primary),
                    label: 'Txns',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.shield_outlined),
                    selectedIcon: Icon(Icons.shield, color: FudColors.primary),
                    label: 'Safety',
                  ),
                ],
              ),
            ),
    };
  }
}
