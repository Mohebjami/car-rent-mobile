import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../core/ui.dart';

bool get firebaseReady => !kIsWeb && Firebase.apps.isNotEmpty;
Future<void> initFirebase() async {
  if (kIsWeb || !const bool.fromEnvironment('FIREBASE_ENABLED')) return;
  await Firebase.initializeApp();
  await GoogleSignIn.instance.initialize();
}

Future<void> registerNotifications(RentalApi api) async {
  final messaging = FirebaseMessaging.instance;
  final permission = await messaging.requestPermission();
  if (permission.authorizationStatus != AuthorizationStatus.authorized) {
    throw const FormatException('Enable notifications in device settings.');
  }
  final token = await messaging.getToken();
  if (token == null || api.token == null) {
    throw const FormatException('Please try again.');
  }
  await api.rememberDevice(token);
}

class Login extends ConsumerStatefulWidget {
  const Login({super.key});
  @override
  ConsumerState<Login> createState() => _LoginState();
}

class _LoginState extends ConsumerState<Login> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController(),
      phone = TextEditingController(),
      otp = TextEditingController();
  String mode = 'login';
  bool reveal = false;
  String? verification;
  final modes = {
    'login': 'Sign in',
    'register': 'Create account',
    'forgot': 'Reset password',
    'phone': 'Phone verification',
  };
  @override
  void dispose() {
    for (final field in [email, password, name, phone, otp]) {
      field.dispose();
    }
    super.dispose();
  }

  void change(String value) {
    FocusScope.of(context).unfocus();
    otp.clear();
    password.clear();
    setState(() {
      mode = value;
      reveal = false;
      verification = null;
    });
  }

  Future<void> exchange(UserCredential result) async {
    final token = await result.user!.getIdToken();
    if (!mounted) return;
    await ref.read(accountProvider.notifier).authenticate('firebase', {
      'token': token,
    });
    if (mounted) context.pop(true);
  }

  Future<void> google() async {
    final account = await GoogleSignIn.instance.authenticate();
    final credential = GoogleAuthProvider.credential(
      idToken: account.authentication.idToken,
    );
    await exchange(
      await FirebaseAuth.instance.signInWithCredential(credential),
    );
  }

  Future<void> sendOtp() async {
    if (!validateFields(form)) return;
    if (verification != null) {
      await exchange(
        await FirebaseAuth.instance.signInWithCredential(
          PhoneAuthProvider.credential(
            verificationId: verification!,
            smsCode: otp.text.trim(),
          ),
        ),
      );
      return;
    }
    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: phone.text.trim(),
      verificationCompleted: (credential) async {
        if (mounted) {
          await guard(
            context,
            () async => exchange(
              await FirebaseAuth.instance.signInWithCredential(credential),
            ),
          );
        }
      },
      verificationFailed: (e) {
        if (mounted) toast(context, 'Could not verify your phone.');
      },
      codeSent: (id, _) {
        if (mounted) setState(() => verification = id);
      },
      codeAutoRetrievalTimeout: (id) {
        if (mounted) setState(() => verification = id);
      },
    );
  }

  Future<void> submit() async {
    if (!validateFields(form)) return;
    if (mode == 'forgot') {
      await ref.api.post('forgot', {'email': email.text.trim()});
      if (mounted) {
        toast(context, 'If your account exists, check your email.');
        change('login');
      }
      return;
    }
    await ref.read(accountProvider.notifier).authenticate(mode, {
      'email': email.text.trim(),
      'password': password.text,
      if (mode == 'register') 'name': name.text.trim(),
    });
    if (mounted) context.pop(true);
  }

  @override
  Widget build(BuildContext c) {
    final external =
        firebaseReady && ref.watch(catalogProvider).value?['firebase'] == true;
    return Scaffold(
      appBar: AppBar(
        actions: [
          PopupMenuButton<String>(
            tooltip: c.t('Language'),
            icon: const Icon(Icons.translate),
            initialValue: ref.watch(preferencesProvider)['lang'],
            onSelected: (value) =>
                ref.read(preferencesProvider.notifier).set('lang', value),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'en', child: Text('English')),
              PopupMenuItem(value: 'fa', child: Text('فارسی')),
              PopupMenuItem(value: 'ar', child: Text('العربية')),
            ],
          ),
        ],
      ),
      body: Form(
        key: form,
        child: Body(key: ValueKey(mode), [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset('assets/roadora.png', width: 46, height: 46),
              ),
              side,
              Flexible(
                child: Text('Roadora', style: Theme.of(c).textTheme.titleLarge),
              ),
            ],
          ),
          gap,
          Text(c.t(modes[mode]!), style: Theme.of(c).textTheme.headlineMedium),
          if (mode == 'forgot') ...[
            small,
            Text(
              c.t('Enter your email to receive a password reset link.'),
              style: TextStyle(color: c.muted),
            ),
          ],
          const SizedBox(height: 24),
          if (mode == 'phone') ...[
            if (verification == null)
              Field(
                'Phone with country code',
                phone,
                type: TextInputType.phone,
                check: (s) => RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(s)
                    ? null
                    : 'Invalid phone number',
              )
            else
              Field(
                'Verification code',
                otp,
                type: TextInputType.number,
                check: (s) => s.length == 6 ? null : 'Enter six digits',
              ),
            Primary(verification == null ? 'Send code' : 'Verify', sendOtp),
            if (verification != null)
              TextButton(
                onPressed: () => change('phone'),
                child: Text(c.t('Resend code')),
              ),
          ] else ...[
            if (mode == 'register') Field('Full name', name),
            Field(
              'Email',
              email,
              type: TextInputType.emailAddress,
              check: (s) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)
                  ? null
                  : 'Invalid email',
            ),
            if (mode != 'forgot')
              Field(
                'Password',
                password,
                password: true,
                visible: reveal,
                suffix: IconButton(
                  onPressed: () => setState(() => reveal = !reveal),
                  tooltip: c.t(reveal ? 'Hide password' : 'Show password'),
                  icon: Icon(
                    reveal
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
                check: (s) => mode == 'register' && s.length < 10
                    ? 'Use at least 10 characters'
                    : null,
              ),
            if (mode == 'login')
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => change('forgot'),
                  child: Text(c.t('Forgot password?')),
                ),
              ),
            Primary(modes[mode]!, submit),
          ],
          small,
          TextButton(
            onPressed: () => change(mode == 'login' ? 'register' : 'login'),
            child: Text(c.t(mode == 'login' ? 'Create account' : 'Sign in')),
          ),
          if (external && mode == 'login') ...[
            const Divider(),
            small,
            OutlinedButton.icon(
              onPressed: () => change('phone'),
              icon: const Icon(Icons.phone_outlined),
              label: Text(c.t('Continue with phone')),
            ),
            OutlinedButton(
              onPressed: () => guard(c, google),
              child: Text(c.t('Continue with Google')),
            ),
            OutlinedButton.icon(
              onPressed: () => guard(
                c,
                () async => exchange(
                  await FirebaseAuth.instance.signInWithProvider(
                    AppleAuthProvider(),
                  ),
                ),
              ),
              icon: const Icon(Icons.apple),
              label: Text(c.t('Continue with Apple')),
            ),
          ],
        ], keepFields: true),
      ),
    );
  }
}
