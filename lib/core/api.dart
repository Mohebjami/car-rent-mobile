import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:shared_preferences/shared_preferences.dart';

typedef Json = Map<String, dynamic>;
List<Json> records(dynamic input) => (input as List? ?? []).cast<Json>();
final origin = _apiOrigin();

String _apiOrigin() {
  const override = String.fromEnvironment('API_ORIGIN');
  final value = override.trim().replaceFirst(RegExp(r'/+$'), '');
  return value.isEmpty ? 'https://api.nojoomrentacar.com' : value;
}

class RentalApi {
  final dio = Dio(
    BaseOptions(
      baseUrl: '$origin/api/v1/',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
      headers: {'Accept': 'application/json'},
    ),
  );
  final vault = const FlutterSecureStorage();
  String? token;
  String? device;
  Future<void> rememberDevice(String next) async {
    final session = token;
    final previous = device;
    await post('devices', {
      'token': next,
      if (previous != null && previous != next) 'previous': previous,
    });
    if (token != session) return;
    device = next;
    if (!kIsWeb) await vault.write(key: 'nojoom-rent-device', value: next);
  }

  final SharedPreferences? prefs;
  RentalApi(this.prefs) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (token != null) options.headers['Authorization'] = 'Bearer $token';
          handler.next(options);
        },
      ),
    );
  }
  Future<Json> get(String path) async => (await dio.get<Json>(path)).data!;
  Future<Uint8List> download(String path) async {
    final response = await dio.get<Uint8List>(
      path,
      options: Options(responseType: ResponseType.bytes),
    );
    return response.data!;
  }

  Future<Json> post(String path, [Object? data]) async =>
      (await dio.post<Json>(path, data: data)).data!;
  Future<void> delete(String path) async {
    await dio.delete(path);
  }

  Future<void> save(String? value) async {
    token = value;
    if (kIsWeb) return;
    if (value == null) {
      await vault.delete(key: 'nojoom-rent-token');
    } else {
      await vault.write(key: 'nojoom-rent-token', value: value);
    }
  }
}

final apiProvider = Provider<RentalApi>(
  (ref) => throw StateError('API not initialized'),
);
final accountProvider = AsyncNotifierProvider<Account, Json?>(Account.new);

class Account extends AsyncNotifier<Json?> {
  RentalApi get api => ref.read(apiProvider);
  @override
  Future<Json?> build() async {
    api.token ??= kIsWeb
        ? null
        : await api.vault.read(key: 'nojoom-rent-token');
    if (api.token == null) return null;
    if (!kIsWeb) api.device ??= await api.vault.read(key: 'nojoom-rent-device');
    try {
      return await api.get('me');
    } on DioException catch (e) {
      if ([401, 403].contains(e.response?.statusCode)) {
        await api.save(null);
        return null;
      }
      rethrow;
    }
  }

  Future<void> authenticate(String path, Json input) async {
    final result = await api.post(path, input);
    await api.save(result['token']);
    state = AsyncData(result['user']);
  }

  Future<void> updateProfile(String path, Object input) async {
    state = AsyncData(await api.post(path, input));
  }

  Future<void> logout() async {
    try {
      await api.post('logout', {'device': api.device});
    } on DioException catch (e) {
      if (![401, 403].contains(e.response?.statusCode)) rethrow;
    }
    await api.save(null);
    api.device = null;
    if (!kIsWeb) await api.vault.delete(key: 'nojoom-rent-device');
    state = const AsyncData(null);
  }
}

final catalogProvider = FutureProvider<Json>(
  (ref) => ref.watch(apiProvider).get('catalog'),
);
final resourceProvider = FutureProvider.autoDispose.family<Json, String>((
  ref,
  path,
) {
  final account = ref.watch(accountProvider);
  if (path == 'alerts' && account.value == null) return {'data': <Json>[]};
  return ref.watch(apiProvider).get(path);
});
final favoritesProvider = FutureProvider<Set<int>>((ref) async {
  if (ref.watch(accountProvider).value == null) return {};
  return Set<int>.from((await ref.watch(apiProvider).get('favorites'))['ids']);
});

class Preferences extends Notifier<Map<String, String>> {
  SharedPreferences? _store;
  final _pending = <String, String>{};

  @override
  Map<String, String> build() {
    _store = ref.read(apiProvider).prefs;
    if (_store == null) _restore();
    return _settings(_store);
  }

  Future<void> _restore() async {
    try {
      final store = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      _store = store;
      state = {..._settings(store), ..._pending};
      for (final change in _pending.entries) {
        _save(change.key, change.value);
      }
      _pending.clear();
    } catch (error) {
      debugPrint('Could not load preferences: ${error.runtimeType}');
    }
  }

  Map<String, String> _settings(SharedPreferences? store) {
    final device =
        WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    final lang = store?.get('lang');
    return {
      'lang': lang is String && const ['en', 'fa', 'ar'].contains(lang)
          ? lang
          : const ['fa', 'ar'].contains(device)
          ? device
          : 'en',
      for (final k in ['theme', 'currency', 'city', 'code'])
        if (store?.get(k) case final String value)
          if (k != 'currency' || const ['AFN', 'USD', 'EUR'].contains(value))
            k: value,
    };
  }

  void set(String k, String v) {
    state = {...state, k: v};
    if (_store == null) {
      _pending[k] = v;
    } else {
      _save(k, v);
    }
  }

  Future<void> _save(String key, String value) async {
    try {
      await _store!.setString(key, value);
    } catch (error) {
      debugPrint('Could not save preference: ${error.runtimeType}');
    }
  }
}

final preferencesProvider = NotifierProvider<Preferences, Map<String, String>>(
  Preferences.new,
);

final _whole = NumberFormat('#,##0', 'en_US');
final _fractional = NumberFormat('#,##0.00', 'en_US');

extension RentalRef on WidgetRef {
  RentalApi get api => read(apiProvider);
  Json? get user => read(accountProvider).value;
  String money(num cents) {
    final currency = watch(preferencesProvider)['currency'] ?? 'AFN';
    final rates = watch(catalogProvider).value?['currencies'];
    final unit = rates?[currency] == null ? 'AFN' : currency;
    final sum = (cents / (rates?[unit] ?? 1)).round() / 100;
    final amount = (sum % 1 == 0 ? _whole : _fractional).format(sum.abs());
    final signed = unit == 'USD' ? '\$$amount' : '$amount $unit';
    return sum < 0 ? '−$signed' : signed;
  }
}
