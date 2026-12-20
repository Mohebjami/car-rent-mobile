import '../../core/ui.dart';
import '../fleet/domain.dart';

class Ledger extends ConsumerWidget {
  final bool owner;
  const Ledger({super.key, this.owner = false});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final path = owner ? 'owner/transactions' : 'transactions';
    return Scaffold(
      appBar: AppBar(title: Text(c.t('Payment history'))),
      body: SignInGate(
        child: Remote(path, (result) {
          final list = records(result['data']);
          return Body(
            [
              if (list.isEmpty)
                const Empty(
                  'Nothing here yet',
                  icon: Icons.receipt_long_outlined,
                ),
              for (final item in list) ...[
                Panel(
                  onTap: () => c.push("/booking/${item['booking_id']}"),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.title,
                              style: Theme.of(c).textTheme.titleMedium,
                            ),
                          ),
                          side,
                          Flexible(
                            child: FittedBox(
                              child: Text(
                                ref.money(item['amount']),
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                  color: item['amount'] < 0
                                      ? AppColors.successColor
                                      : Theme.of(c).colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      RowInfo(
                        "${c.t(item['kind'])} · ${c.t(item['method'])}",
                        "#${item['booking_id']}",
                      ),
                      Text(
                        date(c, item['created_at'], year: true),
                        style: TextStyle(color: c.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                small,
              ],
            ],
            refresh: () async {
              final _ = await ref.refresh(resourceProvider(path).future);
            },
          );
        }),
      ),
    );
  }
}
