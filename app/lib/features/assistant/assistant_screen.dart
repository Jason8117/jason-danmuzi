import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/chat/chat_delete_dialog.dart';
import '../../core/chat/conversation_store.dart';
import '../../core/clock.dart';
import '../../core/config/app_settings.dart';
import '../../shell/chat_cards.dart';
import '../../shell/navigation.dart';
import '../../shell/request_intake.dart';
import '../../shell/routine_feed.dart';
import '../../shell/server_info.dart';
import 'assistant_controller.dart';
import 'chat_thread.dart';
import 'conversation.dart';
import 'mic_consent_sheet.dart';
import 'profile_card.dart';
import 'request_box.dart';
import 'speech/speech_recognizer.dart';

/// SCR-A01, `/assistant` outside the tab shell: always immersive dark (REQ-001). Voice mode listens through
/// the speech port; text mode holds today's request box (REQ-008). Everything it opens is one of its child
/// routes (REQ-009). SPEC-CHAT-001: once the conversation has a line, the screen is the conversation — the
/// history, the pending card above the input, and the input row; requests stay in it.
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key, this.textMode = false, this.fill});

  /// `/assistant?mode=text`.
  final bool textMode;

  /// A request start for the input ("{이름}에 ", from today's recent places); opens in text mode.
  final String? fill;

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen>
    with WidgetsBindingObserver {
  final _input = TextEditingController();
  late final AssistantController _controller;
  bool _sending = false;

  /// The pending card on screen (commands, pauses, candidates).
  ChatCardHandle? _handle;

  /// The candidate list generation when the user started typing or listening (design.md §4.2).
  int? _seenGeneration;

  /// Assistant lines, summaries and pending cards already announced (REQ-022).
  final _announcedEntries = <String>{};
  String? _announcedPending;

  bool get _canSend => !_sending && _input.text.trim().length >= 2;

  static const _interpretingText = '부탁을 살펴보고 있어요. 끝나면 다시 말씀해 주세요';

  ConversationController get _chat => ref.read(conversationProvider.notifier);

  /// REQ-011: typing or listening keeps a countdown from starting.
  bool _inputBusy() =>
      _input.text.isNotEmpty ||
      _controller.value.phase == AssistantPhase.listening;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AssistantController(
      recognizer: ref.read(speechRecognizerProvider),
      memory: ref.read(assistantMemoryProvider),
      onFinal: _submit,
      needsSpeechServiceNotice: _needsSpeechServiceNotice,
      acknowledgeSpeechServiceNotice: _acknowledgeSpeechServiceNotice,
    )..addListener(_onState);
    if (widget.fill case final fill?) _fill(fill);
    final chat = ref.read(conversationProvider);
    _announcedEntries.addAll(chat.entries.map((e) => e.id));
    _announcedPending = chat.pending?.id;
    ref.listenManual(conversationProvider, (_, next) => _announceChat(next));
    // SPEC-CHAT-004 REQ-002 / REQ-008: opening the assistant purges what is past the retention. After the
    // frame, because providers may not change while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _chat.load();
    });
    // REQ-002: reopened on a conversation, the assistant waits for the microphone button.
    _controller.start(
      textMode: widget.textMode || widget.fill != null || !chat.isEmpty,
    );
  }

  /// REQ-022: each new assistant line and summary once, and each new pending card's header once.
  void _announceChat(ConversationState state) {
    if (!mounted) return;
    void say(String message) => SemanticsService.sendAnnouncement(
      View.of(context),
      message,
      TextDirection.ltr,
      assertiveness: Assertiveness.polite,
    );
    for (final entry in state.entries) {
      if (!_announcedEntries.add(entry.id)) continue;
      switch (entry) {
        case AssistantSaid(:final text):
          say(text);
        case Summary(:final text):
          say(text);
        default:
          break;
      }
    }
    final pending = state.pending;
    if (pending != null && pending.id != _announcedPending) {
      if (pendingHeader(pending) case final header?) say(header);
    }
    _announcedPending = pending?.id;
  }

  // OD-2 deviation (owner decision 2026-11-28): on Android the plugin may use the network recognizer
  // without telling the app, so the speech-service sentence is shown once, up front.
  bool _needsSpeechServiceNotice() =>
      defaultTargetPlatform == TargetPlatform.android &&
      !(ref
              .read(sharedPreferencesProvider)
              .getBool(androidSpeechServiceNoticeKey) ??
          false);

  void _acknowledgeSpeechServiceNotice() => ref
      .read(sharedPreferencesProvider)
      .setBool(androidSpeechServiceNoticeKey, true);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _input.dispose();
    super.dispose();
  }

  /// REQ-007: the background (`paused`, `hidden`) ends dictation; `inactive` (the OS permission dialog) does not.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _controller.cancel();
    }
  }

  AssistantPhase? _phase;
  String _announced = const AssistantState(AssistantPhase.idle).statusLabel;

  void _onState() {
    final next = _controller.value;
    _announce(next);
    final entering = next.isText && _phase != AssistantPhase.text;
    _phase = next.phase;
    if (entering && next.words.isNotEmpty) _fill(next.words);
    setState(() {});
  }

  /// REQ-002 / REQ-014: one polite announcement per change of the status chip, never for partial words; the
  /// final sentence is read with the change to processing.
  void _announce(AssistantState state) {
    if (state.isText || state.statusLabel == _announced) return;
    _announced = state.statusLabel;
    final message = state.phase == AssistantPhase.processing
        ? '${state.statusLabel}. ${state.words}'
        : state.statusLabel;
    SemanticsService.sendAnnouncement(
      View.of(context),
      message,
      TextDirection.ltr,
    );
  }

  /// Replaces the input and puts the cursor at the end, so the user can keep typing.
  void _fill(String text) => setState(() {
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  });

  void _clearInput() {
    _input.clear();
    _seenGeneration = null;
  }

  /// After a sentence was handled: a spoken one returns to text mode with an empty input (REQ-004); [restore]
  /// puts the sentence back (intake failed, the reminder sheet closed, a call was being placed) unless the user typed something new.
  void _finish({required bool spoken, String? restore}) {
    if (!mounted) return;
    if (spoken) _controller.keepAsText('');
    // Never overwrite what the user typed while the sentence was handled.
    if (restore != null && _input.text.trim().isEmpty) _fill(restore);
  }

  // @MX:ANCHOR: [AUTO] One path for spoken and typed sentences: commands for the pending card, then the
  // reminder sheet, the name form, intake and its branches.
  // @MX:REASON: SPEC-CHAT-001 REQ-004 .. REQ-006, REQ-016 — the reminder branch stays first, commands never
  // reach intake, and a sentence sent while a call is being placed changes nothing.
  // @MX:SPEC: SPEC-INTAKE-001 REQ-017, SPEC-CHAT-001 REQ-004
  Future<void> _submit(String text) async {
    final spoken = !_controller.value.isText;
    final chat = _chat;
    final state = ref.read(conversationProvider);
    final seen = _seenGeneration;
    chat.said(text, spoken: spoken);
    // REQ-004 / REQ-010: while a request is interpreted, a second sentence (a dictation that ends now)
    // changes nothing; it goes back into the input, as while a call is being placed. What the user typed
    // meanwhile stays (_finish restores only into an empty input).
    if (_sending) {
      chat.say(_interpretingText);
      _finish(spoken: spoken, restore: text);
      return;
    }
    _clearInput();
    final pending = state.pending;
    final handle = _handle;
    // REQ-019: anything sent keeps a place card from picking by itself.
    handle?.userActed();
    final command = chatCommandFor(
      text,
      pending == null
          ? null
          : ChatPrompt(
              kind: pending.promptKind,
              sending: state.sending,
              candidates: handle?.candidates,
              generation: handle?.generation ?? 0,
              seenGeneration: seen,
            ),
    );
    switch (command) {
      case ChatAsk(:final reason, text: final answer):
        chat.say(answer);
        _finish(
          spoken: spoken,
          restore: reason == ChatAskReason.sending ? text : null,
        );
        return;
      case NotACommand():
        break;
      default:
        if (handle?.apply(command) case final answer?) chat.say(answer);
        _finish(spoken: spoken);
        return;
    }
    // A new request: the waiting card closes; a countdown stops without calling (OD-4).
    chat.moveOn();
    // SPEC-ROUTINE-001 REQ-017 (OD-3): a reminder request opens the routine sheet; nothing goes to the server.
    if (reminderDraftFor(text) case final draft?) {
      chat.say('반복 알림 설정 창을 열었어요');
      _finish(spoken: spoken);
      await showRoutineSheet(context, draft: draft);
      if (mounted) _fill(text);
      return;
    }
    if (!ref.read(settingsProvider).hasProfile) {
      // REQ-005: the name form instead of settings; intake waits for [저장하고 계속].
      chat.show((id, at) => ProfilePrompt(id: id, createdAt: at, text: text));
      _finish(spoken: spoken);
      return;
    }
    await _intake(text, spoken: spoken);
  }

  /// Intake and the branch (REQ-006).
  Future<void> _intake(String text, {required bool spoken}) async {
    final chat = _chat;
    setState(() => _sending = true);
    chat.working();
    final outcome = await requestIntakeResult(ref, text);
    final result = outcome.result;
    // SPEC-AUTOPILOT-001 REQ-004: only a heuristic draft depends on the server kind, so only then wait
    // (at most 2 s) for `/v1/config`; unknown reads as "not a practice server".
    final auto =
        mounted &&
        result != null &&
        ref.read(settingsProvider).callStartMode == CallStartMode.auto;
    final server = auto && result.draft.source == IntakeSource.heuristic
        ? await serverInfoWithin(ref, const Duration(seconds: 2))
        : null;
    chat.doneWorking();
    // Closed meanwhile: nothing opens, so no countdown starts unseen.
    if (!mounted) return;
    setState(() => _sending = false);
    if (result == null) {
      chat.say(outcome.error ?? describeError(Exception()));
      _finish(spoken: spoken, restore: text);
      return;
    }
    _finish(spoken: spoken);
    if (auto && autoDialReady(result, server)) {
      chat.show(
        (id, at) => CountdownPrompt(
          id: id,
          createdAt: at,
          start: AutoDialStart(
            draft: result.draft,
            origin: AutoDialOrigin.intake,
          ),
        ),
      );
      return;
    }
    // SPEC-PLACE-001 REQ-009: no number and not blocked → choose a place first.
    if (placeSearchStartFor(text, result) case final start?) {
      chat.show(
        (id, at) => PlacesPrompt(
          id: id,
          createdAt: at,
          start: start,
          autoPick:
              ref.read(settingsProvider).callStartMode == CallStartMode.auto,
        ),
      );
    } else {
      chat.show(
        (id, at) => ConfirmPrompt(id: id, createdAt: at, draft: result.draft),
      );
    }
  }

  void _sendTyped() {
    final text = _input.text.trim();
    if (_canSend) _submit(text);
  }

  /// The conversation's input changed: a countdown pauses and a place card keeps its list (REQ-011, REQ-019).
  void _inputChanged() {
    _handle?.pause();
    _handle?.userActed();
    if (_input.text.isNotEmpty) _seenGeneration ??= _handle?.generation;
    if (_input.text.isEmpty) _seenGeneration = null;
    setState(() {});
  }

  /// The conversation's microphone: listening pauses a countdown first (REQ-011).
  Future<void> _mic() async {
    final phase = _controller.value.phase;
    if (phase == AssistantPhase.listening) {
      await _controller.finishSpeaking();
      return;
    }
    // Listening alone does not count as acting on a place list (REQ-019 lists typing and commands): a
    // countdown it opens starts paused instead (REQ-011).
    _handle?.pause();
    _seenGeneration ??= _handle?.generation;
    if (phase == AssistantPhase.idle) {
      await _controller.tapOrb();
      return;
    }
    await _controller.start(textMode: false);
    if (mounted && _controller.value.phase == AssistantPhase.idle) {
      await _controller.tapOrb();
    }
  }

  /// SPEC-CHAT-004 REQ-010: [대화 모두 지우기] → confirmation → every record; the pending card closes.
  Future<void> _openChatMenu() async {
    final chosen = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: ListTile(
          key: const Key('chat-clear-all'),
          leading: const Icon(Icons.delete_sweep_outlined),
          title: const Text('대화 모두 지우기'),
          onTap: () => Navigator.of(context).pop(true),
        ),
      ),
    );
    if (chosen != true || !mounted) return;
    final ok = await confirmChatDelete(
      context,
      title: chatClearAllTitle,
      message: '이 기기에 남은 AI 비서와의 대화가 모두 지워져요. 업무와 설정은 그대로예요.',
    );
    if (ok) ref.read(chatHistoryProvider).clearAll();
  }

  /// SPEC-CHAT-004 REQ-011: one entry; a task status card leaves its task in the task tab.
  void _deleteEntry(StoredChatEntry entry) {
    _chat.removeEntries([entry.id]);
    if (entry is ChatTaskStatus && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('업무는 업무 탭에 그대로 있어요')));
    }
  }

  /// SPEC-CHAT-004 REQ-012: every entry of the Seoul [day], after the confirmation (a route: a countdown
  /// pauses and stays paused).
  Future<void> _deleteDay(DateTime day) async {
    final ids = [
      for (final e in entriesOnDay(ref.read(conversationProvider).entries, day))
        e.id,
    ];
    if (ids.isEmpty) return;
    final ok = await confirmChatDelete(
      context,
      title: '${chatDayShortLabel(day)} 대화 ${ids.length}개를 지울까요?',
    );
    if (ok && mounted) _chat.removeEntries(ids);
  }

  void _close() {
    _controller.cancel();
    closeAssistant(GoRouter.of(context));
  }

  @override
  Widget build(BuildContext context) {
    final state = _controller.value;
    final chat = ref.watch(conversationProvider);
    return Theme(
      data: KolbiTheme.immersive(),
      child: Builder(
        builder: (context) => Scaffold(
          key: const Key('assistant-screen'),
          appBar: AppBar(
            leading: CloseButton(
              key: const Key('assistant-close'),
              onPressed: _close,
            ),
            title: const Text('AI 비서'),
            actions: [
              // SPEC-CHAT-004 REQ-010: the conversation's menu, once there is a conversation.
              if (!chat.isEmpty)
                IconButton(
                  key: const Key('chat-menu'),
                  tooltip: '대화 메뉴',
                  onPressed: _openChatMenu,
                  icon: const Icon(Icons.more_vert),
                ),
            ],
          ),
          body: SafeArea(
            child: !chat.isEmpty
                ? _chatMode(context, state, chat)
                : state.isText
                ? _textMode(context, state)
                : _voiceMode(context, state),
          ),
        ),
      ),
    );
  }

  /// The decorative orb (REQ-002); the screen states the same thing in the chip.
  Widget _orb(AssistantState state, double size) => KolbiOrb(
    key: const Key('assistant-orb'),
    size: size,
    state: switch (state.phase) {
      AssistantPhase.listening => KolbiOrbState.listening,
      AssistantPhase.processing => KolbiOrbState.processing,
      _ => KolbiOrbState.idle,
    },
  );

  /// SPEC-CHAT-001 REQ-002: the conversation layout.
  Widget _chatMode(
    BuildContext context,
    AssistantState state,
    ConversationState chat,
  ) {
    final registry = ref.watch(chatCardRegistryProvider);
    final view = chat.pendingView;
    Widget? card;
    if (view != null) {
      final callbacks = _chat.callbacksFor(
        view.entry.id,
        inputBusy: _inputBusy,
        attach: (handle) => _handle = handle,
        detach: (handle) {
          if (identical(_handle, handle)) _handle = null;
        },
      );
      card = switch (view.entry) {
        ProfilePrompt() => ChatProfileCard(
          key: ValueKey('chat-profile-${view.entry.id}'),
          prompt: view.entry as ProfilePrompt,
          callbacks: callbacks,
          onSaved: (text) => _intake(text, spoken: false),
        ),
        _ => registry.pending(context, view, callbacks),
      };
    }
    return ChatThread(
      state: chat,
      now: ref.read(clockProvider)(),
      onDelete: _deleteEntry,
      onDeleteDay: _deleteDay,
      pendingCard: card,
      taskStatus: (context, entry) =>
          registry.taskStatus?.call(context, entry) ?? const SizedBox.shrink(),
      bottom: ChatInputArea(
        input: _input,
        statusLabel: state.statusLabel,
        orb: _orb(state, 24),
        listening: state.phase == AssistantPhase.listening,
        words: state.words,
        notices: [
          if (state.notice case final notice?)
            Text(notice, textAlign: TextAlign.center),
          if (state.phase == AssistantPhase.consent)
            MicConsentSheet(
              onContinue: _controller.acceptConsent,
              withSpeechService: _needsSpeechServiceNotice(),
            ),
          if (state.phase == AssistantPhase.speechServiceNotice)
            SpeechServiceNotice(
              onContinue: _controller.acceptSpeechServiceNotice,
              onText: _controller.switchToText,
            ),
          if (state.phase == AssistantPhase.fallbackConsent)
            GeneralRecognizerNotice(
              onContinue: _controller.acceptGeneralRecognizer,
              onText: _controller.switchToText,
            ),
          if (state.phase == AssistantPhase.settingsNeeded)
            MicSettingsNotice(onOpenSettings: _controller.openSettings),
        ],
        sending: _sending,
        onChanged: _inputChanged,
        onSend: _canSend ? _sendTyped : null,
        onMic: _mic,
      ),
    );
  }

  Widget _textMode(BuildContext context, AssistantState state) {
    final settings = ref.watch(settingsProvider);
    final router = GoRouter.of(context);
    return ResponsiveBody(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.sm,
          AppSpace.lg,
          AppSpace.xxl,
        ),
        children: [
          Center(child: _orb(state, 56)),
          if (state.notice case final notice?) ...[
            const SizedBox(height: AppSpace.md),
            Text(notice, textAlign: TextAlign.center),
          ],
          RequestBox(
            input: _input,
            sending: _sending,
            onChanged: () => setState(() {}),
            onSend: _canSend ? _sendTyped : null,
            onManual: () => settings.hasProfile
                ? openAssistantManual(router)
                : openAssistantSettings(router),
            onFill: _fill,
          ),
        ],
      ),
    );
  }

  Widget _voiceMode(BuildContext context, AssistantState state) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final templates = ref.watch(requestTemplatesProvider).take(2);
    final listening = state.phase == AssistantPhase.listening;
    return Column(
      children: [
        Expanded(
          child: ResponsiveBody(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.sm,
                AppSpace.lg,
                AppSpace.lg,
              ),
              children: [
                Center(
                  child: Chip(
                    key: const Key('assistant-status-chip'),
                    label: Text(state.statusLabel),
                  ),
                ),
                const SizedBox(height: AppSpace.lg),
                Center(
                  // While waiting, tapping the orb listens again; the tap target carries the label, the
                  // orb itself stays out of the semantics tree.
                  child: state.phase == AssistantPhase.idle
                      ? Semantics(
                          button: true,
                          label: '말하기 시작',
                          child: GestureDetector(
                            excludeFromSemantics: true,
                            onTap: _controller.tapOrb,
                            child: _orb(state, 160),
                          ),
                        )
                      : _orb(state, 160),
                ),
                const SizedBox(height: AppSpace.lg),
                Text(
                  '무엇을 도와드릴까요?',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  '말씀해 주시면 제가 대신 처리할게요.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpace.lg),
                if (state.words.isNotEmpty)
                  Text(
                    state.words,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                if (state.notice case final notice?)
                  Text(notice, textAlign: TextAlign.center),
                if (state.phase == AssistantPhase.consent)
                  MicConsentSheet(
                    onContinue: _controller.acceptConsent,
                    withSpeechService: _needsSpeechServiceNotice(),
                  ),
                if (state.phase == AssistantPhase.speechServiceNotice)
                  SpeechServiceNotice(
                    onContinue: _controller.acceptSpeechServiceNotice,
                    onText: _controller.switchToText,
                  ),
                if (state.phase == AssistantPhase.fallbackConsent)
                  GeneralRecognizerNotice(
                    onContinue: _controller.acceptGeneralRecognizer,
                    onText: _controller.switchToText,
                  ),
                if (state.phase == AssistantPhase.settingsNeeded)
                  MicSettingsNotice(onOpenSettings: _controller.openSettings),
                const SizedBox(height: AppSpace.xl),
                Text(
                  '이렇게 부탁해 보세요',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  children: [
                    for (final template in templates)
                      ActionChip(
                        label: Text(template.label),
                        onPressed: () {
                          // REQ-001: an example fills the text input; it is not sent.
                          _controller.switchToText();
                          _fill(template.goal);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        ResponsiveBody(
          shrinkHeight: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              AppSpace.sm,
              AppSpace.lg,
              AppSpace.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _controller.switchToText,
                    child: const Text('글로 입력', semanticsLabel: '글로 입력하기'),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: FilledButton(
                    onPressed: listening ? _controller.finishSpeaking : null,
                    child: const Text('말하기 끝', semanticsLabel: '말하기 끝내고 보내기'),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: TextButton(
                    onPressed: _close,
                    child: const Text('그만하기', semanticsLabel: '그만하기'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
