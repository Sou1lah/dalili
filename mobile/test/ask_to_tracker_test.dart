import 'package:dalili_app/app_state.dart';
import 'package:dalili_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Switching from Ask to Tracker renders the tracker', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = await DaliliAppState.restore();
    await state.setLanguage('en');
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const DaliliApp()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ask').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tracker').last);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Your progress: 50%'), findsOneWidget);
    state.dispose();
  });
}
