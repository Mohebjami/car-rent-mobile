import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'translations.dart';

extension Labels on BuildContext {
  String t(String key) {
    final lang = Localizations.localeOf(this).languageCode;
    return lang == 'en' ? key : translations[key]?[lang == 'fa' ? 0 : 1] ?? key;
  }

  bool get dark => Theme.of(this).brightness == Brightness.dark;
  Color get muted => dark ? AppColors.darkMuted : AppColors.mutedColor;
  Color get panel => dark ? AppColors.darkPanel : AppColors.panelColor;
  Color get line => dark ? AppColors.darkLine : AppColors.lineColor;
  Color get ink => dark ? AppColors.darkText : AppColors.textColor;
}
