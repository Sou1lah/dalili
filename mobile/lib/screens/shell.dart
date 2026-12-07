import 'dart:ui' show ImageFilter;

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
  static const _askTab = 2;

  int _selectedIndex = 0;
  String? _askQuestion;
  int _askRequestId = 0;

  void _go(int index) => setState(() => _selectedIndex = index);

  void _ask(String question) => setState(() {
    _selectedIndex = _askTab;
    _askQuestion = question;
    _askRequestId++;
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Content scrolls under the floating tab bar.
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _selectedIndex,
          children: [
            HomeScreen(
              key: const ValueKey('home-screen'),
              onAsk: _ask,
              onSources: () => _go(1),
              onTracker: () => _go(3),
            ),
            SourcesScreen(
              key: const ValueKey('sources-screen'),
              onAsk: _ask,
              onTracker: () => _go(3),
              onProfile: () => _go(4),
            ),
            AskScreen(
              key: const ValueKey('ask-screen'),
              initialQuestion: _askQuestion,
              requestId: _askRequestId,
            ),
            TrackerScreen(key: const ValueKey('tracker-screen'), onAsk: _ask),
            const ProfileScreen(key: ValueKey('profile-screen')),
          ],
        ),
      ),
      bottomNavigationBar: _BottomTabs(
        selectedIndex: _selectedIndex,
        onSelected: _go,
      ),
    );
  }
}

class _BottomTabs extends StatelessWidget {
  const _BottomTabs({required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _height = 66.0;
  static const _icons = <IconData>[
    Icons.home_outlined,
    Icons.explore_outlined,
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final state = context.watch<DaliliAppState>();
    final languageCode = state.languageCode;
    final trackedCount =
        state.trackedProcedureIds.length + state.trackedHappeningIds.length;
    final hideLabels = MediaQuery.textScalerOf(context).scale(11) >= 17;
    final slide = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 280);
    final radius = BorderRadius.circular(_height / 2);

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.18),
                blurRadius: 28,
                offset: const Offset(0, 12),
                spreadRadius: -10,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            // The only blur in the app: fixed chrome, never scrolling content.
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Container(
                height: _height,
                decoration: BoxDecoration(
                  borderRadius: radius,
                  color: isDark
                      ? const Color(0xFF14202A).withValues(alpha: 0.72)
                      : Colors.white.withValues(alpha: 0.8),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: AnimatedOpacity(
                            opacity: selectedIndex == 2 ? 0 : 1,
                            duration: slide,
                            child: AnimatedSlide(
                              offset: Offset(
                                (isRtl ? -1 : 1) * selectedIndex / 5,
                                0,
                              ),
                              duration: slide,
                              curve: Curves.easeOutCubic,
                              child: FractionallySizedBox(
                                widthFactor: 1 / 5,
                                alignment: AlignmentDirectional.centerStart,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: colors.primary.withValues(
                                      alpha: 0.14,
                                    ),
                                    borderRadius: BorderRadius.circular(27),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          children: [
                            for (var index = 0; index < 5; index++)
                              Expanded(
                                child: _Tab(
                                  icon: _icons[index],
                                  label: textFor(languageCode, _labels[index]),
                                  selected: selectedIndex == index,
                                  isAsk: index == 2,
                                  showLabel: !hideLabels,
                                  badge: index == 3 ? trackedCount : 0,
                                  onTap: () => onSelected(index),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.isAsk,
    required this.showLabel,
    required this.badge,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool isAsk;
  final bool showLabel;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tone = selected ? colors.primary : colors.onSurfaceVariant;
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        button: true,
        selected: selected,
        excludeSemantics: true,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: SizedBox(
            height: double.infinity,
            child: isAsk
                ? Center(
                    child: Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color.lerp(colors.primary, Colors.white, 0.24)!,
                            colors.primary,
                          ],
                        ),
                        border: selected
                            ? Border.all(
                                color: Colors.white.withValues(alpha: 0.7),
                                width: 2,
                              )
                            : null,
                      ),
                      child: Icon(icon, color: colors.onPrimary, size: 24),
                    ),
                  )
                : Stack(
                    alignment: Alignment.center,
                    children: [
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(icon, color: tone, size: 23),
                          if (showLabel) ...[
                            const SizedBox(height: 3),
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: tone,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (badge > 0)
                        PositionedDirectional(
                          top: 8,
                          end: 12,
                          child: Container(
                            constraints: const BoxConstraints(
                              minWidth: 17,
                              minHeight: 17,
                            ),
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 4,
                            ),
                            decoration: BoxDecoration(
                              color: colors.error,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '$badge',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onError,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
