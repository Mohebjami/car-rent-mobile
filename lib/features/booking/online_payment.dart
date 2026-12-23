import 'package:url_launcher/url_launcher.dart';

import '../../core/ui.dart';

bool isOnlinePayment(String? method) =>
    method == 'hesabpay' || method == 'card';

bool needsPayment(Json b) =>
    isOnlinePayment(b['method']) &&
    b['status'] == 'pending' &&
    b['payment'] == 'unpaid';

DateTime paymentDeadline(Json b) {
  final start = localTime(b['start']);
  final expires = localTime(b['created_at']).add(const Duration(minutes: 30));
  return expires.isBefore(start) ? expires : start;
}

bool canStartRental(Json b, DateTime now) =>
    b['status'] == 'confirmed' &&
    b['payment'] == 'paid' &&
    !now.isBefore(localTime(b['start'])) &&
    now.isBefore(localTime(b['end']));

String bookingStatus(Json b) {
  if (needsPayment(b)) return 'Payment required';
  return b['status'] == 'pending' ? 'Under approval' : b['status'];
}

// Card data stays in the payment provider's browser session.
final checkoutBrowserProvider = Provider<Future<bool> Function(Uri)>(
  (_) =>
      (uri) => launchUrl(uri, mode: LaunchMode.inAppBrowserView),
);

Future<void> openCheckout(WidgetRef ref, Json booking) async {
  if (!needsPayment(booking) || ref.user?['id'] != booking['user_id']) return;
  if (!paymentDeadline(booking).isAfter(DateTime.now())) {
    throw const FormatException('Payment window closed');
  }
  final hesab = booking['method'] == 'hesabpay';
  final endpoint = hesab ? 'hesabpay' : 'checkout';
  final response = await ref.api.post("bookings/${booking['id']}/$endpoint");
  if (!ref.context.mounted || ref.user?['id'] != booking['user_id']) return;
  final uri = Uri.tryParse(response['url'] as String? ?? '');
  final merchant = const String.fromEnvironment(
    'CHECKOUT_HOST',
    defaultValue: 'api.nojoomrentacar.com',
  );
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.port != 443 ||
      (hesab
          ? uri.host != merchant ||
                !uri.path.startsWith('/checkout/hesabpay/') ||
                !uri.queryParameters.containsKey('signature')
          : uri.host != 'checkout.stripe.com')) {
    throw const FormatException(
      'Could not open secure payment. Please try again.',
    );
  }
  if (!await ref.read(checkoutBrowserProvider)(uri)) {
    throw const FormatException(
      'Could not open secure payment. Please try again.',
    );
  }
}

class OnlinePaymentPanel extends StatelessWidget {
  final Json booking;
  final bool owner;
  final bool opening;
  final Future<void> Function() pay;
  final VoidCallback refresh;
  const OnlinePaymentPanel(
    this.booking, {
    required this.owner,
    required this.opening,
    required this.pay,
    required this.refresh,
    super.key,
  });

  @override
  Widget build(BuildContext c) {
    final b = booking;
    final now = DateTime.now();
    final waiting = needsPayment(b);
    final paid = b['payment'] == 'paid';
    final approved = b['status'] == 'confirmed';
    final ready = canStartRental(b, now);
    final closed = waiting && !paymentDeadline(b).isAfter(now);
    final hesab = b['method'] == 'hesabpay';
    final quote = b['quote'];
    final num amount = hesab ? quote['total'] : quote['usd_total'];
    final title = closed
        ? 'Payment window closed'
        : !paid
        ? 'Pickup locked'
        : !approved
        ? 'Payment received'
        : ready
        ? 'Ready for pickup'
        : now.isBefore(localTime(b['start']))
        ? 'Pickup scheduled'
        : 'Pickup window closed';
    final subtitle = !paid
        ? (owner
              ? 'Do not hand over the car until payment and approval are confirmed.'
              : 'Pickup requires verified payment and admin approval.')
        : !approved
        ? 'Waiting for admin approval before pickup.'
        : ready
        ? 'Check the booking number and ID at handover.'
        : null;
    final color = paid
        ? (c.dark ? AppColors.availableColor : AppColors.successColor)
        : Theme.of(c).colorScheme.primary;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: color.withValues(alpha: .1),
                foregroundColor: color,
                child: Icon(
                  ready
                      ? Icons.key_rounded
                      : paid
                      ? Icons.verified_outlined
                      : Icons.lock_outline,
                ),
              ),
              side,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.t(title),
                      style: Theme.of(c).textTheme.titleMedium
                          ?.copyWith(color: color),
                    ),
                    Text(
                      "${(amount / 100).toStringAsFixed(2)} ${hesab ? 'AFN' : 'USD'} · ${hesab ? 'HesabPay' : 'Stripe'}",
                      textDirection: TextDirection.ltr,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (subtitle != null) ...[small, Text(c.t(subtitle))],
          if (waiting && !owner && !closed) ...[
            small,
            RowInfo('Pay by', date(c, paymentDeadline(b))),
            small,
            Primary(
              opening
                  ? 'Opening checkout…'
                  : hesab
                  ? 'Pay with HesabPay'
                  : 'Pay by card',
              opening ? null : pay,
              icon: Icons.credit_card_rounded,
            ),
          ],
          if (!approved)
            TextButton.icon(
              onPressed: refresh,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(c.t('Check booking status')),
            ),
        ],
      ),
    );
  }
}
