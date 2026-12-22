import 'package:flutter/material.dart';
import '../constants/app_colors.dart' as brand;
import 'package:intl/intl.dart';
export 'primary_button.dart';

final _money = NumberFormat('#,##0.00', 'fr');
String dh(num amount) => '${_money.format(amount)} DH';

class Panel extends StatelessWidget {
  const Panel(this.child, {super.key, this.inset = 16});
  final Widget child;
  final double inset;
  @override
  Widget build(BuildContext context) => Container(
      decoration: BoxDecoration(
          color: brand.AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: brand.AppColors.border),
          boxShadow: const [
            BoxShadow(color: Color(0x08000000), blurRadius: 10, offset: Offset(0, 3))
          ]),
      padding: EdgeInsets.all(inset),
      child: child);
}

class PageTitle extends StatelessWidget {
  const PageTitle(this.label, {super.key, this.actions = const []});
  final String label;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => SafeArea(
      bottom: false,
      child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(children: [
                if (Navigator.canPop(context)) const BackButton(),
                Expanded(child: Text(label, style: Theme.of(context).textTheme.headlineLarge)),
                ...actions
              ]))));
}

class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.tint = brand.AppColors.primaryDark});
  final String label;
  final Color tint;
  @override
  Widget build(BuildContext context) => DecoratedBox(
      decoration:
          BoxDecoration(color: tint.withValues(alpha: .08), borderRadius: BorderRadius.circular(9)),
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Text(label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tint))));
}

class Metric extends StatelessWidget {
  const Metric(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Expanded(
          child: Column(children: [
        Text(value,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        Text(label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: brand.AppColors.textSecondary))
      ]));
}

class Notice extends StatelessWidget {
  const Notice(this.label,
      {super.key, this.icon = Icons.inbox_outlined, this.retry, this.busy = false});
  final String label;
  final IconData icon;
  final VoidCallback? retry;
  final bool busy;
  @override
  Widget build(BuildContext context) => Semantics(
      liveRegion: true,
      child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (busy)
              const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))
            else
              Icon(icon, color: brand.AppColors.primary, size: 26),
            const SizedBox(height: 10),
            Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
            if (retry != null) TextButton(onPressed: retry, child: const Text('Réessayer'))
          ])));
}

class DriverSheet extends StatelessWidget {
  const DriverSheet(this.child, {super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(top: false, child: child));
}

class MissionOffer extends StatelessWidget {
  const MissionOffer(
      {super.key,
      required this.data,
      required this.remaining,
      this.totalSeconds = 30,
      required this.accept,
      required this.reject,
      this.food = false});
  final Map<String, dynamic> data;
  final int remaining, totalSeconds;
  final bool food;
  final VoidCallback accept, reject;
  @override
  Widget build(BuildContext context) {
    final id = data[food ? 'orderId' : 'bookingId']?.toString() ?? '';
    final price = double.tryParse(data[food ? 'total' : 'price']?.toString() ?? '');
    final stops = food
        ? [
            ('Retrait', data['restaurantName'] ?? 'Restaurant'),
            ('Adresse de retrait', data['restaurantAddress']),
            ('Livraison', data['deliveryAddress']),
            ('Client', data['clientName'])
          ]
        : [('Formule', data['pack_name'] ?? 'GoWash'), ('Véhicule', data['vehicle_type'])];
    return DriverSheet(SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                    child: Text(food ? 'Livraison GoEat' : 'Mission GoWash',
                        style: Theme.of(context).textTheme.headlineLarge)),
                Pill('$remaining s')
              ]),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                  value: (remaining / totalSeconds).clamp(0.0, 1.0), backgroundColor: brand.AppColors.softGreen),
              const SizedBox(height: 16),
              for (final item in stops)
                if (item.$2 != null && item.$2.toString().isNotEmpty)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(item.$1,
                            style: const TextStyle(
                                color: brand.AppColors.textSecondary, fontSize: 12)),
                        Text(item.$2.toString(), style: Theme.of(context).textTheme.titleMedium)
                      ])),
              const Divider(height: 20),
              Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [
                if (id.isNotEmpty) Text('#${id.substring(0, id.length.clamp(0, 8)).toUpperCase()}'),
                if (price != null)
                  Text(dh(price),
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(color: brand.AppColors.primary))
              ]),
              const SizedBox(height: 22),
              Row(children: [
                Expanded(
                    child: TextButton(
                        onPressed: reject,
                        style: TextButton.styleFrom(
                            foregroundColor: brand.AppColors.error,
                            minimumSize: const Size(48, 50)),
                        child: const Text('Refuser'))),
                Expanded(
                    flex: 2, child: FilledButton(onPressed: accept, child: const Text('Accepter')))
              ])
            ])));
  }
}
