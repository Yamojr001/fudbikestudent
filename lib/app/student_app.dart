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
      debugShowCheckedModeBanner: config.environment != FudEnvironment.prod,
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(studentAuthProvider.notifier).bootstrap();
      if (ref.read(studentAuthProvider).stage == StudentAuthStage.authenticated) {
        await ref.read(studentActiveTripProvider.notifier).hydrate();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(studentAuthProvider);
    final tripState = ref.watch(studentActiveTripProvider);

    return switch (auth.stage) {
      StudentAuthStage.loading => const Scaffold(
          body: FudStateView.loading(message: 'Checking your FUD Bike session...'),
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
