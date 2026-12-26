import 'dart:async';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/ui.dart';
import '../booking/checkout.dart';
import '../booking/payment.dart';
import 'alert_monitor.dart';
import 'auth.dart';
import 'chat_document.dart';
import 'phone_field.dart';
import 'verification_badge.dart';

class Profile extends ConsumerWidget {
  const Profile({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final auth = ref.watch(accountProvider);
    final firebaseReady = ref.watch(firebaseReadyProvider).value == true;
    final user = auth.value;
    final settings = ref.watch(preferencesProvider);
    final data = ref.watch(catalogProvider).value;
    Widget option(
      String title,
      IconData icon,
      VoidCallback tap, {
      int unread = 0,
    }) => ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: tap,
      leading: Badge.count(
        count: unread,
        isLabelVisible: unread > 0,
        child: Icon(icon, color: Theme.of(c).colorScheme.primary),
      ),
      title: Text(c.t(title)),
      trailing: const Icon(Icons.chevron_right, size: 20),
    );
    Widget pick(
      String title,
      String key,
      Map<String, String> values,
      String fallback,
    ) => Pick<String>(
      title,
      settings[key] ?? fallback,
      values,
      (value) => ref.read(preferencesProvider.notifier).set(key, value!),
    );
    return Scaffold(
      appBar: AppBar(title: Text(c.t('Profile'))),
      body: Body(
        [
          if (auth.isLoading)
            const LinearProgressIndicator()
          else if (auth.hasError)
            Empty(
              errorText(c, auth.error),
              retry: () => ref.invalidate(accountProvider),
            )
          else if (user == null)
            const AccountPrompt(
              icon: Icons.person_outline_rounded,
              message: 'Sign in to manage your rentals',
            )
          else ...[
            Panel(
              onTap: () => c.push('/edit'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Theme.of(c).colorScheme.primary
                              .withValues(alpha: .1),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.person_outline_rounded,
                          color: Theme.of(c).colorScheme.primary,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: c.panel,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          c.t(user['role'] == 'owner' ? 'Owner' : 'Customer'),
                          style: TextStyle(
                            color: c.muted,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      side,
                      const Icon(Icons.edit_outlined, size: 20),
                    ],
                  ),
                  gap,
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        user['name']?.toString() ?? '',
                        style: Theme.of(c).textTheme.titleLarge?.copyWith(
                          fontFamily: Theme.of(c)
                              .textTheme
                              .bodyMedium
                              ?.fontFamily,
                        ),
                      ),
                      if (user['role'] == 'owner') VerificationBadge(user),
                    ],
                  ),
                  small,
                  if (user['email'] != null)
                    Text(
                      user['email'].toString(),
                      style: TextStyle(color: c.muted),
                    ),
                  if (user['phone'] != null)
                    Text(
                      user['phone'].toString(),
                      style: TextStyle(color: c.muted),
                    ),
                ],
              ),
            ),
            small,
            if (user['role'] != 'admin')
              option(
                user['role'] == 'owner' ? 'Owner dashboard' : 'List your cars',
                Icons.storefront_outlined,
                () => c.push(user['role'] == 'owner' ? '/owner' : '/business'),
              ),
            option(
              'Payment history',
              Icons.receipt_long_outlined,
              () => c.push('/payments'),
            ),
            option(
              'Vehicle messages',
              Icons.forum_outlined,
              () => c.push('/inquiries'),
            ),
            option(
              'Notifications',
              Icons.notifications_none_rounded,
              () => c.push('/alerts'),
              unread: ref.watch(unreadAlertsProvider),
            ),
            if (firebaseReady && data?['firebase'] == true)
              option(
                'Enable push notifications',
                Icons.notifications_active_outlined,
                () => guard(c, () async {
                  await registerNotifications(ref.api);
                  if (c.mounted) toast(c, 'Notifications enabled');
                }),
              ),
            option(
              'Customer support',
              Icons.support_agent_rounded,
              () => c.push('/support'),
            ),
          ],
          if (data?['whatsapp'] != null)
            option(
              'WhatsApp support',
              Icons.chat_outlined,
              () =>
                  guard(c, () => openUrl("https://wa.me/${data!['whatsapp']}")),
            ),
          const Heading('Preferences'),
          pick('Language', 'lang', {
            'en': 'English',
            'fa': 'فارسی',
            'ar': 'العربية',
          }, 'en'),
          pick('Appearance', 'theme', {
            'system': 'System',
            'light': 'Light',
            'dark': 'Dark',
          }, 'system'),
          pick('Currency', 'currency', {
            'AFN': 'AFN',
            'USD': 'USD',
            'EUR': 'EUR',
          }, 'AFN'),
          if (data?['currencies'] != null)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          c.t('Exchange rates'),
                          style: Theme.of(c).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: c.t('Refresh'),
                        onPressed: () => ref.invalidate(catalogProvider),
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                  for (final code in ['USD', 'EUR'])
                    if (data!['currencies'][code] != null)
                      RowInfo('1 $code', "${data['currencies'][code]} AFN"),
                  SizedBox(height: 6),
                  Text(
                    data?['rates_updated_at'] == null
                        ? c.t('Example rates')
                        : "${c.t('Updated')} · ${data!['rates_updated_at']} UTC",
                  ),
                  Text(
                    c.t(
                      'Prices are based in AFN. Card payments are charged in USD.',
                    ),
                  ),
                ],
              ),
            ),
          const RentalTerms(),
          if (user != null)
            TextButton(
              onPressed: () => guard(c, () async {
                await ref.read(accountProvider.notifier).logout();
                if (firebaseReady) {
                  await FirebaseAuth.instance.signOut();
                  await FirebaseMessaging.instance.deleteToken();
                }
              }),
              child: Text(c.t('Sign out')),
            ),
        ],
        refresh: () async {
          final _ = await ref.refresh(accountProvider.future);
        },
      ),
    );
  }
}

