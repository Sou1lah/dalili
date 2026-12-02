import 'package:dalili_app/app_state.dart';
import 'package:dalili_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scrollable, ThemeMode;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Profile navigation displays the profile screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = await DaliliAppState.restore();
    await state.setLanguage('en');
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const DaliliApp()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sample Student'), findsNothing);

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();

    expect(find.text('Sample Student'), findsOneWidget);
    expect(find.text('Your progress: 0%'), findsNothing);

    await tester.tap(find.text('Tracker').last);
    await tester.pumpAndSettle();
    expect(find.text('Your progress: 50%'), findsOneWidget);

    await tester.tap(find.text('Ask').last);
    await tester.pumpAndSettle();
    expect(find.text('Your progress: 50%'), findsNothing);
    expect(
      find.text(
        'Ask about procedures, documents and deadlines. Answers come only from official PDFs.',
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.text('School certificate')).dy,
      tester.getTopLeft(find.text('Grade transcript')).dy,
    );

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    expect(find.text('Sample Student'), findsOneWidget);
    state.dispose();
  });

  testWidgets('Changing locale and appearance keeps tab navigation stable', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = await DaliliAppState.restore();
    await state.setLanguage('en');
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const DaliliApp()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Français'));
    await tester.pumpAndSettle();
    expect(find.text('Profil').first, findsOneWidget);

    await tester.tap(find.text('Suivi').last);
    await tester.pumpAndSettle();
    expect(find.text('Votre progression: 50%'), findsOneWidget);

    await tester.tap(find.text('Profil').last);
    await tester.pumpAndSettle();
    await state.setThemeMode(ThemeMode.dark);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Découvrir').last);
    await tester.pumpAndSettle();
    expect(find.text('Découvrir').first, findsOneWidget);
    state.dispose();
  });

  testWidgets('Discover actions can add an item to the tracker', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = await DaliliAppState.restore();
    await state.setLanguage('en');
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const DaliliApp()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Discover').last);
    await tester.pumpAndSettle();
    expect(find.text('Club OSCA hackathon'), findsOneWidget);

    await tester.tap(find.text('Add to tracker').first);
    await tester.pumpAndSettle();
    expect(state.trackedHappeningIds, contains('hackathon'));

    await tester.tap(find.text('Tracker').last);
    await tester.pumpAndSettle();
    expect(find.text('Procedures'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Club OSCA hackathon'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Club OSCA hackathon'), findsOneWidget);
    state.dispose();
  });

  testWidgets('Profile document actions explain unavailable file selection', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = await DaliliAppState.restore();
    await state.setLanguage('en');
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const DaliliApp()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('View all documents'));
    await tester.tap(find.text('View all documents'));
    await tester.pumpAndSettle();
    expect(find.text('Birth certificate'), findsOneWidget);
    expect(find.text('ID photos'), findsOneWidget);

    await tester.ensureVisible(find.text('Upload').first);
    await tester.tap(find.text('Upload').first);
    await tester.pumpAndSettle();
    expect(
      find.text('File selection is not available in this version.'),
      findsOneWidget,
    );
    state.dispose();
  });
}
