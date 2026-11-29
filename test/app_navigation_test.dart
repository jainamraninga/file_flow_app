// ignore_for_file: deprecated_member_use
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fileflow/app.dart';
import 'package:fileflow/features/tools/tools_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    sqflite.databaseFactory = databaseFactoryFfi;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            channel, (_) async => Directory.systemTemp.path);
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpSettled(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
  }

  testWidgets('primary destinations navigate and tool search filters', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: FileFlowApp()));
    await pumpSettled(tester);

    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await pumpSettled(tester);
    expect(find.text('Tools'), findsWidgets);
    expect(find.text('Image to PDF'), findsWidgets);

    await tester.enterText(find.byType(TextField).last, 'merge');
    await pumpSettled(tester);
    expect(find.text('Merge PDF'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ToolsScreen),
        matching: find.text('Image to PDF'),
      ),
      findsNothing,
    );

    await tester.tap(find.byIcon(Icons.folder_outlined));
    await pumpSettled(tester);
    expect(find.text('No documents yet'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.history));
    await pumpSettled(tester);
    expect(find.text('History'), findsWidgets);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await pumpSettled(tester);
    expect(find.text('Appearance'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.home_outlined));
    await pumpSettled(tester);
    expect(find.text('FileFlow'), findsOneWidget);
  });

  testWidgets('theme choice is persisted and restored', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: FileFlowApp()));
    await pumpSettled(tester);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await pumpSettled(tester);
    await tester.tap(find.text('Dark'));
    await pumpSettled(tester);

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('theme_mode'), 'dark');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const ProviderScope(child: FileFlowApp()));
    await pumpSettled(tester);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
  });
}
