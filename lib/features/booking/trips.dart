import 'dart:async';

import '../../core/ui.dart';
import '../fleet/components.dart';
import '../fleet/domain.dart';
import 'checkout.dart';
import 'invoice.dart';
import 'online_payment.dart';
import 'payment.dart';

const statuses = [
  'Under approval',
  'confirmed',
  'active',
  'completed',
  'cancelled',
];

class Trips extends ConsumerStatefulWidget {
  const Trips({super.key});
  @override
  ConsumerState<Trips> createState() => _TripsState();
}

class _TripsState extends ConsumerState<Trips> {
  String? status;
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(c.t('My Bookings'))),
    body: SignInGate(
      icon: Icons.calendar_month_outlined,
      message: 'Sign in to see your reservations',
      child: Remote('bookings', (data) {
        final bookings = records(data['data']);
        final list = bookings.where(
          (b) => status == null || bookingStatus(b) == status,
        );
        return Body(
          [
            ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final key in [
                      null,
                      if (bookings.any(needsPayment) ||
                          status == 'Payment required')
                        'Payment required',
                      ...statuses,
                    ])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 7),
                        child: ChoiceChip(
                          showCheckmark: false,
                          selected: status == key,
                          label: Text(c.t(key ?? 'All')),
                          onSelected: (_) => setState(() => status = key),
                        ),
                      ),
                  ],
                ),
              ),
              gap,
            ],
            if (list.isEmpty)
              const Empty(
                'No bookings yet',
                icon: Icons.calendar_month_outlined,
              ),
            for (final b in list) ...[TripRow(b), gap],
          ],
          refresh: () async {
            final _ = await ref.refresh(resourceProvider('bookings').future);
          },
        );
      }),
    ),
  );
}

class TripRow extends ConsumerWidget {
  final Json b;
  const TripRow(this.b, {super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final v = b['vehicle'] as Json;
    return Panel(
      onTap: () => c.push("/booking/${b['id']}"),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 82,
                  height: 64,
                  child: Picture(v['images'][0]),
                ),
              ),
              side,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.title, style: Theme.of(c).textTheme.titleMedium),
                    Text(
                      "#${b['id']} · ${c.t(bookingStatus(b))}",
                      style: TextStyle(
                        color: Theme.of(c).colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
          small,
          RowInfo(date(c, b['start']), date(c, b['end'])),
          if (b['status'] == 'cancelled' && b['payment'] == 'unpaid')
            RowInfo('Payment', 'Nothing due')
          else
            RowInfo(
              b['method'],
              ref.money(b['quote']['total'] + b['extension_due']),
            ),
          if (b['extension'] != null) Text(c.t('Extension requested')),
        ],
      ),
    );
  }
}

class TripDetails extends ConsumerStatefulWidget {
  final int id;
  final bool created;
  final bool openPayment;
  const TripDetails(
    this.id,
    this.created, {
    this.openPayment = false,
    super.key,
  });
  @override
  ConsumerState<TripDetails> createState() => _TripDetailsState();
}

