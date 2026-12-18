import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadora/core/ui.dart';
import 'package:roadora/features/account/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show TestApi;

final content = Uint8List.fromList('%PDF-1.4\n%%EOF'.codeUnits);

class ChatFiles extends FilePicker {
  String? saved;
  int size = content.length;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    expect(allowedExtensions, contains('pdf'));
    return FilePickerResult([
      PlatformFile(name: 'license.pdf', bytes: content, size: size),
    ]);
  }

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    expect(bytes, content);
    return saved = fileName;
  }
}

class ChatApi extends TestApi {
  ChatApi(super.prefs, this.path);
  final String path;
  final messages = <Json>[];
  bool fail = false;

  @override
  Future<Json> get(String path) async =>
      path == this.path ? {'data': messages} : super.get(path);

  @override
  Future<Json> post(String path, [Object? data]) async {
    expect(path, this.path);
    final upload = data as FormData;
    final file = upload.files.single;
    expect(file.key, 'attachment');
    expect(
      await file.value.finalize().expand((part) => part).toList(),
      content,
    );
    if (fail) throw const FormatException('Please try again.');
    messages.add({
      'id': 42,
      'user_id': 5,
      'created_at': DateTime.now().toIso8601String(),
      'body': Map.fromEntries(upload.fields)['body'] ?? '',
      'attachment_name': file.value.filename,
      'attachment_size': file.value.length,
    });
    return get(path);
  }

  @override
  Future<Uint8List> download(String path) async {
    expect(path, '${this.path}/42/attachment');
    return content;
  }
}

void main() {
  for (final path in ['inquiries/1/5/messages', 'bookings/13/messages']) {
    testWidgets('Attach, remove, retry and save a document in $path', (
      tester,
    ) async {
      final files = ChatFiles();
      FilePicker.platform = files;
      SharedPreferences.setMockInitialValues({});
      final api = ChatApi(await SharedPreferences.getInstance(), path);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiProvider.overrideWithValue(api)],
          child: MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Inbox(path),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String tooltip) async {
        await tester.tap(find.byTooltip(tooltip));
        await tester.pumpAndSettle();
      }

      await tap('Attach document');
      expect(find.text('license.pdf'), findsOneWidget);
      await tap('Remove attachment');
      expect(find.text('license.pdf'), findsNothing);
      await tap('Send');
      expect(api.messages, isEmpty);

      await tap('Attach document');
      final caption = path.startsWith('bookings') ? 'My document' : '';
      await tester.enterText(find.byType(TextField), caption);
      api.fail = true;
      await tap('Send');
      expect(find.byTooltip('Remove attachment'), findsOneWidget);
      expect(api.messages, isEmpty);
      expect(find.text('Please try again.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      api.fail = false;
      await tap('Send');
      expect(api.messages.single['body'], caption);
      expect(find.byTooltip('Remove attachment'), findsNothing);
      expect(find.text('license.pdf'), findsOneWidget);
      await tap('Download document');
      expect(files.saved, 'license.pdf');
      await tester.pumpWidget(const SizedBox());
    });
  }
}
