import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'strings.dart';
export 'api.dart';
export 'brand.dart';
export 'strings.dart';

export 'package:flutter/material.dart';
export 'package:flutter_riverpod/flutter_riverpod.dart';
export 'package:go_router/go_router.dart';

const blue = Color(0xff2456f5);
const gap = SizedBox(height: 16);
const small = SizedBox(height: 8);
const side = SizedBox(width: 12);
DateTime localTime(dynamic time) {
  // The API sends both ISO instants and SQL timestamps in UTC.
  final value = time is DateTime
      ? time
      : DateTime.parse(
          RegExp(r'^\d{4}-\d{2}-\d{2} \d\d:\d\d:\d\d(?:\.\d+)?$').hasMatch(time)
              ? '${time}Z'
              : time,
        );
  return value.toLocal();
}

String date(BuildContext c, dynamic time, {bool year = false}) {
  return DateFormat(
    year ? 'd MMM yyyy · HH:mm' : 'd MMM · HH:mm',
    Localizations.localeOf(c).languageCode,
  ).format(localTime(time));
}

String errorText(BuildContext c, Object? error) {
  if (error is DioException) {
    final response = error.response;
    if (response == null) return c.t('Check your connection and try again.');
    if (response.statusCode == 401) {
      return c.t('Please sign in again or check your password.');
    }
    if (response.statusCode == 413) return c.t('File too large');
    if (response.statusCode == 429) {
      return c.t('Too many requests. Try again shortly.');
    }
    if (response.statusCode == 403) {
      return c.t('This action is unavailable for your account.');
    }
    if (response.statusCode == 404) {
      return c.t('This item is no longer available.');
    }
    if ((response.statusCode ?? 0) < 500 && response.data is Map) {
      return c.t(response.data['message'] ?? 'Please try again.');
    }
  }
  if (error is FormatException) return c.t(error.message);
  return c.t('Please try again.');
}

bool validateFields(GlobalKey<FormState> form) {
  final invalid = form.currentState!.validateGranularly();
  if (invalid.isEmpty) return true;
  final first = invalid.first;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (first.mounted) {
      Scrollable.ensureVisible(
        first.context,
        alignment: .2,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    }
  });
  return false;
}

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(context.t(text)),
        behavior: SnackBarBehavior.floating,
      ),
    );
}

Future<void> guard(BuildContext context, Future<void> Function() run) async {
  try {
    await run();
  } catch (e) {
    if (context.mounted) toast(context, errorText(context, e));
  }
}

Future<void> ensureGalleryPermission() async {
  if (kIsWeb) return;
  final photos = await Permission.photos.status;
  if (photos.isGranted || photos.isLimited) return;
  final storage = await Permission.storage.status;
  if (storage.isGranted) return;
  final requested = await Permission.photos.request();
  if (requested.isGranted || requested.isLimited) return;
  final fallback = await Permission.storage.request();
  if (fallback.isGranted) return;
  if (requested.isPermanentlyDenied || fallback.isPermanentlyDenied) {
    await openAppSettings();
  }
  throw const FormatException('Enable gallery access in device settings.');
}

Future<bool> requireUser(BuildContext context, WidgetRef ref) async {
  if (ref.user != null) return true;
  return await context.push<bool>('/login') ?? false;
}

Future<void> openUrl(String url) async {
  if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
    throw const FormatException('Please try again.');
  }
}

Future<bool> confirm(BuildContext c, String title, [String? body]) async =>
    await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: Text(c.t(title)),
        content: body == null ? null : Text(c.t(body)),
        actions: [
          TextButton(onPressed: () => ctx.pop(false), child: Text(c.t('Back'))),
          FilledButton(
            onPressed: () => ctx.pop(true),
            child: Text(c.t('Confirm')),
          ),
        ],
      ),
    ) ??
    false;

