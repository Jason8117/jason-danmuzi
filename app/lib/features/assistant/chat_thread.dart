import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/semantics.dart'
    show CustomSemanticsAction, OrdinalSortKey;
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/chat/attachment_files.dart';
import '../../shell/phone_check.dart';
import 'chat_menus.dart';
import 'conversation.dart';

/// The sentence a pending card is announced with when it opens (design.md §8). The countdown announces its
/// own first status instead.
String? pendingHeader(PendingEntry entry) => switch (entry) {
  ProfilePrompt() => '전화할 때 상대에게 알려 드릴 이름을 먼저 알려 주세요',
  // SPEC-SCHED-001 review 2026-12-02: a schedule-mode card schedules rather than calls.
  ConfirmPrompt(scheduleMode: true) => '이렇게 예약할게요. 고칠 곳이 있으면 눌러서 바꿔 주세요',
  ConfirmPrompt() => '이렇게 전화할게요. 고칠 곳이 있으면 눌러서 바꿔 주세요',
  PlacesPrompt() => '이 중에서 골라 주세요. 번호로 말해도 돼요',
  CountdownPrompt() => null,
  // SPEC-SCHED-001 REQ-020: the assistant line before the pick card.
  ContactPickPrompt() => '연락처에서 찾은 분이 여럿이에요. 누구에게 걸까요?',
};

/// The entry kinds the user produced: sending one always scrolls to the bottom (SPEC-CHAT-005 design.md §5).
bool _isUserSide(StoredChatEntry entry) =>
    entry is UserSaid || entry is UserAttachment;

/// The entry kinds counted as new messages while scrolled up.
bool _isAssistantSide(StoredChatEntry entry) =>
    entry is AssistantSaid ||
    entry is Summary ||
    entry is ChatTaskStatus ||
    entry is LookupAnswer ||
    entry is AttachmentReading ||
    entry is ChatRun ||
    entry is MailLookupResult ||
    entry is MemoryNote;

/// The words a history entry's [복사] copies; null for entries without words to copy.
String? _copyText(StoredChatEntry entry) => switch (entry) {
  UserSaid(:final text) => text,
  AssistantSaid(:final text) => text,
  Summary(:final text) => text,
  // SPEC-INTENT-001 REQ-024: the answer text of an answer block.
  LookupAnswer(:final result) => result.answer,
  // SPEC-SRV-002 REQ-019: the stored reading (numbers already masked).
  AttachmentReading(:final combined) => combined,
  // SPEC-AGENT-001: the stored result line, or the request while the run goes on.
  ChatRun(:final resultSummary, :final request) => resultSummary ?? request,
  // SPEC-INTG-002 REQ-020: the stored answer only (never a mail body).
  MailLookupResult(:final reading) => reading.answer,
  // SPEC-MEM-001: a memory line has its own buttons; the fact is on the memory screen.
  ChatTaskStatus() || UserAttachment() || ChatRoutine() || MemoryNote() => null,
};

/// Lets the screen bring a task's card into view (SPEC-CHAT-005 design.md §4.5); the thread attaches itself.
class ChatThreadScroller {
  bool Function(String taskId)? _has;
  void Function(String taskId)? _show;
  void Function()? _bottom;
  void Function(String taskId)? _highlight;

  /// SPEC-CHAT-003 REQ-001 (e), REQ-009: to the newest line at the bottom.
  void toBottom() => _bottom?.call();

  /// SPEC-CHAT-003 REQ-007: brings the card of [taskId] into view and marks it for a moment.
  void highlightTask(String taskId) => _highlight?.call(taskId);

  /// The conversation has a card for [taskId].
  bool hasTask(String taskId) => _has?.call(taskId) ?? false;

  /// Scrolls the history until the card of [taskId] is in view.
  void showTask(String taskId) => _show?.call(taskId);
}

/// SPEC-CHAT-001 REQ-002, design.md §7: the conversation layout — the history (oldest first), the "지금 할 일"
/// slot fixed above the input, and the input area. The slot and the input stay out of the scroll, so a
/// pending card never scrolls away and its buttons stay on screen.
///
/// SPEC-CHAT-005 design.md §2.3: the top bar floats over the history, which follows new lines only while it
/// is at the bottom (§5); the slot and the input share at most min(85%, height − 96).
class ChatThread extends StatefulWidget {
  const ChatThread({
    super.key,
    required this.state,
    required this.pendingCard,
    required this.taskStatus,
    this.routineCard,
    this.lookupAnswer,
    this.mailLookup,
    this.attachmentReading,
    this.runCard,
    this.memoryNote,
    required this.bottom,
    required this.topBar,
    this.belowTopBar,
    this.unseenTaskIds = const {},
    this.onTaskSeen,
    required this.now,
    required this.onDelete,
    required this.onDeleteDay,
    this.afterEntry,
    this.scroller,
    this.entitiesFor,
    this.onEntity,
    this.files,
  });

