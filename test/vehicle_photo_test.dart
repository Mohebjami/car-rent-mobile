import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:roadora/core/ui.dart';
import 'package:roadora/features/fleet/domain.dart';
import 'package:roadora/features/owner/vehicle_photo.dart';
import 'package:roadora/main.dart' show rentalTheme;

Future<ui.Image> splitImage() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawColor(Colors.red, BlendMode.src)
    ..drawRect(
      const Rect.fromLTWH(194, 0, 194, 200),
      Paint()..color = Colors.blue,
    );
  final picture = recorder.endRecording();
  final image = await picture.toImage(388, 200);
  picture.dispose();
  return image;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Crop fills the selected frame and stays inside portrait and landscape photos', () {
    for (final size in [const Size(400, 1200), const Size(2000, 400)]) {
      for (final ratio in [carCoverRatio, carGalleryRatio]) {
        final left = photoWindow(size, ratio, 1, const Offset(-500, -500));
        final right = photoWindow(size, ratio, 4, const Offset(5000, 5000));
        expect(left.topLeft, Offset.zero);
        expect(right.bottomRight, Offset(size.width, size.height));
        expect(left.size.aspectRatio, closeTo(ratio, .001));
        expect(right.width, closeTo(left.width / 4, .001));
      }
    }
  });

  test(
    'The uploaded photo contains only the selected region at cover size',
    () async {
      final image = await splitImage();
      final window = photoWindow(
        const Size(388, 200),
        carCoverRatio,
        2,
        const Offset(500, 100),
      );
      final bytes = await renderPhoto(image, window);
      image.dispose();
      final original = Uint8List.fromList([1, 2, 3]);
      final photo = VehiclePhoto(
        XFile.fromData(original, name: 'car.jpg'),
        original,
        edit: (bytes: bytes, window: window, zoom: 2, ratio: carCoverRatio),
      );
      final file = photo.upload();
      expect(file.filename, 'vehicle.png');
      final payload = await file.finalize().expand((chunk) => chunk).toList();
      expect(payload, bytes);
      final result = await decodeImageFromList(Uint8List.fromList(payload));
      expect(result.width, 194);
      expect(result.height, 100);
      final rgba = await result.toByteData();
      expect(rgba!.getUint8(2), greaterThan(rgba.getUint8(0)));
      result.dispose();
      expect(photo.original, original);
    },
  );

  testWidgets(
    'Vehicle photo can be reframed, reset and restored without losing the original',
    (tester) async {
      tester.view.physicalSize = const Size(340, 650);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final bytes = (await tester.runAsync(() async {
        final image = await splitImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return data!.buffer.asUint8List();
      }))!;
      var photo = VehiclePhoto(
        XFile.fromData(bytes, path: 'car.png', name: 'car.png'),
        bytes,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: rentalTheme(false, 'en'),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => VehiclePhotoTile(
                photo: photo,
                cover: true,
                onRemove: () {},
                onCover: () {},
                onChanged: (value) => update(() => photo = value),
              ),
            ),
          ),
        ),
      );
      Future<void> waitFor(Finder finder) async {
        for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();
        expect(finder, findsOneWidget);
      }

      await tester.tap(find.text('Adjust photo'));
      await waitFor(find.byType(Slider));
      await tester.tap(find.text('Gallery'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Slider));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(find.byType(Slider)).value, greaterThan(1));
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(find.byType(Slider)).value, 1);
      await tester.drag(
        find.byKey(const ValueKey('photo-frame')),
        const Offset(-55, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      for (var i = 0; i < 40 && photo.edit == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(photo.edit?.ratio, carGalleryRatio);
      expect(photo.edit!.window.left, greaterThan(39));
      await tester.tap(find.text('Adjust photo'));
      await waitFor(find.text('Use original'));
      await tester.tap(find.text('Use original'));
      await tester.pumpAndSettle();
      expect(photo.preview, bytes);
      expect(photo.upload().filename, 'car.png');
    },
  );
}
