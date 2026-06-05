// Settings page widget specs (SP-10 light widget coverage).
//
// Confirms the Backup section is FUNCTIONAL (tiles enabled, not the SP-07
// placeholder) and that Import shows the destructive confirm dialog before
// touching data. The file picker is faked by swapping FilePickerPlatform.instance
// (no real channel); the BackupService is MOCKED (registerMockDi) so no real
// Drift runs inside testWidgets (which would hang under FakeAsync).
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
// The platform interface is only exposed under src/; importing it lets the
// test swap FilePickerPlatform.instance with a fake (no real channel).
// ignore: implementation_imports
import 'package:file_picker/src/platform/file_picker_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/app/app.dart';
import 'package:read_log/app/router.dart';

import '../../../helpers/mock_di.dart';
import '../../../helpers/mocks.dart';

/// A fake [FilePickerPlatform] that returns a single in-memory file. `extends`
/// (not `implements`) so it passes the platform-interface token check.
class _FakeFilePicker extends FilePickerPlatform {
  _FakeFilePicker(this._result);

  FilePickerResult? _result;

  /// Set to null to simulate the user cancelling the picker.
  set result(FilePickerResult? value) => _result = value;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
    bool cancelUploadOnWindowBlur = true,
  }) async =>
      _result;
}

void main() {
  late MockDi di;
  late _FakeFilePicker fakePicker;
  late FilePickerPlatform originalPicker;

  // The backup is now a binary `.zip`; the picker hands the raw bytes through.
  final zipBytes = Uint8List.fromList(const [0x50, 0x4b, 0x03, 0x04, 1, 2, 3]);

  FilePickerResult fileWith(Uint8List bytes) => FilePickerResult([
        PlatformFile(
          name: 'readlog-backup.zip',
          size: bytes.length,
          bytes: bytes,
        ),
      ]);

  setUpAll(registerCommonFallbacks);

  setUp(() {
    di = registerMockDi();
    originalPicker = FilePickerPlatform.instance;
    fakePicker = _FakeFilePicker(fileWith(zipBytes));
    FilePickerPlatform.instance = fakePicker;
  });

  tearDown(() async {
    FilePickerPlatform.instance = originalPicker;
    await di.dispose();
  });

  Future<void> pumpSettings(WidgetTester tester) async {
    final router = buildRouter(initialLocation: Routes.settings);
    await tester.pumpWidget(ReadLogApp(router: router));
    await tester.pumpAndSettle();
  }

  testWidgets('Backup tiles are ENABLED (not the placeholder)', (tester) async {
    await pumpSettings(tester);

    final exportTile = tester.widget<ListTile>(
      find.byKey(const Key('settings_export_tile')),
    );
    final importTile = tester.widget<ListTile>(
      find.byKey(const Key('settings_import_tile')),
    );
    expect(exportTile.enabled, isTrue);
    expect(importTile.enabled, isTrue);
    expect(exportTile.onTap, isNotNull);
    expect(importTile.onTap, isNotNull);
  });

  testWidgets('Export tile invokes the service share path', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('settings_export_tile')));
    await tester.pumpAndSettle();

    verify(() => di.backupService.shareBackup()).called(1);
  });

  testWidgets('Import shows the destructive confirm dialog', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('settings_import_tile')));
    await tester.pumpAndSettle();

    // confirmDestructive dialog with the replace warning + Replace action.
    expect(find.text('Replace all data?'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Replace'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
    // Nothing imported yet — only the dialog is up.
    verifyNever(() => di.backupService.importFromBytes(any()));
  });

  testWidgets('Cancelling the confirm dialog does NOT import', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('settings_import_tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    verifyNever(() => di.backupService.importFromBytes(any()));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Confirming import calls importFromBytes with the zip + success',
      (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('settings_import_tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Replace'));
    await tester.pumpAndSettle();

    // The picked file's raw zip bytes are handed to the service…
    verify(() => di.backupService.importFromBytes(zipBytes)).called(1);
    // …and the success message is shown.
    expect(find.text('Your data was restored.'), findsOneWidget);
  });

  testWidgets('A failed import surfaces a friendly error snackbar',
      (tester) async {
    when(() => di.backupService.importFromBytes(any()))
        .thenThrow(const FormatException('bad'));
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('settings_import_tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Replace'));
    await tester.pumpAndSettle();

    expect(
      find.text('That file is not a valid ReadLog backup.'),
      findsOneWidget,
    );
  });

  testWidgets('Cancelling the file picker is a no-op (no dialog)',
      (tester) async {
    fakePicker.result = null; // user dismissed the picker
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('settings_import_tile')));
    await tester.pumpAndSettle();

    expect(find.text('Replace all data?'), findsNothing);
    verifyNever(() => di.backupService.importFromBytes(any()));
  });
}
