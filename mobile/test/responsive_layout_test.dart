import 'package:dalili_app/app_state.dart';
import 'package:dalili_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show NavigationBar, NavigationRail, Size;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _visitAllTabs(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final state = await DaliliAppState.restore();
  await state.setLanguage('en');
  await tester.pumpWidget(
    ChangeNotifierProvider.value(value: state, child: const DaliliApp()),
  );
  await tester.pumpAndSettle();
  for (final tab in ['Discover', 'Ask', 'Tracker', 'Profile', 'Home']) {
    await tester.tap(find.text(tab).last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '$tab at $size');
  }
}

void main() {
  testWidgets('Small phone uses a bottom bar and lays out every tab', (tester) async {
    await _visitAllTabs(tester, const Size(320, 640));
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('Tablet uses a navigation rail and lays out every tab', (tester) async {
    await _visitAllTabs(tester, const Size(1024, 768));
    expect(find.byType(NavigationRail), findsOneWidget);
  });
}
