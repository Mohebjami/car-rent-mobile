import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/ui.dart';
import '../booking/checkout.dart';
import '../booking/payment.dart';
import 'auth.dart';

class Profile extends ConsumerWidget {
  const Profile({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final auth = ref.watch(accountProvider);
    final user = auth.value;
    final settings = ref.watch(preferencesProvider);
    final data = ref.watch(catalogProvider).value;
    Widget option(String title, IconData icon, VoidCallback tap) => ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: tap,
      leading: Icon(icon, color: Theme.of(c).colorScheme.primary),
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
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: blue,
                    foregroundColor: Colors.white,
                    child: Text(
                      user['name'].toString().characters.first.toUpperCase(),
                    ),
                  ),
                  side,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user['name'],
                          style: Theme.of(c).textTheme.titleMedium,
                        ),
                        Text(
                          user['phone'] ?? user['email'],
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.edit_outlined, size: 20),
                ],
              ),
            ),
            small,
            if (user['role'] == 'owner') ...[
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.t('Verification documents'),
                      style: Theme.of(c).textTheme.titleMedium,
                    ),
                    small,
                    Text(
                      c.t(
                        user['identity_uploaded'] == true
                            ? 'ID / Passport uploaded'
                            : 'Upload your ID card or passport scan before listing a car.',
                      ),
                    ),
                    Text(
                      user['phone'] != null
                          ? "${c.t('Phone number')}: ${user['phone']}"
                          : c.t('Add a phone number before listing a car.'),
                    ),
                    small,
                    if (user['phone'] == null)
                      OutlinedButton.icon(
                        onPressed: () => c.push('/edit'),
                        icon: const Icon(Icons.phone_outlined),
                        label: Text(c.t('Add phone number')),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: () => guard(c, () async {
                          final file = await pickDocument();
                          if (file == null) return;
                          await ref
                              .read(accountProvider.notifier)
                              .updateProfile(
                                'identity',
                                FormData.fromMap({
                                  'phone': user['phone'].toString(),
                                  'identity': await photoFile(file),
                                }),
                              );
                          if (c.mounted) toast(c, 'Identity document uploaded');
                        }),
                        icon: const Icon(Icons.upload_file),
                        label: Text(
                          c.t(
                            user['identity_uploaded'] == true
                                ? 'Replace ID / Passport'
                                : 'Upload ID / Passport',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              small,
            ],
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
                children: [
                  Row(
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

class EditAccount extends ConsumerStatefulWidget {
  final bool business;
  const EditAccount(this.business, {super.key});
  @override
  ConsumerState<EditAccount> createState() => _EditAccountState();
}

class _EditAccountState extends ConsumerState<EditAccount> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      registration = TextEditingController(),
      phone = TextEditingController();
  XFile? identity;
  @override
  void initState() {
    super.initState();
    if (!widget.business) {
      name.text = ref.user?['name'] ?? '';
      phone.text = ref.user?['phone'] ?? '';
    }
  }

  @override
  void dispose() {
    name.dispose();
    registration.dispose();
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      title: Text(
        c.t(widget.business ? 'Business registration' : 'Edit profile'),
      ),
    ),
    body: SignInGate(
      child: Form(
        key: form,
        child: Body([
          Field(widget.business ? 'Business name' : 'Full name', name),
          Field(
            'Phone with country code',
            phone,
            type: TextInputType.phone,
            requiredField: true,
            check: (s) => RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(s.trim())
                ? null
                : 'Invalid phone number',
          ),
          if (widget.business) ...[
            Field('Registration number', registration),
            const Heading('Identity document'),
            Text(
              c.t('Upload your ID card or passport scan (JPG, PNG, or PDF).'),
            ),
            small,
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                identity == null ? Icons.upload_file : Icons.check_circle,
                color: blue,
              ),
              title: Text(c.t(identity?.name ?? 'ID card or passport')),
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
                  widget.business ? 'business' : 'profile',
                  widget.business
                      ? FormData.fromMap({
                          'business': name.text.trim(),
                          'registration': registration.text.trim(),
                          'phone': phone.text.trim(),
                          'identity': await photoFile(identity!),
                        })
                      : {'name': name.text.trim(), 'phone': phone.text.trim()},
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
      ),
    ),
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
  @override
  void initState() {
    super.initState();
    if (widget.path.endsWith('messages')) {
      timer = Timer.periodic(const Duration(seconds: 8), (_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          ref.invalidate(resourceProvider(widget.path));
        }
      });
    }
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
                if (messages) list = list.reversed.toList();
                return Column(
                  children: [
                    if (inquiry)
                      ListTile(
                        leading: const Icon(
                          Icons.directions_car_outlined,
                          color: blue,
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
                                    messages &&
                                        row['user_id'] == ref.user?['id']
                                    ? AlignmentDirectional.centerEnd
                                    : AlignmentDirectional.centerStart,
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color:
                                        messages &&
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
                                      Text(row['body']),
                                      small,
                                      Text(
                                        date(c, row['created_at']),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: c.muted,
                                        ),
                                      ),
                                      if (row['reply'] != null) ...[
                                        const Divider(),
                                        Text(row['reply']),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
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
              child: Row(
                children: [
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
                    onPressed: sending
                        ? null
                        : () => guard(c, () async {
                            final draft = input.text;
                            if (draft.trim().isEmpty) return;
                            setState(() => sending = true);
                            try {
                              await ref.api.post(widget.path, {
                                'body': draft.trim(),
                              });
                              if (mounted) {
                                if (input.text == draft) input.clear();
                                ref.invalidate(provider);
                                if (inquiry) {
                                  ref.invalidate(resourceProvider('inquiries'));
                                }
                              }
                            } finally {
                              if (mounted) setState(() => sending = false);
                            }
                          }),
                    icon: sending
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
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
                      row['body'],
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