class Primary extends StatefulWidget {
  final String label;
  final Future<void> Function()? run;
  final IconData? icon;
  const Primary(this.label, this.run, {super.key, this.icon});
  @override
  State<Primary> createState() => _PrimaryState();
}

class _PrimaryState extends State<Primary> {
  bool busy = false;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: busy || widget.run == null
          ? null
          : () async {
              setState(() => busy = true);
              await guard(context, widget.run!);
              if (mounted) setState(() => busy = false);
            },
      child: busy
          ? const SizedBox.square(
              dimension: 19,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[Icon(widget.icon, size: 19), side],
                Flexible(
                  child: Text(
                    context.t(widget.label),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
    ),
  );
}

class Body extends StatelessWidget {
  final List<Widget> children;
  final Future<void> Function()? refresh;
  final bool keepFields;
  const Body(this.children, {super.key, this.refresh, this.keepFields = false});
  @override
  Widget build(BuildContext context) {
    final content = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      // Scroll behind the floating iOS bar, but let the last item clear it.
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        36 + MediaQuery.paddingOf(context).bottom,
      ),
      // Form validation and in-flight price quotes must stay mounted offscreen.
      children: keepFields
          ? [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ]
          : children,
    );
    return SafeArea(
      top: false,
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: refresh == null
              ? content
              : RefreshIndicator(onRefresh: refresh!, child: content),
        ),
      ),
    );
  }
}

class Heading extends StatelessWidget {
  final String title;
  final VoidCallback? more;
  const Heading(this.title, {super.key, this.more});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 15, bottom: 9),
    child: Row(
      children: [
        Expanded(
          child: Text(
            context.t(title),
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        if (more != null)
          InkWell(
            onTap: more,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Text(
                context.t('See all'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class Panel extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double padding;
  const Panel({required this.child, this.onTap, this.padding = 16, super.key});
  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).scaffoldBackgroundColor,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: context.line),
    ),
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: EdgeInsets.all(padding), child: child),
    ),
  );
}

class Empty extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? retry;
  const Empty(
    this.label, {
    this.icon = Icons.directions_car_outlined,
    this.retry,
    super.key,
  });
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: context.muted),
            gap,
            Text(context.t(label), textAlign: TextAlign.center),
            if (retry != null)
              TextButton(onPressed: retry, child: Text(context.t('Try again'))),
          ],
        ),
      ),
    ),
  );
}

class Skeleton extends StatefulWidget {
  const Skeleton({super.key});
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
    lowerBound: .35,
    upperBound: 1,
  )..repeat(reverse: true);
  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: animation,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final height in [44.0, 114.0, 26.0, 90.0])
          Container(
            height: height,
            margin: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.line,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
      ],
    ),
  );
}

class Remote extends ConsumerWidget {
  final String path;
  final Widget Function(Json data) builder;
  const Remote(this.path, this.builder, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = path == 'catalog'
        ? catalogProvider
        : resourceProvider(path);
    return ref
        .watch(provider)
        .when(
          data: builder,
          error: (e, s) => Empty(
            errorText(context, e),
            icon: Icons.cloud_off_outlined,
            retry: () => ref.invalidate(provider),
          ),
          loading: () => const SingleChildScrollView(child: Skeleton()),
        );
  }
}

class Picture extends StatelessWidget {
  final String path;
  final double? height;
  const Picture(this.path, {super.key, this.height});
  @override
  Widget build(BuildContext context) => Image.network(
    path.startsWith('https://') ? path : '$origin$path',
    height: height,
    width: double.infinity,
    fit: BoxFit.cover,
    alignment: const Alignment(0, .55),
    frameBuilder: (c, w, f, s) => AnimatedOpacity(
      opacity: f == null ? 0 : 1,
      duration: const Duration(milliseconds: 230),
      child: w,
    ),
    errorBuilder: (c, e, s) => Container(
      height: height,
      color: c.panel,
      child: const Center(child: Icon(Icons.broken_image_outlined)),
    ),
  );
}