  final ConversationState state;
  final Widget? pendingCard;
  final Widget Function(BuildContext context, ChatTaskStatus entry) taskStatus;

  /// SPEC-CHAT-003 REQ-022: the routine card of a [ChatRoutine] entry; nothing when not given.
  final Widget Function(BuildContext context, ChatRoutine entry)? routineCard;

  /// SPEC-INTENT-001 REQ-024: the answer block of a [LookupAnswer] entry; the answer text when not given.
  final Widget Function(BuildContext context, LookupAnswer entry)? lookupAnswer;

  /// SPEC-INTG-002 REQ-017: the stored mail card, drawn by the screen (its [캘린더에 추가] goes through the shell).
  final Widget Function(BuildContext context, MailLookupResult entry)?
  mailLookup;

  /// SPEC-SRV-002 REQ-019: draws a stored attachment reading; null shows its combined text as a bubble.
  final Widget Function(BuildContext context, AttachmentReading entry)?
  attachmentReading;

  /// SPEC-AGENT-001 REQ-022: the run card of a [ChatRun] entry; the stored request when not given.
  final Widget Function(BuildContext context, ChatRun entry)? runCard;

  /// SPEC-MEM-001 design.md §5.2: a memory line with its buttons, drawn by the screen; its text when not given.
  final Widget Function(BuildContext context, MemoryNote entry)? memoryNote;

  /// The input area; [tight] when the slot and the input have less than 320 (the field keeps to two lines).
  final Widget Function({required bool tight}) bottom;

  /// The floating top bar; [compact] when the history area is under 160 (no orb).
  final Widget Function({required bool compact}) topBar;

  /// SPEC-CHAT-003 REQ-004, REQ-006: lines fixed right under the top bar (the reconnecting line, the pinned
  /// status line); they never scroll with the history and are read after the top bar.
  final Widget? belowTopBar;

  /// SPEC-CHAT-003 REQ-010: finished chat tasks not seen yet; their cards off screen show "새 결과 N".
  final Set<String> unseenTaskIds;

  /// Called once a card of [unseenTaskIds] is on screen.
  final void Function(String taskId)? onTaskSeen;

  /// The app clock's time, for the day headers' year (SPEC-CHAT-004 REQ-012).
  final DateTime now;

  /// SPEC-CHAT-004 REQ-011: [이 메시지 지우기] on a history entry.
  final void Function(StoredChatEntry entry) onDelete;

  /// SPEC-CHAT-004 REQ-012: [이 날짜 지우기] on a day header; [day] is a Seoul day ([chatDayOf]).
  final void Function(DateTime day) onDeleteDay;

  /// SPEC-CHAT-002 REQ-005: a line drawn right under a history entry (a spoken approval's read-back); null
  /// draws nothing extra.
  final Widget? Function(StoredChatEntry entry)? afterEntry;

  final ChatThreadScroller? scroller;

  /// Where attachment bubbles read their files; without it they show as not on this device.
  final AttachmentFileStore? files;

  /// Chip spans for an assistant line (REQ-018); none when null.
  final List<ChatEntity> Function(String text)? entitiesFor;
  final void Function(ChatEntity entity)? onEntity;

  @override
  State<ChatThread> createState() => _ChatThreadState();
}

class _ChatThreadState extends State<ChatThread> {
  final _scroll = ScrollController();

  /// design.md §5: the list is at its end (within 48), or was asked to go there and nobody scrolled away.
  bool _atBottom = true;

  /// The user is dragging the list (or it is still coasting from that drag).
  bool _dragging = false;

  /// Our own scroll to the bottom is running; its updates do not count as the user scrolling away.
  bool _moving = false;
  int _unread = 0;
  bool _showJump = false;

  static const _bottomSlack = 48.0;

  /// Status entry ID → the key of its card, to find it again (a GlobalObjectKey would not match a new string).
  final _taskKeys = <String, GlobalKey>{};

