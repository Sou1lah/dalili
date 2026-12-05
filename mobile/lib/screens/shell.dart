import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../strings.dart';
import 'ask.dart';
import 'home.dart';
import 'profile.dart';
import 'sources.dart';
import 'tracker.dart';

/// Widths from the Material 3 window size classes.
const _railBreakpoint = 720.0;
const _maxContentWidth = 760.0;

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _selectedIndex = 0;
  String? _askQuestion;
  int _askRequestId = 0;

  void _openAsk(String question) => setState(() {
    _selectedIndex = 2;
    _askQuestion = question;
    _askRequestId++;
  });

  void _select(int index) => setState(() => _selectedIndex = index);

  static const _destinations = <(IconData, IconData, String)>[
    (Icons.home_outlined, Icons.home_rounded, 'home'),
    (Icons.explore_outlined, Icons.explore_rounded, 'sources'),
    (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'ask'),
    (Icons.checklist_rounded, Icons.checklist_rounded, 'tracker'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'profile'),
  ];

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DaliliAppState>();
    final trackedCount =
        state.trackedProcedureIds.length + state.trackedHappeningIds.length;

    Widget icon(int index, {required bool selected}) {
      final (outlined, filled, _) = _destinations[index];
      final glyph = Icon(selected ? filled : outlined);
      if (index != 3 || trackedCount == 0) return glyph;
      return Badge.count(count: trackedCount, child: glyph);
    }

    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxContentWidth),
        child: IndexedStack(
          index: _selectedIndex,
          children: [
            HomeScreen(
              key: const ValueKey('home-screen'),
              onAsk: _openAsk,
              onSources: () => _select(1),
              onTracker: () => _select(3),
            ),
            SourcesScreen(key: const ValueKey('sources-screen'), onAsk: _openAsk),
            AskScreen(
              key: const ValueKey('ask-screen'),
              initialQuestion: _askQuestion,
              requestId: _askRequestId,
            ),
            const TrackerScreen(key: ValueKey('tracker-screen')),
            const ProfileScreen(key: ValueKey('profile-screen')),
          ],
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= _railBreakpoint) {
          return Scaffold(
            body: SafeArea(
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: _select,
                    labelType: NavigationRailLabelType.all,
                    backgroundColor: Colors.transparent,
                    groupAlignment: -0.85,
                    destinations: [
                      for (var i = 0; i < _destinations.length; i++)
                        NavigationRailDestination(
                          icon: icon(i, selected: false),
                          selectedIcon: icon(i, selected: true),
                          label: Text(textFor(state.languageCode, _destinations[i].$3)),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: content),
                ],
              ),
            ),
          );
        }
        final largeText = MediaQuery.textScalerOf(context).scale(12) >= 18;
        return Scaffold(
          body: SafeArea(bottom: false, child: content),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: _select,
            height: 68,
            labelBehavior: largeText
                ? NavigationDestinationLabelBehavior.onlyShowSelected
                : NavigationDestinationLabelBehavior.alwaysShow,
            destinations: [
              for (var i = 0; i < _destinations.length; i++)
                NavigationDestination(
                  icon: icon(i, selected: false),
                  selectedIcon: icon(i, selected: true),
                  label: textFor(state.languageCode, _destinations[i].$3),
                ),
            ],
          ),
        );
      },
    );
  }
}
