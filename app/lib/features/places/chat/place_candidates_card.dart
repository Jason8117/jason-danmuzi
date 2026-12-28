import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_settings.dart';
import '../../../shell/chat_cards.dart';
import '../../../shell/connections.dart'
    show gatedLocationReaderProvider, openPlaceInMap;
import '../../../shell/navigation.dart';
import '../../../shell/place_search.dart';
import '../../../shell/route_cover.dart';
import '../../../shell/server_info.dart';
import '../location_consent_sheet.dart';
import '../place_card.dart';
import '../place_detail_sheet.dart';
import '../place_search_controller.dart';
import '../place_search_screen.dart' show withObjectParticle;

/// SPEC-CHAT-001 REQ-018, REQ-019: place selection as a chat card — the same search, location notice and
/// neighbourhood field as SCR-H02, numbered candidates, and the first automatic search's auto-pick. Results
/// live in this widget only and go with it (D-8).
class ChatPlacesCard extends ConsumerStatefulWidget {
  const ChatPlacesCard({
    super.key,
    required this.prompt,
    required this.callbacks,
  });

  final PlacesPrompt prompt;
  final ChatCardCallbacks callbacks;

  @override
  ConsumerState<ChatPlacesCard> createState() => _ChatPlacesCardState();
}

class _ChatPlacesCardState extends ConsumerState<ChatPlacesCard>
    implements ChatCardHandle {
  PlaceSearchStart get _start => widget.prompt.start;

  late final _keyword = TextEditingController(text: _start.keyword);
  final _area = TextEditingController();
  late final PlaceSearchController _controller;
  PlaceSearchState? _announced;

  /// At most one auto-pick per card (REQ-019); a card drawn again never picks, nor one with a call time
  /// (SPEC-SRV-001 REQ-012).
  late bool _autoPicked = !widget.prompt.autoPick || _start.scheduled;

  /// Touches, choices, typing in the conversation and commands: any while the auto-pick waits means the list
  /// is the user's.
  int _userActs = 0;

  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _controller = PlaceSearchController(
      repository: ref.read(placesRepositoryProvider),
      location: ref.read(gatedLocationReaderProvider),
      start: _start,
      judgeAutomatic: _judgeAutomatic,
    )..addListener(_onState);
    widget.callbacks.attach(this);
    // REQ-001: a card drawn again (the assistant reopened) starts without results, with [다시 찾기].
    if (widget.callbacks.claimFirstPresentation()) {
      currentServerInfo(ref);
      _controller.begin();
    } else {
      _autoPicked = true;
    }
  }

  @override
  void dispose() {
    widget.callbacks.detach(this);
    _controller
      ..removeListener(_onState)
      ..dispose();
    _keyword.dispose();
    _area.dispose();
    super.dispose();
  }

  // @MX:NOTE: [AUTO] SPEC-SRV-001 REQ-014: only the auto-pick's first search asks the server to judge, and only on a
  // real-call server that announces `place_relevance`. While `/v1/config` is still unknown it asks anyway (the
  // auto-pick waits for the answer and an older server ignores the field), so a late config never loses the pick.
  bool _judgeAutomatic() {
    if (_autoPicked) return false;
    if (ref.read(settingsProvider).callStartMode != CallStartMode.auto) {
      return false;
    }
    final server = currentServerInfo(ref);
    return server == null ||
        (server.realCalls && server.has('place_relevance'));
  }

  void _onState() {
    final state = _controller.value;
    setState(() => _generation++);
    // REQ-021 (PLACE-001): the result sentence once per finished search, politely.
    if (state is PlaceResults && !identical(state, _announced) && mounted) {
      _announced = state;
      SemanticsService.sendAnnouncement(
        View.of(context),
        _resultSentence(state),
        TextDirection.ltr,
        assertiveness: Assertiveness.polite,
      );
      _maybeAutoPick(state);
    }
  }

  String _resultSentence(PlaceResults state) =>
      '${state.keyword} ${state.places.length}곳을 찾았어요';

  // @MX:WARN: [AUTO] Picks a place the user did not choose; every guard below keeps the list instead.
  // @MX:REASON: REQ-019 — only the first automatic search, once, never after the user acted (here or in the
  // conversation), never while another screen covers the assistant; the rules are autoPickFor's.
  Future<void> _maybeAutoPick(PlaceResults state) async {
    if (_autoPicked || !state.automatic) return;
    if (ref.read(settingsProvider).callStartMode != CallStartMode.auto) return;
    _autoPicked = true;
    final acts = _userActs;
    final server =
        currentServerInfo(ref) ??
        await serverInfoWithin(ref, const Duration(seconds: 2));
    if (!mounted ||
        _userActs != acts ||
        !identical(_controller.value, state) ||
        !isRouteShown(context)) {
      return;
    }
    final picked = autoPickFor(
      _start,
      PlaceSearchResult(
        source: state.source,
        places: state.places,
        firstRelevance: state.firstRelevance,
      ),
      server,
      usedPosition: state.usedPosition,
    );
    if (picked != null) _choose(picked, byUser: false);
  }

  /// OD-11: auto mode counts down at once, confirm mode opens the confirm card. The summary names no place.
  void _choose(Place place, {bool byUser = true}) {
    if (byUser) _userActs++;
    final draft = _controller.draftFor(place);
    if (draft == null) return;
    // SPEC-SRV-001 REQ-012: with a call time, even a hand-picked place goes to the confirm card.
    // SPEC-SRV-002 REQ-021 (c): a place card opened by an attachment flow never counts down, even when picked by hand.
    final auto =
        ref.read(settingsProvider).callStartMode == CallStartMode.auto &&
        !_start.scheduled &&
        !draft.fromAttachment &&
        // SPEC-MEM-001 OD-8 (A): a draft that used saved facts is confirmed by hand.
        draft.memoryLines.isEmpty;
    final start = _start;
    widget.callbacks.resolve(
      summary: SummaryKind.chosePlace,
      next: auto
          ? (id, at) => CountdownPrompt(
              id: id,
              createdAt: at,
              start: AutoDialStart(
                draft: draft,
                origin: AutoDialOrigin.place,
                placeAddress: place.address,
                targetKind: start.targetKind,
              ),
              placeStart: start,
            )
          : (id, at) => ConfirmPrompt(
              id: id,
              createdAt: at,
              draft: draft,
              targetKind: start.targetKind,
              scheduleMode: start.scheduleMode,
              callAt: start.callAt,
            ),
    );
  }

  Future<void> _openDetail(Place place) async {
    _userActs++;
    final ask = await PlaceDetailSheet.show(
      context,
      place,
      source: switch (_controller.value) {
        PlaceResults(:final source) => source,
        _ => PlaceSearchSource.unknown,
      },
    );
    if (mounted && ask) _choose(place);
  }

  void _searchAgain() {
    _userActs++;
    FocusScope.of(context).unfocus();
    _controller.search(_keyword.text);
  }

  /// OD-2: the card closes first, then SCR-H02 opens over the assistant.
  void _fullList() {
    final router = GoRouter.of(context);
    final start = _start;
    widget.callbacks.resolve(summary: SummaryKind.toPlaceList);
    openAssistantPlaces(router, start);
  }

  List<Place> get _places => switch (_controller.value) {
    PlaceResults(:final places) => places,
    _ => const [],
  };

  // ChatCardHandle

  @override
  String? apply(ChatCommand command) {
    switch (command) {
      case ChatCancel():
        widget.callbacks.cancelled();
      case ChatPick(:final index) when index < _places.length:
        _choose(_places[index]);
      default:
        break;
    }
    return null;
  }

  @override
  void pause() {}

  @override
  void userActed() => _userActs++;

  @override
  List<ChatCandidate>? get candidates => switch (_controller.value) {
    PlaceResults(:final places) => [
      for (final p in places) ChatCandidate(name: p.name, callable: p.callable),
    ],
    _ => null,
  };

  @override
  int get generation => _generation;

  List<Widget> _content(ThemeData theme, PlaceSearchState state) {
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    switch (state) {
      case PlaceIdle():
        return [Text('[다시 찾기]를 누르면 후보를 찾아요', style: muted)];
      case PlaceNeedLocation():
        return [LocationConsentSheet(onContinue: _controller.acceptLocation)];
      case PlaceAskArea(:final foreverDenied):
        void searchArea() {
          if (_area.text.trim().isEmpty) return;
          _userActs++;
          FocusScope.of(context).unfocus();
          _controller.searchArea(_area.text, _keyword.text);
        }
        return [
          Text('동네 이름을 알려 주세요', style: theme.textTheme.titleSmall),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('place-area-field'),
                  controller: _area,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(hintText: '예: 망원동'),
                  onSubmitted: (_) => searchArea(),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              FilledButton(
                key: const Key('place-area-search'),
                onPressed: searchArea,
                child: const Text('찾기'),
              ),
            ],
          ),
          if (foreverDenied) Text('설정에서 위치 권한을 켜면 근처를 찾을 수 있어요', style: muted),
        ];
      case PlaceLoading(:final keyword):
        return [
          Text(
            '${withObjectParticle(keyword)} 찾는 중이에요',
            style: theme.textTheme.titleSmall,
          ),
        ];
      case PlaceFailed(:final unavailable):
        return [
          Text(
            unavailable ? '지금은 장소 찾기를 쓸 수 없어요' : '장소를 찾지 못했어요. 잠시 뒤 다시 시도해 주세요',
            style: theme.textTheme.bodyLarge,
          ),
        ];
      case PlaceResults(:final places) when places.isEmpty:
        return [Text('조건에 맞는 곳을 찾지 못했어요', style: theme.textTheme.bodyLarge)];
      case PlaceResults(:final places, :final source):
        final firstCallable = places.where((p) => p.callable).firstOrNull;
        return [
          Text(_resultSentence(state), style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpace.sm),
          for (final (index, place) in places.indexed)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(
                    top: AppSpace.md,
                    right: AppSpace.sm,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.sm,
                        vertical: AppSpace.xs,
                      ),
                      child: Text(
                        '${index + 1}번',
                        key: Key('chat-place-number-${index + 1}'),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: PlaceCard(
                    place: place,
                    highlighted: identical(place, firstCallable),
                    nearest: index == 0 && place.distanceM != null,
                    onDetail: () => _openDetail(place),
                    onCall: place.callable ? () => _choose(place) : null,
                  ),
                ),
                // SPEC-INTG-001 REQ-011: each candidate opens in the chosen map app.
                IconButton(
                  key: Key('chat-place-map-${index + 1}'),
                  tooltip: '지도에서 보기',
                  icon: const Icon(Icons.map_outlined),
                  onPressed: () => openPlaceInMap(ref, place, source),
                ),
              ],
            ),
          if (switch (source) {
                PlaceSearchSource.kakao => '장소 정보는 카카오 로컬 검색 결과예요',
                PlaceSearchSource.simulated => '연습용 장소예요. 실제 가게가 아니에요',
                PlaceSearchSource.unknown => null,
              }
              case final line?)
            Text(line, style: muted),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _userActs++,
      child: KolbiChatCard(
        key: const Key('chat-places'),
        title: '이 중에서 골라 주세요. 번호로 말해도 돼요',
        status: Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('place-search-field'),
                controller: _keyword,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(hintText: '어디에 전화할까요?'),
                onChanged: (_) => _userActs++,
                onSubmitted: (_) => _searchAgain(),
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            OutlinedButton(
              key: const Key('place-search-again'),
              onPressed: _searchAgain,
              child: const Text('다시 찾기'),
            ),
          ],
        ),
        body: ValueListenableBuilder<PlaceSearchState>(
          valueListenable: _controller,
          builder: (context, state, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _content(theme, state),
          ),
        ),
        actions: [
          OutlinedButton(
            key: const Key('chat-places-full'),
            onPressed: _fullList,
            child: const Text('목록 크게 보기'),
          ),
          TextButton(
            key: const Key('chat-places-cancel'),
            onPressed: widget.callbacks.cancelled,
            child: const Text('취소'),
          ),
        ],
      ),
    );
  }
}
