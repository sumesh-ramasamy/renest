import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config.dart';
import '../../services/credits_service.dart';
import '../../services/purchases_service.dart';

/// Honest, simple paywall: pick a pack, one buy button.
/// We sell on our own promises, not on competitor comparisons.
class PaywallScreen extends ConsumerStatefulWidget {
  const PaywallScreen({super.key});

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  String _selectedId = 'renest_credits_30';
  bool _buying = false;

  ({String id, int designs, String fallbackPrice, String? tag})
      get _selected =>
          RenestConfig.packs.firstWhere((p) => p.id == _selectedId);

  String _price(
    ({String id, int designs, String fallbackPrice, String? tag}) pack,
  ) {
    final products =
        ref.watch(storeProductsProvider).valueOrNull ?? const {};
    final live = products[pack.id]?.priceString;
    if (live != null) return live;
    // Only show our reference price when the store isn't wired up at
    // all (dev/demo). If the store is live but this product hasn't
    // loaded, show a neutral placeholder: never a possibly-wrong price.
    final storeIsLive = ref.read(purchasesServiceProvider).available;
    return storeIsLive ? '…' : pack.fallbackPrice;
  }

  /// "~17¢ per design", derived from the live store price when we
  /// have one so it can never disagree with the shown price.
  String _perDesign(
    ({String id, int designs, String fallbackPrice, String? tag}) pack,
  ) {
    final products =
        ref.watch(storeProductsProvider).valueOrNull ?? const {};
    final price = products[pack.id]?.price ??
        double.tryParse(pack.fallbackPrice.replaceAll(r'$', '')) ??
        0;
    final cents = (price / pack.designs * 100).round();
    return cents >= 100
        ? '~\$${(cents / 100).toStringAsFixed(2)} per design'
        : '~$cents¢ per design';
  }

  Future<void> _buy() async {
    final purchases = ref.read(purchasesServiceProvider);
    final messenger = ScaffoldMessenger.of(context);

    if (!purchases.available) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Purchases open with the store release. Soon!'),
        ),
      );
      return;
    }
    final product =
        (await ref.read(storeProductsProvider.future))[_selectedId];
    if (product == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Store is warming up, try again.')),
      );
      return;
    }

    setState(() => _buying = true);
    final ok = await purchases.buy(product);
    if (mounted) setState(() => _buying = false);
    if (ok) {
      HapticFeedback.mediumImpact();
      await Future<void>.delayed(const Duration(seconds: 2));
      ref.invalidate(creditBalanceProvider);
      messenger.showSnackBar(
        const SnackBar(content: Text('Thank you! Credits added.')),
      );
      if (mounted) Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final balance = ref.watch(creditBalanceProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Get designs')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        children: [
          Text(
            'Pay for designs.\nNothing else.',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            balance == null
                ? 'No ads. No subscription. Credits never expire.'
                : balance == 0
                    ? 'You\'re out of designs. No ads, no subscription: '
                        'credits never expire.'
                    : 'You have $balance ${balance == 1 ? "design" : "designs"} left. '
                        'No ads, no subscription: credits never expire.',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
          ),
          const SizedBox(height: 24),
          for (final pack in RenestConfig.packs) ...[
            _PackCard(
              designs: pack.designs,
              price: _price(pack),
              perDesign: _perDesign(pack),
              tag: pack.tag,
              selected: _selectedId == pack.id,
              onTap: () => setState(() => _selectedId = pack.id),
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 4),
          Center(
            child: Text(
              'One-time purchase. Failed generations are never charged.\n'
              'First retry of any design is free.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _buying ? null : _buy,
              child: _buying
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      'Get ${_selected.designs} designs for ${_price(_selected)}',
                    ),
            ),
          ),
        ),
      ),
    );
  }

}

class _PackCard extends StatelessWidget {
  const _PackCard({
    required this.designs,
    required this.price,
    required this.perDesign,
    required this.tag,
    required this.selected,
    required this.onTap,
  });

  final int designs;
  final String price;
  final String perDesign;
  final String? tag;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: selected ? scheme.primaryContainer : scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$designs designs',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
                    ),
                  ),
                  Text(
                    tag != null ? '$tag · $perDesign' : perDesign,
                    style: TextStyle(
                      color: tag != null
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              price,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 17,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
