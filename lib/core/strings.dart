import 'package:flutter/material.dart';

import 'translations.dart';

extension Labels on BuildContext {
  String t(String key) {
    final lang = Localizations.localeOf(this).languageCode;
    return lang == 'en' ? key : translations[key]?[lang == 'fa' ? 0 : 1] ?? key;
  }

  bool get dark => Theme.of(this).brightness == Brightness.dark;
  Color get muted => dark ? const Color(0xffafb7cb) : const Color(0xff636d80);
  Color get panel => dark ? const Color(0xff191d27) : const Color(0xfff4f6fa);
  Color get line => dark ? const Color(0xff2a3140) : const Color(0xffe7eaf0);
  Color get ink => dark ? Colors.white : const Color(0xff10131b);
}