  /// The drawn items of the last build, for a card not built yet.
  List<ChatThreadItem> _items = const [];

  @override
  void initState() {
    super.initState();
    _attach();
    _toBottom();
  }

  void _attach() {
    final scroller = widget.scroller;
    if (scroller == null) return;
    scroller._has = (id) =>
        widget.state.entries.any((e) => e is ChatTaskStatus && e.taskId == id);
    scroller._show = _showTask;
    scroller._bottom = () {
      if (mounted) setState(() => _unread = 0);
      _toBottom();
    };
    scroller._highlight = (taskId) {
      _showTask(taskId);
      if (mounted) setState(() => _highlighted = taskId);
      _highlightTimer?.cancel();
      _highlightTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _highlighted = null);
      });
    };
  }

  /// SPEC-CHAT-003 REQ-007: the card shown by [ChatThreadScroller.highlightTask], for 1.2 seconds.
  String? _highlighted;
  Timer? _highlightTimer;

  /// design.md §2.3: the measured height of the top bar and the lines under it.
  double _topExtent = KolbiChatTopBar.height;

  /// SPEC-CHAT-003 REQ-010: unseen finished tasks whose cards are off screen ("새 결과 N"), counted apart from
  /// [_unread].
  List<String> _resultsOff = const [];

  /// After a frame: unseen cards on screen are seen; the others feed the "새 결과 N" button.
  void _checkResults() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final unseen = widget.unseenTaskIds;
      if (unseen.isEmpty) {
        if (_resultsOff.isNotEmpty) setState(() => _resultsOff = const []);
        return;
      }
      final view = _scroll.hasClients
          ? _scroll.position.context.storageContext.findRenderObject()
          : null;
      final off = <String>[];
      for (final id in unseen) {
        final entryId = widget.state.entries
            .whereType<ChatTaskStatus>()
            .where((e) => e.taskId == id)
            .lastOrNull
            ?.id;
        if (entryId == null) continue;
        final box = _taskKeys[entryId]?.currentContext?.findRenderObject();
        var shown = false;
        if (box is RenderBox && view is RenderBox && box.attached) {
          final top = box.localToGlobal(Offset.zero).dy;
          final viewTop = view.localToGlobal(Offset.zero).dy + _topExtent;
          final viewBottom =
              view.localToGlobal(Offset.zero).dy + view.size.height;
          shown = top + box.size.height > viewTop && top < viewBottom;
        }
        if (shown) {
          widget.onTaskSeen?.call(id);
        } else {
          off.add(id);
        }
      }
      if (off.length != _resultsOff.length ||
          !off.every(_resultsOff.contains)) {
        setState(() => _resultsOff = off);
      }
    });
  }

  // @MX:NOTE: [AUTO] The list builds lazily, so a card far off screen has no context yet: jump near it by its
  // place among the items, then bring it into view on the next frame (audit 1 N4).
  void _showTask(String taskId) {
    if (!_scroll.hasClients) return;
    final entryId = widget.state.entries
        .whereType<ChatTaskStatus>()
        .where((e) => e.taskId == taskId)
        .lastOrNull
        ?.id;
    if (entryId == null) return;
    void reveal() {
      final context = _taskKeys[entryId]?.currentContext;
      if (context != null) {
        Scrollable.ensureVisible(
          context,
          alignment: 0.3,
          duration: motionDuration(this.context, AppMotion.medium),
        );
      }
    }

    if (_taskKeys[entryId]?.currentContext != null) {
      reveal();
      return;
    }
    final index = _items.indexWhere(
      (i) => i is ChatEntryItem && i.entry.id == entryId,
    );
    if (index < 0) return;
    final p = _scroll.position;
    _scroll.jumpTo(p.maxScrollExtent * index / _items.length);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) reveal();
    });
  }

  @override
  void didUpdateWidget(ChatThread oldWidget) {
    super.didUpdateWidget(oldWidget);
    _attach();
    final before = oldWidget.state;
    final now = widget.state;
    final known = {for (final e in before.entries) e.id};
    final added = [
      for (final e in now.entries)
        if (!known.contains(e.id)) e,
    ];
    if (added.any(_isUserSide)) {
      _unread = 0;
      _toBottom();
    } else if (added.isNotEmpty) {
      if (_atBottom) {
        _toBottom();
      } else {
        _unread += added.where(_isAssistantSide).length;
        _updateJump();
      }
    }
    if (before.working?.id != now.working?.id ||
        before.pending?.id != now.pending?.id) {
      if (_atBottom) _toBottom();
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Our scrolls to the bottom; only the latest one finishes the job.
  int _move = 0;

  /// To the end; without animation (reduced motion) within the frame.
  void _toBottom() {
    _atBottom = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_scroll.hasClients) return;
      final move = ++_move;
      _moving = true;
      final duration = motionDuration(context, AppMotion.medium);
      if (duration == Duration.zero) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      } else {
        await _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: duration,
          curve: Curves.easeOut,
        );
      }
      if (move != _move || !mounted || !_scroll.hasClients) return;
      // The lazy list may have grown while moving.
      final end = _scroll.position.maxScrollExtent;
      if (_scroll.position.pixels != end) _scroll.jumpTo(end);
      _moving = false;
      _atBottom = true;
      _unread = 0;
      _updateJump();
    });
  }

  void _updateJump() {
    if (!mounted || !_scroll.hasClients) return;
    final p = _scroll.position;
    final show =
        !_atBottom && (p.extentAfter >= p.viewportDimension / 2 || _unread > 0);
    if (show != _showJump) setState(() => _showJump = show);
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0) {
      // A finger on the list: never pull it back to the bottom while the user moves it (owner sim check 2026-12-28).
      if (n is ScrollStartNotification && n.dragDetails != null) {
        _dragging = true;
      }
      if (n is ScrollEndNotification) _dragging = false;
    }
    if (n is ScrollEndNotification && widget.unseenTaskIds.isNotEmpty) {
      _checkResults();
    }
    if (n.depth != 0 || n is! ScrollUpdateNotification || _moving) {
      return false;
    }
    final atEnd = n.metrics.extentAfter <= _bottomSlack;
    _atBottom = atEnd;
    if (atEnd && _unread > 0) setState(() => _unread = 0);
    _updateJump();
    return false;
  }

  bool _onMetrics(ScrollMetricsNotification n) {
    if (n.depth != 0 || _moving || _dragging) return false;
    // The content grew (a transcript line, a card): follow only when it was at the bottom. The notification
    // comes after the frame, so the jump can happen right here.
    if (_atBottom && n.metrics.extentAfter > 0 && _scroll.hasClients) {
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    }
    return false;
  }

  void _jump() {
    setState(() => _unread = 0);
    _toBottom();
  }

  Widget _entry(ChatEntryItem item) {
    final entry = item.entry;
    final child = switch (entry) {
      UserSaid(:final text, :final spoken) => KolbiChatBubble.user(
        text,
        spoken: spoken,
        group: item.group,
        time: item.time,
        entities: widget.entitiesFor?.call(text) ?? const [],
        onEntity: widget.onEntity,
      ),
      // SPEC-AUTH-001 design.md §9.5: the number line carries [번호 확인하기].
      AssistantSaid(text: phoneVerificationLine) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          KolbiChatBubble.assistant(
            phoneVerificationLine,
            group: item.group,
            time: item.time,
          ),
          const PhoneCheckButton(),
        ],
      ),
      AssistantSaid(:final text) => KolbiChatBubble.assistant(
        text,
        group: item.group,
        time: item.time,
        entities: widget.entitiesFor?.call(text) ?? const [],
        onEntity: widget.onEntity,
      ),
      Summary(template: SummaryKind.started, :final text) =>
        KolbiChatBubble.assistant(text, group: item.group, time: item.time),
      Summary(:final text) => KolbiChatNote(text),
      LookupAnswer(:final result) =>
        widget.lookupAnswer?.call(context, entry) ??
            KolbiChatBubble.assistant(
              result.answer,
              group: item.group,
              time: item.time,
            ),
      MailLookupResult(:final reading) =>
        widget.mailLookup?.call(context, entry) ??
            KolbiChatBubble.assistant(
              reading.answer,
              group: item.group,
              time: item.time,
            ),
      UserAttachment() => ChatAttachmentEntry(
        key: Key('chat-attachment-${entry.id}'),
        entry: entry,
        files: widget.files,
        time: item.time,
        // SPEC-SRV-002 REQ-023: no "AI can't read" line once a reading for this bubble is saved.
        read: widget.state.entries.any(
          (e) => e is AttachmentReading && e.forEntryId == entry.id,
        ),
      ),
      ChatTaskStatus() => KeyedSubtree(
        key: _taskKeys.putIfAbsent(entry.id, GlobalKey.new),
        child: entry.taskId == _highlighted
            ? DecoratedBox(
                key: Key('chat-task-highlight-${entry.taskId}'),
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary,
                    width: 2,
                  ),
                ),
                child: widget.taskStatus(context, entry),
              )
            : widget.taskStatus(context, entry),
      ),
      // SPEC-CHAT-003 REQ-022: the routine card is drawn by the shell registry (routines feature).
      ChatRoutine() =>
        widget.routineCard?.call(context, entry) ?? const SizedBox.shrink(),
      ChatRun(:final request) =>
        widget.runCard?.call(context, entry) ??
            KolbiChatBubble.assistant(
              request,
              group: item.group,
              time: item.time,
            ),
      MemoryNote(:final text) =>
        widget.memoryNote?.call(context, entry) ??
            KolbiChatBubble.assistant(text, group: item.group, time: item.time),
      // SPEC-SRV-002 REQ-019: the "첨부에서 읽은 내용" block, drawn by the screen (chips are its memory).
      AttachmentReading(:final combined) =>
        widget.attachmentReading?.call(context, entry) ??
            KolbiChatBubble.assistant(
              combined,
              group: item.group,
              time: item.time,
            ),
    };
    return ChatHistoryItem(
      key: ValueKey('chat-entry-${entry.id}'),
      entry: entry,
      onDelete: widget.onDelete,
      copyText: _copyText(entry),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final items = _items = chatThreadItems(state.entries);
    _checkResults();
    final highContrast = MediaQuery.highContrastOf(context);
    final surface = Theme.of(context).colorScheme.surface;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        // design.md §2.3 (audit 2 S1): the history keeps at least 96, even with the keyboard open.
        final cap = math.max(0.0, math.min(height * 0.85, height - 96));
        final tight = cap < 320;
        final bottom = widget.bottom(tight: tight);
        return Column(
          key: const Key('chat-thread'),
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, area) {
                  // design.md §3.1: under 160 the bar is compact; with no room to see through it, the list
                  // starts below it instead of under it.
                  final compact = area.maxHeight < 160;
                  final top = compact ? _topExtent : 0.0;
                  return Stack(
                    children: [
                      Padding(
                        padding: EdgeInsets.only(top: top),
                        child: Semantics(
                          sortKey: const OrdinalSortKey(1),
                          container: true,
                          child: ResponsiveBody(
                            child: Stack(
                              children: [
                                NotificationListener<ScrollMetricsNotification>(
                                  onNotification: _onMetrics,
                                  child:
                                      NotificationListener<ScrollNotification>(
                                        onNotification: _onScroll,
                                        child: KolbiCoveredListView(
                                          controller: _scroll,
                                          covered: compact ? 0 : _topExtent,
                                          padding: EdgeInsets.fromLTRB(
                                            AppSpace.lg,
                                            (compact ? 0 : _topExtent) +
                                                AppSpace.sm,
                                            AppSpace.lg,
                                            AppSpace.lg,
                                          ),
                                          children: [
                                            for (final item in items)
                                              switch (item) {
                                                ChatDayItem(:final day) =>
                                                  ChatDayHeader(
                                                    day: day,
                                                    now: widget.now,
                                                    onDelete:
                                                        widget.onDeleteDay,
                                                  ),
                                                ChatTimeDivider(:final label) =>
                                                  ChatTimeDividerLine(
                                                    label,
                                                    key: Key(
                                                      'chat-time-$label',
                                                    ),
                                                  ),
                                                ChatEntryItem() => Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment
                                                          .stretch,
                                                  children: [
                                                    _entry(item),
                                                    ?widget.afterEntry?.call(
                                                      item.entry,
                                                    ),
                                                  ],
                                                ),
                                              },
                                            if (state.working
                                                case final working?)
                                              KolbiChatBubble.working(
                                                working.text,
                                                key: const Key('chat-typing'),
                                              ),
                                          ],
                                        ),
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // design.md §2.3: a 16 high fade where the history meets the input.
                      if (!highContrast)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: AppSpace.lg,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    surface.withValues(alpha: 0),
                                    surface,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      // SPEC-CHAT-003 REQ-010: "새 결과 N", the same look as the jump button, its own count.
                      if (_resultsOff.isNotEmpty)
                        Positioned(
                          left:
                              (area.maxWidth - math.min(area.maxWidth, 720)) /
                                  2 +
                              AppSpace.lg,
                          bottom: AppSpace.sm,
                          child: Semantics(
                            sortKey: const OrdinalSortKey(2),
                            container: true,
                            child: ActionChip(
                              key: const Key('chat-new-results'),
                              avatar: const Icon(Icons.arrow_upward_rounded),
                              label: Text('새 결과 ${_resultsOff.length}'),
                              onPressed: () => _showTask(_resultsOff.first),
                            ),
                          ),
                        ),
                      // design.md §2.2: at the right end of the column, AppSpace.lg inside it.
                      if (_showJump)
                        Positioned(
                          right:
                              (area.maxWidth - math.min(area.maxWidth, 720)) /
                                  2 +
                              AppSpace.lg,
                          bottom: AppSpace.sm,
                          child: Semantics(
                            sortKey: const OrdinalSortKey(2),
                            container: true,
                            child: KolbiJumpButton(
                              key: const Key('chat-jump'),
                              count: _unread,
                              onPressed: _jump,
                            ),
                          ),
                        ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        // design.md §9: read first although drawn last.
                        child: _MeasureHeight(
                          onHeight: (h) {
                            if (h != _topExtent) setState(() => _topExtent = h);
                          },
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Semantics(
                                sortKey: const OrdinalSortKey(0),
                                container: true,
                                child: widget.topBar(compact: compact),
                              ),
                              if (widget.belowTopBar case final below?)
                                Semantics(
                                  sortKey: const OrdinalSortKey(0.5),
                                  container: true,
                                  child: below,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            // The slot and the input share at most min(85%, height − 96): the input is measured first and the
            // card takes what is left (its body scrolls), so neither overflows at 360x640 with text x2.
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: cap),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.pendingCard case final card?)
                    Flexible(
                      key: const Key('chat-pending-slot'),
                      // Only as tall as the card, so it sits on the input row (owner web review 2026-11-30:
                      // without it the Align filled the slot and drew the card at its top).
                      child: Semantics(
                        sortKey: const OrdinalSortKey(3),
                        container: true,
                        child: ResponsiveBody(
                          shrinkHeight: true,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.md,
                            ),
                            child: card,
                          ),
                        ),
                      ),
                    ),
                  // audit 3 S-A: with the keyboard open on a small screen the input side scrolls in its share
                  // instead of pushing the card to nothing.
                  if (tight)
                    Flexible(child: SingleChildScrollView(child: bottom))
                  else
                    bottom,
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The small ⋯ button a mouse or keyboard user sees on a hovered row (design.md §2.2).
class _HoverMenuButton extends StatelessWidget {
  const _HoverMenuButton({
    required super.key,
    required this.tooltip,
    required this.onPressed,
  });

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
    ),
    icon: const Icon(Icons.more_horiz),
  );
}

// @MX:NOTE: [AUTO] The same menu is reached three ways — a long press anywhere on the row, the ⋯ button a mouse
// brings up, and the screen reader's custom actions — so none of them is the only path (SPEC-CHAT-005 REQ-008).
/// SPEC-CHAT-004 REQ-011 / SPEC-CHAT-005 REQ-008: one history entry; a long press on the whole row (or the ⋯
/// that a mouse over it shows) opens [복사] (words only) and [이 메시지 지우기]. Pending cards never get one.
class ChatHistoryItem extends StatefulWidget {
  const ChatHistoryItem({
    super.key,
    required this.entry,
    required this.onDelete,
    required this.child,
    this.copyText,
  });

  final StoredChatEntry entry;
  final void Function(StoredChatEntry entry) onDelete;
  final Widget child;

  /// What [복사] copies; null hides it.
  final String? copyText;

  @override
  State<ChatHistoryItem> createState() => _ChatHistoryItemState();
}

class _ChatHistoryItemState extends State<ChatHistoryItem> {
  bool _hover = false;

  /// REQ-008: the row (or its ⋯ button) has the keyboard focus, so keyboard users reach the menu too.
  bool _focused = false;

  Future<void> _open() async {
    final copy = widget.copyText;
    final action = await showChatEntryMenu(context, canCopy: copy != null);
    if (!mounted) return;
    switch (action) {
      case ChatEntryAction.copy:
        await copyChatText(context, copy!);
      case ChatEntryAction.delete:
        widget.onDelete(widget.entry);
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = widget.copyText;
    // [이 메시지 지우기] stays on the row's node (SPEC-CHAT-004 AC-011); [복사] sits on the words' own node.
    final body = copy == null
        ? widget.child
        : Semantics(
            container: true,
            customSemanticsActions: {
              const CustomSemanticsAction(label: chatCopyLabel): () =>
                  copyChatText(context, copy),
            },
            child: widget.child,
          );
    return Semantics(
      customSemanticsActions: {
        const CustomSemanticsAction(label: chatDeleteEntryLabel): () =>
            widget.onDelete(widget.entry),
      },
      // The screen reader uses the custom actions instead of the long press; Tab stops on the row and shows ⋯.
      child: Focus(
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onLongPress: _open,
            child: Stack(
              children: [
                body,
                if (_hover || _focused)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: _HoverMenuButton(
                      key: Key('chat-entry-menu-${widget.entry.id}'),
                      tooltip: '메시지 메뉴',
                      onPressed: _open,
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

/// SPEC-CHAT-004 REQ-012: "11월 29일 일요일"; a long press (or the ⋯ a mouse brings up) and the custom action
/// open [이 날짜 지우기].
class ChatDayHeader extends StatefulWidget {
  const ChatDayHeader({
    super.key,
    required this.day,
    required this.now,
    required this.onDelete,
  });

  final DateTime day;
  final DateTime now;
  final void Function(DateTime day) onDelete;

  @override
  State<ChatDayHeader> createState() => _ChatDayHeaderState();
}

class _ChatDayHeaderState extends State<ChatDayHeader> {
  bool _hover = false;

  /// REQ-008: the header (or its ⋯ button) has the keyboard focus.
  bool _focused = false;

  DateTime get day => widget.day;

  String get _id =>
      '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

  Future<void> _open() async {
    if (await showChatDayMenu(context)) widget.onDelete(day);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      key: Key('chat-day-$_id'),
      header: true,
      customSemanticsActions: {
        const CustomSemanticsAction(label: chatDeleteDayLabel): () =>
            widget.onDelete(day),
      },
      child: Focus(
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onLongPress: _open,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kMinTapTarget),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.sm),
                    child: Text(
                      chatDayLabel(day, widget.now),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  if (_hover || _focused)
                    Positioned(
                      right: 0,
                      child: _HoverMenuButton(
                        key: Key('chat-day-menu-$_id'),
                        tooltip: '날짜 메뉴',
                        onPressed: _open,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The pill input bar of the conversation (design.md §3.2): [+], the text field, the microphone and one end
/// button — send while there is something to send, otherwise call. It keeps the request box's keys, so the
/// shell's assistant tests find the same input.
class ChatInputArea extends StatelessWidget {
  const ChatInputArea({
    super.key,
    required this.input,
    required this.listening,
    required this.words,
    required this.notices,
    required this.sending,
    required this.onChanged,
    required this.onSend,
    required this.onMic,
    required this.onPlus,
    required this.onCall,
    this.tight = false,
    this.above,
    this.hasAttachments = false,
  });

  final TextEditingController input;
  final bool listening;
  final String words;
  final List<Widget> notices;
  final bool sending;
  final VoidCallback onChanged;
  final VoidCallback? onSend;
  final VoidCallback onMic;
  final VoidCallback onPlus;

  /// The call button; null turns it off.
  final VoidCallback? onCall;

  /// The slot and the input have under 320: the field keeps to two lines (design.md §2.3).
  final bool tight;

  /// Drawn right above the bar (the attachment preview strip).
  final Widget? above;

  /// Picked attachments count as something to send.
  final bool hasAttachments;

  static const _decoration = InputDecoration(
    hintText: '콜비에게 부탁하기',
    counterText: '',
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    filled: false,
    isDense: true,
    // 24 of text + 24 makes the field 48 tall to tap.
    contentPadding: EdgeInsets.symmetric(vertical: 12),
  );

  @override
  Widget build(BuildContext context) {
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final showSend = input.text.isNotEmpty || sending || hasAttachments;
    final end = showSend
        ? KeyedSubtree(
            key: const Key('assistant-intake-send'),
            child: IconButton.filled(
              key: const Key('home-intake-send'),
              tooltip: '보내기',
              onPressed: onSend,
              icon: sending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded),
            ),
          )
        : IconButton.filled(
            key: const Key('chat-call'),
            tooltip: '전화 부탁하기',
            onPressed: onCall,
            style: IconButton.styleFrom(
              backgroundColor: scheme.onSurface,
              foregroundColor: scheme.surface,
            ),
            icon: const Icon(Icons.call_rounded),
          );
    return Semantics(
      sortKey: const OrdinalSortKey(4),
      container: true,
      child: SafeArea(
        top: false,
        child: ResponsiveBody(
          shrinkHeight: true,
          child: Padding(
            key: const Key('chat-input'),
            padding: const EdgeInsets.fromLTRB(
              AppSpace.md,
              AppSpace.xs,
              AppSpace.md,
              AppSpace.sm,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...notices,
                if (listening && words.isNotEmpty)
                  Text(words, style: theme.textTheme.titleMedium),
                ?above,
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(AppRadius.lg + 8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        IconButton(
                          key: const Key('chat-plus'),
                          tooltip: '더 보기',
                          onPressed: onPlus,
                          icon: const Icon(Icons.add_rounded),
                        ),
                        Expanded(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: kMinTapTarget,
                            ),
                            child: KeyedSubtree(
                              key: const Key('assistant-intake-field'),
                              // Covered by another screen, the input is a look-alike, as in the request box.
                              child: current
                                  ? TextField(
                                      key: const Key('home-intake-field'),
                                      controller: input,
                                      minLines: 1,
                                      maxLines: tight ? 2 : 4,
                                      maxLength: 1000,
                                      textInputAction: TextInputAction.send,
                                      decoration: _decoration,
                                      onChanged: (_) => onChanged(),
                                      onSubmitted: (_) => onSend?.call(),
                                    )
                                  : InputDecorator(
                                      decoration: _decoration,
                                      isEmpty: input.text.isEmpty,
                                      child: Text(
                                        input.text,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                        IconButton(
                          key: const Key('chat-mic'),
                          tooltip: listening ? '말하기 끝내고 보내기' : '말로 부탁하기',
                          // Off while a request is interpreted; a running dictation can still be ended.
                          onPressed: sending && !listening ? null : onMic,
                          icon: Icon(
                            listening
                                ? Icons.stop_rounded
                                : Icons.mic_none_rounded,
                          ),
                        ),
                        end,
                      ],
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

/// SPEC-CHAT-005 design.md §11.2: the user's attachment bubble, reading its files from this device's store.
class ChatAttachmentEntry extends StatefulWidget {
  const ChatAttachmentEntry({
    super.key,
    required this.entry,
    required this.files,
    this.time,
    this.read = false,
  });

  final UserAttachment entry;
  final AttachmentFileStore? files;
  final String? time;

  /// The AI read these attachments (an [AttachmentReading] points at [entry]).
  final bool read;

  @override
  State<ChatAttachmentEntry> createState() => _ChatAttachmentEntryState();
}

class _ChatAttachmentEntryState extends State<ChatAttachmentEntry> {
  late Future<List<KolbiAttachmentView>> _views = _load();

  @override
  void didUpdateWidget(ChatAttachmentEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry != widget.entry || oldWidget.files != widget.files) {
      _views = _load();
    }
  }

  KolbiAttachmentView _view(
    ChatAttachment i, {
    bool missing = false,
    Uint8List? bytes,
  }) => KolbiAttachmentView(
    kind: i.kind,
    name: i.name,
    size: attachmentSizeLabel(i.size),
    bytes: bytes,
    missing: missing,
  );

  Future<List<KolbiAttachmentView>> _load() async {
    final files = widget.files;
    return [
      for (final i in widget.entry.items)
        if (files == null || !await files.exists(i.file))
          _view(i, missing: true)
        else
          _view(
            i,
            bytes: i.kind == AttachmentKind.image
                ? await files.open(i.file)
                : null,
          ),
    ];
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<KolbiAttachmentView>>(
        future: _views,
        builder: (context, snapshot) => KolbiAttachmentBubble(
          items:
              snapshot.data ?? [for (final i in widget.entry.items) _view(i)],
          time: widget.time,
          notice: widget.read ? null : kAttachmentNotice,
        ),
      );
}

/// Reports its child's height after layout (the top bar plus the lines under it, design.md §2.3).
class _MeasureHeight extends SingleChildRenderObjectWidget {
  const _MeasureHeight({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasureHeight(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMeasureHeight renderObject,
  ) => renderObject.onHeight = onHeight;
}

class _RenderMeasureHeight extends RenderProxyBox {
  _RenderMeasureHeight(this.onHeight);

  ValueChanged<double> onHeight;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (h != _last) {
      _last = h;
      WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(h));
    }
  }
}
