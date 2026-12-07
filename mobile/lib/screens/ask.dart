import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../app_state.dart';
import '../data.dart';
import '../demo_ask.dart';
import '../models.dart';
import '../widgets.dart';

class AskScreen extends StatefulWidget {
  const AskScreen({this.initialQuestion, this.requestId = 0, super.key});

  final String? initialQuestion;
  final int requestId;

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  final _api = DaliliApi();
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _isTyping = false;

  @override
  void initState() {
    super.initState();
    _messages.add(_ChatMessage(text: 'assistantWelcome'));
  }

  @override
  void didUpdateWidget(covariant AskScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.requestId != oldWidget.requestId &&
        widget.initialQuestion != null) {
      final question = widget.initialQuestion!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_send(question));
      });
    }
  }

  @override
  void dispose() {
    _api.close();
    _controller.dispose();
    _scrollController.dispose();
    for (final message in _messages) {
      message.dispose();
    }
    super.dispose();
  }

  Future<void> _send([String? suggestion]) async {
    final question = (suggestion ?? _controller.text).trim();
    if (question.isEmpty || _isTyping) return;

    final state = context.read<DaliliAppState>();
    final languageCode = state.languageCode;
    final events = state.demoMode
        ? demoAsk(
            question,
            languageCode,
            short: state.answerShort,
            listDocuments: state.listDocuments,
          )
        : _api.ask(question, languageCode);
    _controller.clear();
    FocusScope.of(context).unfocus();
    final assistantMessage = _ChatMessage(retryQuestion: question)
      ..isStreaming = true;
    setState(() {
      _messages.add(_ChatMessage(question: question));
      _messages.add(assistantMessage);
      _isTyping = true;
    });
    _scrollToEnd();

    var completed = false;
    try {
      await for (final event in events) {
        if (!mounted) return;
        switch (event.type) {
          case 'sources':
            assistantMessage
              ..found = event.found == true
              ..sources = event.sources
              ..procedureId = event.procedureId;
            setState(() {});
            break;
          case 'token':
            final text = event.text;
            if (text != null && text.isNotEmpty) {
              assistantMessage.response.value += text;
            }
            break;
          case 'complete':
            completed = true;
            break;
          case 'error':
            completed = true;
            assistantMessage.errorKey = 'generationFailed';
            break;
        }
      }
    } on DaliliApiException catch (error) {
      assistantMessage.errorKey = error.messageKey;
    } finally {
      if (mounted) {
        if (!completed && assistantMessage.errorKey == null) {
          assistantMessage.errorKey = 'networkError';
        }
        assistantMessage.isStreaming = false;
        setState(() => _isTyping = false);
        _scrollToEnd();
      }
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final showWelcome =
        _messages.length == 1 && _messages.first.text == 'assistantWelcome';

    return SafeArea(
      child: Column(
        children: [
          if (!showWelcome)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 8),
              child: SizedBox(
                width: double.infinity,
                child: ScreenHeading(
                  title: tr(context, 'askTitle'),
                  subtitle: tr(context, 'tagline'),
                ),
              ),
            ),
          Expanded(
            child: showWelcome
                ? _AskWelcome(onSuggestion: _send)
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      16,
                      8,
                      16,
                      12,
                    ),
                    itemCount: _messages.length - 1,
                    itemBuilder: (context, index) {
                      final message = _messages[index + 1];
                      return _MessageBubble(
                        message: message,
                        onRetry: message.retryQuestion == null
                            ? null
                            : () => _send(message.retryQuestion),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: tr(context, 'askHint'),
                      border: _composerBorder,
                      enabledBorder: _composerBorder,
                      focusedBorder: _composerBorder,
                      contentPadding: const EdgeInsetsDirectional.fromSTEB(
                        14,
                        12,
                        8,
                        12,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: tr(context, 'send'),
                  onPressed: _isTyping ? null : _send,
                  icon: const DirectionalIcon(Icons.send_rounded, size: 20),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

final _composerBorder = OutlineInputBorder(
  borderRadius: BorderRadius.circular(24),
  borderSide: BorderSide.none,
);

/// Offers tracking for the procedure a demo answer was about.
class _TrackerSuggestion extends StatelessWidget {
  const _TrackerSuggestion({required this.procedureId});

  final String? procedureId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DaliliAppState>();
    final id = procedureId;
    if (id == null ||
        !state.suggestTracker ||
        !trackedProcedureCatalog.any((procedure) => procedure.id == id)) {
      return const SizedBox.shrink();
    }
    final tracked = state.trackedProcedureIds.contains(id);
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 8),
      child: FilledButton.tonalIcon(
        onPressed: tracked ? null : () => state.setProcedureTracked(id, true),
        icon: Icon(
          tracked ? Icons.check_rounded : Icons.bookmark_border_rounded,
          size: 18,
        ),
        label: Text(tr(context, tracked ? 'inTracker' : 'addToTracker')),
      ),
    );
  }
}

class _AskWelcome extends StatelessWidget {
  const _AskWelcome({required this.onSuggestion});

  final ValueChanged<String> onSuggestion;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadiusDirectional.circular(15),
                  ),
                  child: Icon(
                    Icons.auto_awesome_outlined,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  tr(context, 'askTitle'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  tr(context, 'askDescription'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final suggestion in [
                      (
                        icon: procedures[0].icon,
                        title: tr(context, procedures[0].titleKey),
                      ),
                      (
                        icon: procedures[1].icon,
                        title: tr(context, procedures[1].titleKey),
                      ),
                      (
                        icon: Icons.apartment_rounded,
                        title: tr(context, 'askHousingQuestion'),
                      ),
                      (
                        icon: Icons.flag_outlined,
                        title: tr(context, 'askAppealQuestion'),
                      ),
                    ])
                      SizedBox(
                        width: ((constraints.maxWidth - 50) / 2).clamp(
                          0.0,
                          double.infinity,
                        ),
                        child: OutlinedButton(
                          onPressed: () => onSuggestion(suggestion.title),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(92),
                            padding: const EdgeInsetsDirectional.all(10),
                            side: BorderSide(color: colors.outlineVariant),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                            backgroundColor: colors.surface,
                            foregroundColor: colors.onSurface,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                suggestion.icon,
                                size: 22,
                                color: colors.primary,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                suggestion.title,
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatMessage {
  _ChatMessage({this.question, this.text, this.retryQuestion});

  final String? question;
  final String? text;
  final String? retryQuestion;
  final ValueNotifier<String> response = ValueNotifier('');
  List<SourceRef> sources = const [];
  String? errorKey;
  String? procedureId;
  bool found = false;
  bool isStreaming = false;

  bool get isQuestion => question != null;

  void dispose() => response.dispose();
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, this.onRetry});

  final _ChatMessage message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isQuestion = message.isQuestion;
    final alignment = isQuestion
        ? AlignmentDirectional.centerEnd
        : AlignmentDirectional.centerStart;

    return Align(
      alignment: alignment,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.86,
        ),
        margin: const EdgeInsetsDirectional.only(bottom: 10),
        padding: const EdgeInsetsDirectional.all(14),
        decoration: BoxDecoration(
          color: isQuestion ? colors.primary : colors.surface,
          borderRadius: BorderRadiusDirectional.only(
            topStart: const Radius.circular(20),
            topEnd: const Radius.circular(20),
            bottomStart: Radius.circular(isQuestion ? 20 : 6),
            bottomEnd: Radius.circular(isQuestion ? 6 : 20),
          ),
          border: isQuestion ? null : Border.all(color: colors.outlineVariant),
        ),
        child: isQuestion
            ? Text(message.question!, style: TextStyle(color: colors.onPrimary))
            : _AssistantContent(message: message, onRetry: onRetry),
      ),
    );
  }
}

class _AssistantContent extends StatelessWidget {
  const _AssistantContent({required this.message, this.onRetry});

  final _ChatMessage message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (message.text != null) return Text(tr(context, message.text!));
    if (message.errorKey != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr(context, message.errorKey!)),
          if (message.sources.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              runSpacing: 2,
              children: [
                for (var index = 0; index < message.sources.length; index++)
                  SourceChip(
                    source: message.sources[index],
                    citationIndex: index + 1,
                  ),
              ],
            ),
          ],
          if (onRetry != null)
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(tr(context, 'retry')),
            ),
        ],
      );
    }

    if (!message.found && !message.isStreaming) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(context, 'notFoundTitle'),
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          Text(tr(context, 'notFoundBody')),
          const SizedBox(height: 8),
          Chip(
            avatar: const Icon(Icons.search_off_rounded, size: 18),
            label: Text(tr(context, 'sourceChipEmpty')),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ValueListenableBuilder<String>(
          valueListenable: message.response,
          builder: (context, response, _) {
            if (response.isEmpty && message.isStreaming) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 9),
                  Text(tr(context, 'thinking')),
                ],
              );
            }
            return Text(response);
          },
        ),
        if (message.sources.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 2,
            children: [
              for (var index = 0; index < message.sources.length; index++)
                SourceChip(
                  source: message.sources[index],
                  citationIndex: index + 1,
                ),
            ],
          ),
        ],
        const SizedBox(height: 4),
        if (!message.isStreaming && message.response.value.isNotEmpty) ...[
          const VerificationNote(),
          _TrackerSuggestion(procedureId: message.procedureId),
        ],
      ],
    );
  }
}