class Field extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool password, requiredField;
  final TextInputType? type;
  final int lines;
  final int? limit;
  final Widget? suffix;
  final Widget? prefix;
  final String? helper;
  final bool visible;
  final String? Function(String)? check;
  const Field(
    this.label,
    this.controller, {
    super.key,
    this.password = false,
    this.requiredField = true,
    this.type,
    this.lines = 1,
    this.limit,
    this.suffix,
    this.prefix,
    this.helper,
    this.visible = false,
    this.check,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      obscureText: password && !visible,
      enableSuggestions: !password,
      autocorrect: !password && type == null,
      maxLength: limit,
      textDirection:
          type == TextInputType.phone ||
              type == TextInputType.emailAddress ||
              password
          ? TextDirection.ltr
          : null,
      keyboardType: type,
      maxLines: lines,
      decoration: InputDecoration(
        labelText: context.t(label),
        suffixIcon: suffix,
        prefixIcon: prefix,
        helperText: helper == null ? null : context.t(helper!),
        helperMaxLines: 2,
        prefixIconConstraints: prefix == null
            ? null
            : const BoxConstraints(minWidth: 0, minHeight: 0),
        errorMaxLines: 3,
      ),
      validator: (v) {
        final input = v?.trim() ?? '';
        if (input.isEmpty && requiredField) return context.t('Required');
        if (input.isEmpty) return null;
        final error = check?.call(input);
        return error == null ? null : context.t(error);
      },
    ),
  );
}

class RowInfo extends StatelessWidget {
  final String label, value;
  const RowInfo(this.label, this.value, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(context.t(label), style: TextStyle(color: context.muted)),
        ),
        side,
        Flexible(
          child: Text(
            context.t(value),
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class Pick<T> extends StatelessWidget {
  final String label;
  final T? value;
  final Map<T, String> choices;
  final ValueChanged<T?> change;
  final bool any;
  final String? requiredMessage;
  const Pick(
    this.label,
    this.value,
    this.choices,
    this.change, {
    this.any = false,
    this.requiredMessage,
    super.key,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<T>(
      key: ValueKey('$label-$value'),
      isExpanded: true,
      initialValue: choices.containsKey(value) ? value : null,
      validator: (v) => v == null && requiredMessage != null
          ? context.t(requiredMessage!)
          : null,
      decoration: InputDecoration(labelText: context.t(label)),
      items: [
        if (any) DropdownMenuItem<T>(child: Text(context.t('All'))),
        for (final e in choices.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(context.t(e.value), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: change,
    ),
  );
}

class SignInGate extends ConsumerWidget {
  final Widget child;
  final String? message;
  final IconData icon;
  const SignInGate({
    required this.child,
    this.message,
    this.icon = Icons.person_outline,
    super.key,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(accountProvider)
      .when(
        data: (u) =>
            u != null ? child : AccountPrompt(message: message, icon: icon),
        error: (e, s) => Empty(
          errorText(context, e),
          retry: () => ref.invalidate(accountProvider),
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
      );
}

class AccountPrompt extends StatelessWidget {
  final String? message;
  final IconData icon;
  const AccountPrompt({super.key, this.message, required this.icon});

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(28)
          .copyWith(bottom: 28 + MediaQuery.paddingOf(context).bottom),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 345),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 40,
              backgroundColor: Theme.of(context).colorScheme.primary
                  .withValues(alpha: .09),
              child: Icon(
                icon,
                color: Theme.of(context).colorScheme.primary,
                size: 36,
              ),
            ),
            gap,
            Text(
              context.t(message ?? 'Sign in to continue'),
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Primary('Sign in', () async {
              await context.push('/login');
            }),
            if (message != null)
              TextButton(
                onPressed: () => context.go('/explore'),
                child: Text(context.t('Explore cars')),
              ),
          ],
        ),
      ),
    ),
  );
}