class EditAccount extends StatelessWidget {
  final bool business;
  const EditAccount(this.business, {super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        context.t(business ? 'Business registration' : 'Edit profile'),
      ),
    ),
    body: SignInGate(child: _AccountForm(business)),
  );
}

class _AccountForm extends ConsumerStatefulWidget {
  final bool business;
  const _AccountForm(this.business);
  @override
  ConsumerState<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<_AccountForm> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(), phone = TextEditingController();
  XFile? identity;
  @override
  void initState() {
    super.initState();
    final user = ref.user;
    name.text = user?[widget.business ? 'business' : 'name'] ?? '';
    phone.text = user?['phone'] ?? '';
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => Form(
    key: form,
    child: Body([
      Field(
        widget.business ? 'Business name (optional)' : 'Full name',
        name,
        requiredField: !widget.business,
        helper: widget.business
            ? 'Leave blank to use your account name.'
            : null,
      ),
      PhoneField(phone),
      if (widget.business ||
          ref.watch(accountProvider).value?['role'] == 'owner') ...[
        const Heading('Identity document'),
        Text(c.t('Upload your ID card or passport scan (JPG, PNG, or PDF).')),
        small,
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            identity == null ? Icons.upload_file : Icons.check_circle,
            color: AppColors.mainColor,
          ),
          title: Text(
            c.t(
              identity?.name ??
                  (widget.business
                      ? 'ID card or passport'
                      : ref.user?['identity_uploaded'] == true
                      ? 'Replace ID / Passport'
                      : 'Upload ID / Passport'),
            ),
          ),
          trailing: identity == null
              ? null
              : IconButton(
                  onPressed: () => setState(() => identity = null),
                  icon: const Icon(Icons.close),
                ),
          onTap: () => guard(c, () async {
            final file = await pickDocument();
            if (file != null && mounted) setState(() => identity = file);
          }),
        ),
      ],
      Primary('Save', () async {
        if (!validateFields(form)) return;
        if (widget.business && identity == null) {
          throw const FormatException('Select file');
        }
        await ref
            .read(accountProvider.notifier)
            .updateProfile(
              widget.business
                  ? 'business'
                  : identity != null
                  ? 'identity'
                  : 'profile',
              identity != null
                  ? FormData.fromMap({
                      if (name.text.trim().isNotEmpty)
                        (widget.business ? 'business' : 'name'): name.text
                            .trim(),
                      'phone': phone.text,
                      'identity': await photoFile(identity!),
                    })
                  : {'name': name.text.trim(), 'phone': phone.text},
            );
        if (c.mounted) {
          if (widget.business) {
            c.pushReplacement('/owner');
          } else {
            c.pop();
          }
        }
      }),
    ], keepFields: true),
  );
}

class Inbox extends ConsumerStatefulWidget {
  final String path;
  const Inbox(this.path, {super.key});
  @override
  ConsumerState<Inbox> createState() => _InboxState();
}

class _InboxState extends ConsumerState<Inbox> {
  final input = TextEditingController();
  Timer? timer;
  bool sending = false;
  bool picking = false;
  PlatformFile? attachment;

