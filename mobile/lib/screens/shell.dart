import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../strings.dart';
import 'ask.dart';
import 'home.dart';
import 'profile.dart';
import 'sources.dart';
import 'tracker.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _selectedIndex = 0;
  String? _askQuestion;
  int _askRequestId = 0;

  List<Widget> get _screens => <Widget>[
    HomeScreen(
      key: const ValueKey('home-screen'),
      onAsk: (question) => setState(() {
        _selectedIndex = 2;
        _askQuestion = question;
        _askRequestId++;
      }),
      onSources: () => setState(() => _selectedIndex = 1),
    ),
    SourcesScreen(
      key: const ValueKey('sources-screen'),
      onAsk: (question) => setState(() {
        _selectedIndex = 2;
        _askQuestion = question;
        _askRequestId++;
      }),
    ),
    AskScreen(
      key: const ValueKey('ask-screen'),
      initialQuestion: _askQuestion,
      requestId: _askRequestId,
    ),
    const TrackerScreen(key: ValueKey('tracker-screen')),
    const ProfileScreen(key: ValueKey('profile-screen')),
  ];

  @override
  Widget build(BuildContext context) {
    final screens = _screens;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: _selectedIndex, children: screens),
      ),
      bottomNavigationBar: _BottomTabs(
        selectedIndex: _selectedIndex,
        onSelected: (index) => setState(() => _selectedIndex = index),
      ),
    );
  }
}

class _BottomTabs extends StatelessWidget {
  const _BottomTabs({required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _icons = <IconData>[
    Icons.home_outlined,
    Icons.library_books_outlined,
    Icons.chat_bubble_outline_rounded,
    Icons.checklist_rounded,
    Icons.person_outline_rounded,
  ];
  static const _labels = <String>[
    'home',
    'sources',
    'ask',
    'tracker',
    'profile',
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final state = context.watch<DaliliAppState>();
    final languageCode = state.languageCode;
    final trackedCount =
        state.trackedProcedureIds.length + state.trackedHappeningIds.length;
    final hideLabels = MediaQuery.textScalerOf(context).scale(12) >= 18;
    return Material(
      color: colors.surface,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(6, 4, 6, 4),
            child: Row(
              children: List<Widget>.generate(_labels.length, (index) {
                final selected = selectedIndex == index;
                final isAsk = index == 2;
                final label = textFor(languageCode, _labels[index]);
                return Expanded(
                  child: Tooltip(
                    message: label,
                    child: Semantics(
                      label: label,
                      button: true,
                      selected: selected,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => onSelected(index),
                        child: SizedBox(
                          height: 56,
                          child: Stack(
                            alignment: AlignmentDirectional.center,
                            children: [
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (isAsk)
                                    Container(
                                      width: 44,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        color: colors.primary,
                                        borderRadius: BorderRadius.circular(15),
                                      ),
                                      child: Icon(
                                        _icons[index],
                                        color: colors.onPrimary,
                                        size: 19,
                                      ),
                                    )
                                  else
                                    Icon(
                                      _icons[index],
                                      color: selected
                                          ? colors.primary
                                          : colors.onSurfaceVariant,
                                      size: 20,
                                    ),
                                  if (!hideLabels) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: selected || isAsk
                                                ? colors.primary
                                                : colors.onSurfaceVariant,
                                            fontWeight: selected
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                    ),
                                  ],
                                ],
                              ),
                              if (index == 3 && trackedCount > 0)
                                PositionedDirectional(
                                  top: 0,
                                  end: 15,
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minWidth: 16,
                                      minHeight: 16,
                                    ),
                                    padding:
                                        const EdgeInsetsDirectional.symmetric(
                                          horizontal: 4,
                                        ),
                                    decoration: BoxDecoration(
                                      color: colors.error,
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '$trackedCount',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: colors.onError,
                                            fontSize: 10,
                                          ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