class _TripDetailsState extends ConsumerState<TripDetails>
    with WidgetsBindingObserver {
  String get path => 'bookings/${widget.id}';
  Timer? paymentTimer;
  bool opening = false;
  bool autoOpened = false;

  Future<void> pay(Json booking) async {
    if (opening || !mounted) return;
    setState(() => opening = true);
    try {
      await openCheckout(ref, booking);
    } finally {
      if (mounted) {
        setState(() => opening = false);
        ref.invalidate(resourceProvider(path));
      }
    }
  }

  void watchCheckout(Json booking) {
    // Browser dismissal is not proof of payment. Re-read the server state
    // even when an in-app browser leaves the app lifecycle unchanged.
    final waiting = needsPayment(booking);
    final awaitingApproval =
        isOnlinePayment(booking['method']) &&
        booking['status'] == 'pending' &&
        booking['payment'] == 'paid';
    if (!waiting && !awaitingApproval) {
      if (paymentTimer != null) {
        paymentTimer!.cancel();
        paymentTimer = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) ref.invalidate(resourceProvider('bookings'));
        });
      }
      return;
    }
    paymentTimer ??= Timer.periodic(const Duration(seconds: 8), (timer) {
      if (timer.tick >= 225) timer.cancel();
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
          ModalRoute.of(context)?.isCurrent != true ||
          ref.read(resourceProvider(path)).isLoading) {
        return;
      }
      final current = ref.read(resourceProvider(path)).value?['data'];
      if (current?['payment'] == 'paid' && timer.tick % 4 != 0) return;
      ref.invalidate(resourceProvider(path));
    });
    if (waiting &&
        widget.openPayment &&
        !autoOpened &&
        paymentDeadline(booking).isAfter(DateTime.now())) {
      autoOpened = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          guard(context, () => pay(booking));
        }
      });
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    paymentTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) reload();
  }

  void reload() {
    for (final key in [path, 'bookings', 'owner/bookings', 'alerts']) {
      ref.invalidate(resourceProvider(key));
    }
    ref.invalidate(catalogProvider);
  }

  Future<void> action(String key, {String? until, String? body}) async {
    if (!await confirm(context, actions[key]!, body) || !mounted) return;
    await ref.api.post(path, {'action': key, 'until': ?until});
    if (mounted) reload();
  }

  static const actions = {
    'cancel': 'Cancel reservation',
    'activate': 'Start rental',
    'complete': 'Complete rental',
    'extend': 'Request extension',
    'approve_extension': 'Accept extension',
    'decline_extension': 'Decline extension',
  };
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      leading: BackButton(
        onPressed: () => c.canPop() ? c.pop() : c.go('/bookings'),
      ),
      title: Text("${c.t('Booking')} #${widget.id}"),
      actions: [
        IconButton(
          onPressed: reload,
          tooltip: c.t('Refresh'),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SignInGate(
      child: Remote(path, (data) {
        final b = data['data'] as Json;
        final owner = ref.user?['id'] != b['user_id'];
        final v = b['vehicle'] as Json;
        final state = b['status'];
        final cash = b['method'] == 'cash';
        final online = isOnlinePayment(b['method']);
        if (!owner) watchCheckout(b);
        final paid = b['payment'] == 'paid';
        final end = DateTime.parse(b['end']).toLocal();
        final start = DateTime.parse(b['start']).toLocal();
        final canCancel =
            state == 'pending' ||
            state == 'confirmed' && (owner || start.isAfter(DateTime.now()));
        final options = [
          if (owner && canStartRental(b, DateTime.now())) 'activate',
          if (owner && b['extension'] != null) ...[
            'approve_extension',
            'decline_extension',
          ],
          if (owner && state == 'active') 'complete',
          if (canCancel) 'cancel',
        ];
        return Body(
          [
            if (online && (state == 'pending' || state == 'confirmed')) ...[
              OnlinePaymentPanel(
                b,
                owner: owner,
                opening: opening,
                pay: () => pay(b),
                refresh: reload,
              ),
              gap,
            ],
            if (widget.created && state == 'pending' && !online) ...[
              const Icon(
                Icons.check_circle_rounded,
                color: AppColors.mainColor,
                size: 54,
              ),
              small,
              Text(
                c.t('Reservation submitted'),
                textAlign: TextAlign.center,
                style: Theme.of(c).textTheme.titleLarge,
              ),
              gap,
            ],
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Picture(v['images'][0], height: 176),
            ),
            gap,
            Text(v.title, style: Theme.of(c).textTheme.headlineSmall),
            RowInfo('Status', bookingStatus(b)),
            if (state == 'pending' && !online)
              Text(
                c.t(
                  'Your booking stays under approval until an administrator verifies payment.',
                ),
              ),
            RowInfo('Customer', b['customer']),
            RowInfo('Pickup', date(c, start, year: true)),
            RowInfo('Return', date(c, end, year: true)),
            if (owner ||
                !online ||
                (paid && ['confirmed', 'active', 'completed'].contains(state)))
              for (final key in ['pickup', 'dropoff'])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    c.t(
                      key == 'pickup' ? 'Pickup location' : 'Drop-off location',
                    ),
                  ),
                  subtitle: Text(b[key]),
                  trailing: const Icon(Icons.map_outlined),
                  onTap: () => guard(
                    c,
                    () => openUrl(
                      'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(b[key])}',
                    ),
                  ),
                ),
            RowInfo(
              'Payment method',
              b['quote']['payment_method']?['name'] ??
                  (cash ? 'Offline · Pay at office' : b['method']),
            ),
            if (!owner && state == 'pending' && !paid) ...[
              if (cash && b['quote']['office'] != null)
                OfficePayment(b['quote']['office']),
              if (b['method'] == 'bank') ...[
                Text(
                  c.t(
                    'Transfer the AFN total after booking. Use your booking number as the payment reference.',
                  ),
                ),
                RowInfo(
                  'Transfer amount',
                  "${(b['quote']['total'] / 100).toStringAsFixed(2)} AFN",
                ),
                RowInfo('Reference', "#${b['id']}"),
                SelectableText(b['quote']['payment_method']['instructions']),
                if (b['quote']['payment_method']['bank_url']
                    case final String url)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.open_in_new),
                    label: Text(Uri.parse(url).host),
                    onPressed: () => guard(c, () => openUrl(url)),
                  ),
              ],
            ],
            if (b['method'] == 'card' && b['quote']['usd_total'] != null)
              RowInfo(
                'Visa',
                "USD ${(b['quote']['usd_total'] / 100).toStringAsFixed(2)}",
              ),
            if (owner && state == 'completed')
              RowInfo(
                b['owner_paid_at'] == null ? 'Payout due' : 'Paid to you',
                ref.money(b['owner_share']),
              ),
            RowInfo(
              'Payment',
              state == 'cancelled' && b['payment'] == 'unpaid'
                  ? 'Nothing due'
                  : b['payment'],
            ),
            RowInfo(
              'Deposit',
              state == 'cancelled' && b['payment'] == 'unpaid'
                  ? 'Not collected'
                  : b['deposit_status'],
            ),
            Breakdown(
              b['quote'],
              extension: b['extension_due'],
              cancelled: state == 'cancelled',
            ),
            for (final event in records(data['transactions']))
              RowInfo(event['kind'], ref.money(event['amount'])),
            gap,
            OutlinedButton.icon(
              onPressed: () =>
                  guard(c, () => invoice(b, records(data['transactions']))),
              icon: const Icon(Icons.download_outlined),
              label: Text(c.t('Download invoice')),
            ),
            OutlinedButton.icon(
              onPressed: () => c.push('/messages/${widget.id}'),
              icon: const Icon(Icons.chat_bubble_outline),
              label: Text(c.t('Messages')),
            ),
            if (b['extension'] != null)
              RowInfo(
                'Extension requested',
                date(c, b['extension'], year: true),
              ),
            if (!owner &&
                ['active', 'confirmed'].contains(state) &&
                end.isAfter(DateTime.now()) &&
                b['extension'] == null)
              OutlinedButton(
                onPressed: () => guard(c, () async {
                  final until = await pickDateTime(
                    c,
                    end.add(const Duration(days: 1)),
                    end,
                    last: end.add(const Duration(days: 30)),
                  );
                  if (until == null || !c.mounted) return;
                  final charge =
                      (((until.difference(end).inSeconds / 86400).ceil() *
                                  b['quote']['extension_rate']) /
                              100)
                          .toStringAsFixed(2);
                  await action(
                    'extend',
                    until: until.toUtc().toIso8601String(),
                    body:
                        "${date(c, until, year: true)} · AFN $charge ${c.t('Extra days · cash')}",
                  );
                }),
                child: Text(c.t('Request extension')),
              ),
            for (final key in options) ...[
              small,
              Primary(
                actions[key]!,
                () => action(
                  key,
                  body: key == 'complete' && b['extension_due'] > 0
                      ? 'Confirm that you collected the extension in cash.'
                      : null,
                ),
              ),
            ],
            if (!owner && state == 'completed')
              for (final target in ['owner-review', 'review'])
                if (data[target == 'review' ? 'reviewed' : 'owner_reviewed'] !=
                    true)
                  ReviewForm(
                    key: ValueKey(target),
                    owner: target == 'owner-review',
                    submit: (rating, body) async {
                      await ref.api.post('$path/$target', {
                        'rating': rating,
                        'body': body,
                      });
                      if (!mounted) return;
                      ref.invalidate(
                        resourceProvider("vehicles/${v['id']}/reviews"),
                      );
                      toast(context, 'Review posted');
                      reload();
                    },
                  ),
          ],
          refresh: () async {
            reload();
            await ref.read(resourceProvider(path).future);
          },
        );
      }),
    ),
  );
}

class ReviewForm extends StatefulWidget {
  final bool owner;
  final Future<void> Function(int rating, String body) submit;
  const ReviewForm({super.key, required this.owner, required this.submit});
  @override
  State<ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<ReviewForm>
    with AutomaticKeepAliveClientMixin {
  final review = TextEditingController();
  int stars = 5;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    review.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    super.build(c);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(widget.owner ? 'Rate the owner' : 'Rate your trip'),
        Wrap(
          children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                tooltip: '$i / 5',
                onPressed: () => setState(() => stars = i),
                icon: Icon(
                  i <= stars ? Icons.star_rounded : Icons.star_border_rounded,
                  color: AppColors.ratingColor,
                ),
              ),
          ],
        ),
        Field(
          widget.owner ? 'Owner review' : 'Review',
          review,
          lines: 3,
          limit: 700,
        ),
        Primary(widget.owner ? 'Post owner review' : 'Post review', () async {
          final body = review.text.trim();
          if (body.isEmpty) throw const FormatException('Required');
          await widget.submit(stars, body);
        }),
      ],
    );
  }
}
