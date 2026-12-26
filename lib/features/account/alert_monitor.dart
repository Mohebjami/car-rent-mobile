import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/ui.dart';
import 'notice.dart';

final _seenProvider = FutureProvider.autoDispose.family<int, int>((
  ref,
  userId,
) async {
  final store = await SharedPreferences.getInstance();
  return store.getInt('alerts.seen.$userId') ?? 0;
});

final unreadAlertsProvider = Provider.autoDispose<int>((ref) {
  final id = ref.watch(accountProvider).value?['id'] as int?;
  if (id == null) return 0;
  final seen = ref.watch(_seenProvider(id)).value;
  final data = ref.watch(resourceProvider('alerts')).value;
  if (seen == null || data == null) return 0;
  return records(data['data']).where((row) => (row['id'] ?? 0) > seen).length;
});

Future<void> markAlertsSeen(WidgetRef ref, int latest) async {
  final id = ref.user?['id'] as int?;
  if (id == null) return;
  final key = 'alerts.seen.$id';
  try {
    final store = await SharedPreferences.getInstance();
    if (latest <= (store.getInt(key) ?? 0)) return;
    await store.setInt(key, latest);
    if (ref.context.mounted) ref.invalidate(_seenProvider(id));
  } catch (_) {
    debugPrint('Could not save notification read position.');
  }
}

class AlertMonitor extends ConsumerStatefulWidget {
  final Widget child;
  final GoRouter router;
  const AlertMonitor({required this.child, required this.router, super.key});

  @override
  ConsumerState<AlertMonitor> createState() => _AlertMonitorState();
}

class _AlertMonitorState extends ConsumerState<AlertMonitor>
    with WidgetsBindingObserver {
  final alerts = resourceProvider('alerts');
  Timer? timer;
  int? latest;
  bool active = true;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? banner;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(
      accountProvider.select((account) => account.value?['id']),
      (_, id) {
        latest = null;
        if (banner != null) ScaffoldMessenger.of(context).clearSnackBars();
        banner = null;
        timer?.cancel();
        if (id != null) {
          timer = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
        }
      },
      fireImmediately: true,
    );
  }

  void refresh() {
    if (active && ref.user != null && !ref.read(alerts).isLoading) {
      ref.invalidate(alerts);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (active) refresh();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void received(Json data) {
    final rows = records(data['data']);
    final id = rows.firstOrNull?['id'] as int? ?? 0;
    final previous = latest;
    if (previous == null || id > previous) latest = id;
    // Establish a baseline without replaying the user's notification history.
    if (previous == null || id <= previous || ref.user == null) return;
    final updates = rows
        .takeWhile((row) => (row['id'] ?? 0) > previous)
        .map(Notice.new);
    if (updates.any((notice) => notice.isVerification)) {
      ref.invalidate(accountProvider);
    }
    if (!active || widget.router.state.uri.path == '/alerts') return;
    final notice = updates.first;
    final messenger = ScaffoldMessenger.of(context);
    if (banner != null) messenger.clearSnackBars();
    banner = messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        content: Text(
          notice.description(context),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        action: SnackBarAction(
          label: context.t('View'),
          onPressed: () {
            if (mounted &&
                ref.user != null &&
                widget.router.state.uri.path != '/alerts') {
              widget.router.push('/alerts');
            }
          },
        ),
      ),
    );
    final shown = banner!;
    shown.closed.then((_) {
      if (banner == shown) banner = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final id = ref.watch(
      accountProvider.select((account) => account.value?['id']),
    );
    if (id != null) {
      ref.listen(alerts, (_, next) {
        if (next.asData case final data?) received(data.value);
      });
    }
    return widget.child;
  }
}
