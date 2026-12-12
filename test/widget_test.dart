import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:swipy_app/login_page.dart';

void main() {
  Future<void> pumpLogin(WidgetTester tester) =>
      tester.pumpWidget(const MaterialApp(home: LoginPage()));

  testWidgets('shows the login form by default', (tester) async {
    await pumpLogin(tester);

    expect(find.text('Swipy News'), findsOneWidget);
    expect(find.text('Log In'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('toggles between log in and sign up', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.text('New here? Create Account'));
    await tester.pump();
    expect(find.text('Sign Up'), findsOneWidget);

    await tester.tap(find.text('Already have an account? Log In'));
    await tester.pump();
    expect(find.text('Log In'), findsOneWidget);
  });

  testWidgets('asks for credentials instead of calling Firebase when fields are empty', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.text('Log In'));
    await tester.pump();

    expect(find.text('Please enter your email and password.'), findsOneWidget);
  });
}
