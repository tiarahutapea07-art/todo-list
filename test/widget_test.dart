// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/providers/auth_provider.dart';
import 'package:flutter_application_1/task_provider.dart';

void main() {
  testWidgets('App builds without errors', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    // Build our app and trigger a frame.
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => TaskProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
        ],
        child: const TaskFlowApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Verify that the login page is displayed
    expect(find.text('TaskFlow'), findsOneWidget);
  });
}
