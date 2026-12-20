import 'package:intl/intl.dart' show DateFormat;

import '../../core/ui.dart';

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});
  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  String filter = 'All';

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      title: Text(c.t('Notifications')),
      actions: [
        IconButton(
          tooltip: c.t('Refresh'),
          onPressed: () => ref.invalidate(resourceProvider('alerts')),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: SignInGate(
      child: Remote('alerts', (data) {
        final notices = records(data['data'])
            .map(_Notice.new)
            .where((item) => filter == 'All' || item.group == filter)
            .toList();
        final today = DateUtils.dateOnly(DateTime.now());
        final yesterday = DateTime(today.year, today.month, today.day - 1);
        final locale = Localizations.localeOf(c).languageCode;
        String day(DateTime value) {
          if (DateUtils.isSameDay(value, today)) return c.t('Today');
          if (DateUtils.isSameDay(value, yesterday)) return c.t('Yesterday');
          return DateFormat.yMMMd(locale).format(value);
        }

        return Body(
          [
            Wrap(
              spacing: 6,
              children: [
                for (final name in ['All', 'Bookings', 'Messages', 'Updates'])
                  ChoiceChip(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 7,
                    ),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                    label: Text(c.t(name)),
                    showCheckmark: false,
                    selected: filter == name,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      color: filter == name ? AppColors.onMainColor : c.muted,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) => setState(() => filter = name),
                  ),
              ],
            ),
            if (notices.isEmpty) ...[
              gap,
              const Empty(
                'No notifications yet',
                icon: Icons.notifications_none_rounded,
              ),
            ],
            for (var i = 0; i < notices.length; i++) ...[
              if (i == 0 ||
                  !DateUtils.isSameDay(notices[i - 1].time, notices[i].time))
                Padding(
                  padding: const EdgeInsets.only(top: 18, bottom: 10),
                  child: Text(
                    day(notices[i].time),
                    style: Theme.of(c).textTheme.titleMedium,
                  ),
                ),
              _NoticeCard(notices[i]),
              small,
            ],
          ],
          refresh: () async {
            final _ = await ref.refresh(resourceProvider('alerts').future);
          },
        );
      }),
    ),
  );
}

class _Notice {
  final String body;
  final DateTime time;
  final String? inquiry;
  _Notice(Json row)
    : body = row['body'],
      time = localTime(row['created_at']),
      inquiry = row['inquiry'];

  late final booking = RegExp(
    r'^(?:Booking|Rental|Reservation|New message on booking|Owner payment recorded for booking|Refund processed for) #(\d+)',
  ).firstMatch(body)?.group(1);
  late final isMessage =
      inquiry != null || body.startsWith('New message on booking');
  late final group = isMessage
      ? 'Messages'
      : booking != null
      ? 'Bookings'
      : 'Updates';

  String? get destination {
    if (inquiry != null) return '/inquiries/$inquiry';
    if (booking != null) {
      return isMessage ? '/messages/$booking' : '/booking/$booking';
    }
    if (body.startsWith('Support replied to ticket')) return '/support';
    if (body.startsWith('Your listing #')) return '/owner';
    return null;
  }

  (String, IconData, Color) get style {
    if (isMessage) {
      return ('New message', Icons.forum_outlined, AppColors.messageColor);
    }
    if (body.startsWith('Rental #')) {
      return (
        'Rental reminder',
        Icons.schedule_rounded,
        AppColors.warningColor,
      );
    }
    if (body.startsWith('Support replied')) {
      return (
        'Customer support',
        Icons.headset_mic_outlined,
        AppColors.mainColor,
      );
    }
    if (booking == null) {
      return ('Announcement', Icons.campaign_outlined, AppColors.mainColor);
    }
    if (body.contains('cancelled') || body.contains('expired')) {
      return ('Booking update', Icons.event_busy_rounded, AppColors.errorColor);
    }
    if (body.contains('paid') ||
        body.contains('payment') ||
        body.contains('collect') ||
        body.contains('Refund')) {
      return (
        'Payment',
        Icons.account_balance_wallet_outlined,
        AppColors.successColor,
      );
    }
    return (
      'Booking update',
      Icons.event_available_rounded,
      AppColors.mainColor,
    );
  }

  String description(BuildContext c) {
    final parts = body.split(' · ');
    if (booking != null && parts.length == 3) {
      final action = parts[1];
      final text = switch (action) {
        'collect' => 'Payment received',
        'confirm' => 'Reservation confirmed',
        'activate' => 'Rental started',
        'complete' => 'Rental completed',
        'cancel' => 'Reservation cancelled',
        'approve extension' => 'Extension approved',
        'decline extension' => 'Extension declined',
        'extend' => 'Extension requested',
        'refund cash' => 'Refund issued',
        _ => action,
      };
      return "${c.t('Booking')} #$booking · ${c.t(text)}";
    }
    return c.t(body);
  }
}

class _NoticeCard extends StatelessWidget {
  final _Notice notice;
  const _NoticeCard(this.notice);

  @override
  Widget build(BuildContext c) {
    final (title, icon, color) = notice.style;
    final destination = notice.destination;
    final accent = c.dark ? Color.lerp(color, AppColors.darkText, .35)! : color;
    return Panel(
      padding: 14,
      onTap: destination == null ? null : () => c.push(destination),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: accent.withValues(alpha: .11),
            child: Icon(icon, color: accent, size: 21),
          ),
          side,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.t(title),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      DateFormat.Hm(Localizations.localeOf(c).languageCode)
                          .format(notice.time),
                      style: TextStyle(color: c.muted, fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        notice.description(c),
                        style: TextStyle(color: c.muted, height: 1.45),
                      ),
                    ),
                    if (destination != null)
                      Icon(
                        Icons.chevron_right_rounded,
                        color: c.muted,
                        size: 18,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