  Future<void> attach() async {
    setState(() => picking = true);
    try {
      final file = await pickChatDocument();
      if (mounted && file != null) setState(() => attachment = file);
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> send() async {
    final draft = input.text;
    final file = attachment;
    if (draft.trim().isEmpty && file == null) return;
    setState(() => sending = true);
    try {
      final payload = file == null
          ? {'body': draft.trim()}
          : FormData.fromMap({
              if (draft.trim().isNotEmpty) 'body': draft.trim(),
              'attachment': await chatUpload(file),
            });
      if (!mounted) return;
      await ref.api.post(widget.path, payload);
      if (!mounted) return;
      if (input.text == draft) input.clear();
      attachment = null;
      ref.invalidate(resourceProvider(widget.path));
      if (widget.path.startsWith('inquiries/')) {
        ref.invalidate(resourceProvider('inquiries'));
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        ref.invalidate(resourceProvider(widget.path));
      }
    });
  }

  @override
  void dispose() {
    input.dispose();
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final messages = widget.path.endsWith('messages');
    final inquiry = widget.path.startsWith('inquiries/');
    final provider = resourceProvider(widget.path);
    return Scaffold(
      appBar: AppBar(
        title: Text(c.t(messages ? 'Messages' : 'Customer support')),
      ),
      body: SignInGate(
        child: Column(
          children: [
            Expanded(
              child: Remote(widget.path, (result) {
                var list = records(result['data']);
                if (messages) {
                  list = list.reversed.toList();
                } else if (!inquiry) {
                  list.sort(
                    (a, b) => (a['id'] as num? ?? 0).compareTo(
                      b['id'] as num? ?? 0,
                    ),
                  );
                }
                return Column(
                  children: [
                    if (inquiry)
                      ListTile(
                        leading: const Icon(
                          Icons.directions_car_outlined,
                          color: AppColors.mainColor,
                        ),
                        title: Text(
                          result['contact'] ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(result['vehicle'] ?? ''),
                      ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () async {
                          final _ = await ref.refresh(provider.future);
                        },
                        child: ListView(
                          reverse: messages,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(18),
                          children: [
                            if (list.isEmpty)
                              Empty(
                                inquiry
                                    ? 'Ask the owner about this car before booking.'
                                    : 'Nothing here yet',
                                icon: Icons.inbox_outlined,
                              ),
                            for (final row in list) ...[
                              Align(
                                alignment:
                                    !messages ||
                                        row['user_id'] == ref.user?['id']
                                    ? AlignmentDirectional.centerEnd
                                    : AlignmentDirectional.centerStart,
                                child: Container(
                                  constraints: BoxConstraints(
                                    maxWidth:
                                        MediaQuery.sizeOf(c).width * 0.78,
                                  ),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color:
                                        !messages ||
                                            row['user_id'] == ref.user?['id']
                                        ? Theme.of(c).colorScheme.primary
                                              .withValues(alpha: .12)
                                        : c.panel,
                                    borderRadius: BorderRadius.circular(17),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (messages &&
                                          row['attachment_name'] != null) ...[
                                        ChatDocument(
                                          key: ValueKey(row['id']),
                                          name: row['attachment_name'],
                                          size: row['attachment_size'],
                                          path:
                                              "${widget.path}/${row['id']}/attachment",
                                        ),
                                        if (row['body'] != '') small,
                                      ],
                                      if (row['body'] != '') Text(row['body']),
                                      small,
                                      Text(
                                        date(c, row['created_at']),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: c.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (!messages && row['reply'] != null) ...[
                                small,
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Container(
                                    constraints: BoxConstraints(
                                      maxWidth:
                                          MediaQuery.sizeOf(c).width * 0.78,
                                    ),
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: c.panel,
                                      borderRadius: BorderRadius.circular(17),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          c.t('Support'),
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Theme.of(
                                              c,
                                            ).colorScheme.primary,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text('${row['reply']}'),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                              small,
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
            SafeArea(
              top: false,
              minimum: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (attachment case final file?) ...[
                    ChatDocument(
                      name: file.name,
                      size: file.size,
                      remove: sending
                          ? null
                          : () => setState(() => attachment = null),
                    ),
                    small,
                  ],
                  Row(
                    children: [
                      if (messages)
                        IconButton(
                          tooltip: c.t('Attach document'),
                          color: AppColors.mainColor,
                          onPressed: sending || picking
                              ? null
                              : () => guard(c, attach),
                          icon: const Icon(Icons.attach_file_rounded),
                        ),
                      Expanded(
                        child: TextField(
                          controller: input,
                          maxLines: 3,
                          minLines: 1,
                          decoration: InputDecoration(
                            hintText: c.t(
                              messages ? 'Message' : 'Describe your issue',
                            ),
                          ),
                        ),
                      ),
                      side,
                      IconButton.filled(
                        tooltip: c.t('Send'),
                        onPressed: sending || picking
                            ? null
                            : () => guard(c, send),
                        icon: sending
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Inquiries extends ConsumerWidget {
  const Inquiries({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: Text(c.t('Vehicle messages'))),
    body: SignInGate(
      child: Remote('inquiries', (result) {
        final threads = records(result['data']);
        return Body(
          [
            if (threads.isEmpty)
              const Empty(
                'No vehicle messages yet',
                icon: Icons.forum_outlined,
              ),
            for (final row in threads) ...[
              Panel(
                onTap: () async {
                  await c.push(
                    "/inquiries/${row['vehicle_id']}/${row['customer_id']}",
                  );
                  if (c.mounted) ref.invalidate(resourceProvider('inquiries'));
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            row['customer_id'] == ref.user?['id']
                                ? row['owner']
                                : row['customer'],
                            style: Theme.of(c).textTheme.titleMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        side,
                        Text(
                          date(c, row['created_at']),
                          style: TextStyle(color: c.muted, fontSize: 11),
                        ),
                      ],
                    ),
                    Text(
                      "${row['brand']} ${row['model']}",
                      style: TextStyle(
                        color: Theme.of(c).colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    small,
                    Text(
                      row['body'] == ''
                          ? row['attachment_name'] ?? ''
                          : row['body'],

                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.muted),
                    ),
                  ],
                ),
              ),
              small,
            ],
          ],
          refresh: () async {
            final _ = await ref.refresh(resourceProvider('inquiries').future);
          },
        );
      }),
    ),
  );
}
