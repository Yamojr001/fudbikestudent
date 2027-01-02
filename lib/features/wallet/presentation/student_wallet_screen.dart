import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';

final studentWalletProvider = FutureProvider<WalletSummary>((ref) {
  return ref.watch(fudApiClientProvider).getWalletSummary();
});

/// Matches Stitch screen: `Student — Wallet & Top Up`.
class StudentWalletScreen extends ConsumerStatefulWidget {
  const StudentWalletScreen({super.key});

  @override
  ConsumerState<StudentWalletScreen> createState() => _StudentWalletScreenState();
}

class _StudentWalletScreenState extends ConsumerState<StudentWalletScreen>
    with WidgetsBindingObserver {
  StreamSubscription<Map<String, dynamic>>? _walletSocketSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final socket = ref.read(fudSocketClientProvider);
    _walletSocketSub = socket.walletUpdatedStream.listen((payload) {
      ref.invalidate(studentWalletProvider);
      final deltaKobo = (payload['deltaKobo'] as num?)?.toInt() ?? 0;
      if (deltaKobo > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${NairaFormatter.formatKobo(deltaKobo)} credited to your Campus Wallet.',
            ),
            backgroundColor: FudColors.primary,
          ),
        );
      }
    });
    socket.requestWalletCheck();
  }

  @override
  void dispose() {
    _walletSocketSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(fudSocketClientProvider).requestWalletCheck();
      ref.invalidate(studentWalletProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final walletAsync = ref.watch(studentWalletProvider);

    return Scaffold(
      backgroundColor: FudColors.background,
      appBar: AppBar(
        title: Text('Campus Wallet', style: FudTypography.headlineSm()),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: Center(
              child: FudStatusBadge(label: 'Preferred Pay', tone: FudBadgeTone.primary),
            ),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: FudColors.outlineVariant),
        ),
      ),
      body: walletAsync.when(
        loading: () => const FudStateView.loading(message: 'Loading your Campus Wallet...'),
        error: (err, _) {
          final detail = err.toString().contains('429')
              ? 'Server is busy right now. Tap Retry in a moment.'
              : 'Could not load your Campus Wallet right now. Tap Retry to refresh.';
          return FudStateView.error(
            message: detail,
            onRetry: () => ref.invalidate(studentWalletProvider),
          );
        },
        data: (wallet) => RefreshIndicator(
          onRefresh: () async {
            ref.read(fudSocketClientProvider).requestWalletCheck();
            final _ = await ref.refresh(studentWalletProvider.future);
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Dark Forest Green Balance Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: FudColors.primaryDark,
                  borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Available Balance',
                          style: FudTypography.labelMd(color: FudColors.primaryContainer),
                        ),
                        const Icon(
                          Icons.account_balance_wallet,
                          color: FudColors.accent,
                          size: 22,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    NairaText(
                      kobo: wallet.balanceKobo,
                      style: FudTypography.displayMobile(color: FudColors.onPrimaryDark),
                    ),
                    const SizedBox(height: 16),
                    FudSecondaryButton(
                      label: 'Refresh Balance',
                      icon: Icons.refresh,
                      onPressed: () {
                        ref.read(fudSocketClientProvider).requestWalletCheck();
                        ref.invalidate(studentWalletProvider);
                      },
                    ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                FudPaystackTopUpCard(
                  walletLabel: 'Campus Wallet',
                  onTopUpVerified: () => ref.invalidate(studentWalletProvider),
                ),
                const SizedBox(height: 18),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Recent Transactions', style: FudTypography.titleMd()),
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const FudTransactionsScreen(
                            title: 'Student Transactions',
                            isBiker: false,
                          ),
                        ),
                      );
                    },
                    child: Text(
                      'View All',
                      style: FudTypography.labelSm(color: FudColors.primary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (wallet.transactions.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: FudStateView.empty(
                      title: 'No wallet activity yet',
                      message:
                          'Use Paystack above to fund your Campus Wallet with Card, Bank Transfer, or USSD for cashless rides across FUD.',
                      actionLabel: 'Refresh Balance',
                      onRetry: () {
                        ref.read(fudSocketClientProvider).requestWalletCheck();
                        ref.invalidate(studentWalletProvider);
                      },
                    ),
                  ),
                )
              else
                Card(
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: wallet.transactions.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: FudColors.outlineVariant),
                    itemBuilder: (context, index) {
                      final tx = wallet.transactions[index];
                      final isCredit = tx.amountKobo >= 0;
                      return ListTile(
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isCredit
                                ? FudColors.successContainer
                                : FudColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                          ),
                          child: Icon(
                            isCredit ? Icons.south_west : Icons.two_wheeler,
                            size: 18,
                            color: isCredit
                                ? FudColors.onSuccessContainer
                                : FudColors.primary,
                          ),
                        ),
                        title: Text(
                          tx.description ?? tx.type,
                          style: FudTypography.labelMd(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          tx.createdAt.toLocal().toString().substring(0, 16),
                          style: FudTypography.bodySm(),
                        ),
                        trailing: NairaText(
                          kobo: tx.amountKobo,
                          showSign: true,
                          style: FudTypography.labelLg(
                            color: isCredit ? FudColors.primary : FudColors.onSurface,
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
