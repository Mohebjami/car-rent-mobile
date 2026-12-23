// Run flutter test test/navigation_preview.dart to refresh the local previews.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadora/core/ui.dart';

import 'navigation_test.dart' show showTabs;

void main() {
  final output = Directory('build/navigation-preview');
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await output.create(recursive: true);
    for (final family in ['Manrope', 'Vazirmatn']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family.ttf'))).load();
    }
  });
  for (final (language, width, tab, dark) in [
    ('en', 390, 0, false),
    ('en', 320, 2, false),
    ('fa', 360, 3, true),
    ('ar', 320, 1, true),
    ('en', 430, 4, false),
    ('en', 360, 3, false),
    ('en', 321, 0, false),
    ('fa', 390, 4, false),
    ('en', 768, 2, true),
  ]) {
    testWidgets('preview $width $language', (tester) async {
      final previous = debugDisableShadows;
      try {
        debugDisableShadows = false;
        await showTabs(
          tester,
          language: language,
          dark: dark,
          width: width.toDouble(),
          scale: width == 320 ? 1.6 : 1,
        );
        await tester.tap(find.byType(NavigationDestination).at(tab));
        await tester.pumpAndSettle();
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).first,
        );
        await tester.runAsync(() async {
          final scene = await boundary.toImage(pixelRatio: 2);
          final picture = ui.PictureRecorder();
          const height = 232;
          Canvas(picture).drawImage(
            scene,
            Offset(0, (height - scene.height).toDouble()),
            Paint(),
          );
          final crop = picture.endRecording();
          final image = await crop.toImage(scene.width, height);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('${output.path}/nojoom-bar-$language-$width.png')
              .writeAsBytes(data!.buffer.asUint8List());
          scene.dispose();
          crop.dispose();
          image.dispose();
        });
      } finally {
        debugDisableShadows = previous;
      }
    });
  }
}
