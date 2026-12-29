import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:url_launcher/url_launcher.dart';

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

  Future<void> _openTopUpSheet(BuildContext context, WidgetRef ref) async {
    const presetAmountsKobo = [50000, 100000, 200000, 500000];
    int selectedKobo = 200000;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: FudColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(FudTheme.radiusMd)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Top Up Campus Wallet', style: FudTypography.headlineSm()),
              const SizedBox(height: 4),
              Text(
                'Secured via Paystack. Balance updates immediately after payment confirmation.',
                style: FudTypography.bodySm(),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: presetAmountsKobo.map((amount) {
                  final active = selectedKobo == amount;
                  return ChoiceChip(
                    selected: active,
                    selectedColor: FudColors.primaryContainer,
                    label: Text(
                      NairaFormatter.formatKobo(amount),
                      style: FudTypography.labelMd(
                        color: active ? FudColors.onPrimaryContainer : FudColors.onSurface,
                      ),
                    ),
                    onSelected: (_) => setSheetState(() => selectedKobo = amount),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              FudPrimaryButton(
                label: 'Pay ${NairaFormatter.formatKobo(selectedKobo)} with Paystack',
                icon: Icons.lock,
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  try {
                    final init = await ref
                        .read(fudApiClientProvider)
                        .initWalletTopUp(selectedKobo);
                    final uri = Uri.parse(init.authorizationUrl);
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                    }
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Paystack reference ${init.reference} initialized.'),
                        ),
                      );
                    }
                    ref.invalidate(studentWalletProvider);
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not start Paystack checkout. Please retry.'),
                        ),
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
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
                    Row(
                      children: [
                        Expanded(
                          child: FudPrimaryButton(
                            label: 'Top Up',
                            icon: Icons.add,
                            onPressed: () => _openTopUpSheet(context, ref),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FudSecondaryButton(
                            label: 'Refresh',
                            icon: Icons.refresh,
                            onPressed: () => ref.invalidate(studentWalletProvider),
                          ),
                        ),
                      ],
                    ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const FudPalmPayFundingCard(walletLabel: 'Campus Wallet'),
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
                          'Top up your Campus Wallet once for fast cashless rides across FUD.',
                      actionLabel: 'Top Up Now',
                      onRetry: () => _openTopUpSheet(context, ref),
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
