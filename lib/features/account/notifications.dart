import 'package:intl/intl.dart' show DateFormat;

import '../../core/ui.dart';
import 'alert_monitor.dart';
import 'notice.dart';

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});
  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  String filter = 'All';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.user == null) return;
      final alerts = resourceProvider('alerts');
      if (!ref.read(alerts).isLoading) ref.invalidate(alerts);
    });
  }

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
        final rows = records(data['data']);
        final latest = rows.firstOrNull?['id'] as int?;
        if (latest != null &&
            filter == 'All' &&
            ModalRoute.isCurrentOf(c) == true) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && ModalRoute.isCurrentOf(c) == true) {
              markAlertsSeen(ref, latest);
            }
          });
        }
        final notices = rows
            .map(Notice.new)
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

class _NoticeCard extends StatelessWidget {
  final Notice notice;
  const _NoticeCard(this.notice);

  @override
  Widget build(BuildContext c) {
    final (title, icon, color) = notice.style;
    final destination = notice.destination;
    final accent = c.dark ? Color.lerp(color, AppColors.darkText, .35)! : color;
    return Panel(
      padding: 14,
      onTap: destination == null
          ? null
          : () {
              if (destination == '/profile') {
                c.go(destination);
              } else {
                c.push(destination);
              }
            },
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
