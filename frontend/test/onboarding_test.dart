import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/screens/splash_screen.dart';
import 'package:frontend/theme/app_theme.dart';

void main() {
  Future<void> start(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: child!,
        ),
        home: const SplashScreen(next: Scaffold(body: Text('SIGN IN'))),
      ),
    );
    await tester.pump(SplashScreen.duration);
    await tester.pumpAndSettle();
  }

  testWidgets('a new device sees every page once, then sign-in', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await start(tester, textScale: 1.4);
    for (final button in [
      'Get started',
      'Show me more',
      'Continue',
      'Continue',
    ]) {
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.text("Let's begin"));
    await tester.pumpAndSettle();
    expect(find.text('SIGN IN'), findsOneWidget);

    await start(tester);
    expect(find.text('Get started'), findsNothing);
    expect(find.text('SIGN IN'), findsOneWidget);
  });

  testWidgets('swiping moves on and Skip leaves at once', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await start(tester);
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Show me more'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('SIGN IN'), findsOneWidget);
  });

  testWidgets('someone still signed in goes past the introduction', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'intelliscreen_session':
          '{"token":"t","user":{"id":1,"email":"a@b.co","role":"parent"},'
          '"expires_at":"2999-01-01T00:00:00Z"}',
    });
    await start(tester);
    expect(find.text('SIGN IN'), findsOneWidget);
  });
}
