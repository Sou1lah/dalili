import 'package:dalili_app/app_state.dart';
import 'package:dalili_app/models.dart';
import 'package:dalili_app/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Sources inside a coloured answer bubble expand without errors', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = await DaliliAppState.restore();
    await state.setLanguage('en');
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(
          home: Scaffold(
            body: DecoratedBox(
              decoration: const BoxDecoration(color: Colors.white),
              child: SourceList(
                sources: const [
                  SourceRef(file: 'Order 362', page: 2, articleRef: '7'),
                  SourceRef(file: 'Notice', page: 1, trusted: false),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Sources (2)'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Order 362'), findsOneWidget);
    expect(find.textContaining('Art. 7'), findsOneWidget);
    state.dispose();
  });
}
