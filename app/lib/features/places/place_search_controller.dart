import 'package:flutter/foundation.dart';
import 'package:kolbi_core/kolbi_core.dart';

import 'location/location_reader.dart';

/// What place selection shows (SPEC-PLACE-001 plan.md A.3). Positions are never part of a state (REQ-017).
sealed class PlaceSearchState {
  const PlaceSearchState();
}

/// No search yet: the search term is empty and the field waits for the user.
class PlaceIdle extends PlaceSearchState {
  const PlaceIdle();
}

class PlaceLoading extends PlaceSearchState {
  const PlaceLoading(this.keyword);
  final String keyword;
}

/// Candidates arrived (possibly none).
class PlaceResults extends PlaceSearchState {
  const PlaceResults(
    this.keyword,
    this.source,
    this.places, {
    this.automatic = false,
    this.usedPosition = false,
    this.firstRelevance,
  });
  final String keyword;
  final PlaceSearchSource source;
  final List<Place> places;

  /// The screen's first search (on opening, or right after the location notice's [계속]); only its results
  /// may be auto-picked (SPEC-AUTOPILOT-001 REQ-006).
  final bool automatic;

  /// The search was near the device position (REQ-007 rule 4 (a)); the position itself is never kept.
  final bool usedPosition;

  /// The server's judgement of the first callable place, when this search asked for it (SPEC-SRV-001 REQ-013).
  final PlaceRelevance? firstRelevance;

  bool get anyCallable => places.any((place) => place.callable);
}

/// The search failed; [unavailable] is the server's 503 (place search switched off, OD-2).
class PlaceFailed extends PlaceSearchState {
  const PlaceFailed(this.keyword, {this.unavailable = false});
  final String keyword;
  final bool unavailable;
}

/// A "근처" request before the OS dialog: the purpose notice with [계속] (REQ-016).
class PlaceNeedLocation extends PlaceSearchState {
  const PlaceNeedLocation();
}

/// No position: the user types a neighbourhood instead (F-REQ-06). [foreverDenied] adds the settings hint.
class PlaceAskArea extends PlaceSearchState {
  const PlaceAskArea({this.foreverDenied = false});
  final bool foreverDenied;
}

/// Runs the searches of one place selection screen. Results live only in this object (REQ-004).
class PlaceSearchController extends ValueNotifier<PlaceSearchState> {
  PlaceSearchController({
    required this.repository,
    required this.location,
    required this.start,
    this.judgeAutomatic,
  }) : super(const PlaceIdle());

  /// Asked at each automatic search: whether to send `judgeFirst` (SPEC-SRV-001 REQ-014). Null never asks.
  final bool Function()? judgeAutomatic;

  final PlacesRepository repository;
  final LocationReader location;
  final PlaceSearchStart start;

  static const _readLimit = Duration(seconds: 10);

  /// Bumped on every search, so a late answer for an older search (or after dispose) is ignored.
  int _generation = 0;
  bool _disposed = false;
  String _lastKeyword = '';

  /// Whether the last search used a position; [retry] then reads a fresh one instead of keeping it.
  bool _lastUsedPosition = false;

  /// The first search, from the request (REQ-010). An empty term searches nothing. Only a "근처" request
  /// touches the location, and only after the purpose notice when the OS has not asked yet (REQ-016, REQ-017).
  Future<void> begin() async {
    if (start.keyword.trim().isEmpty) return;
    if (!start.nearby) {
      await search(start.keyword, automatic: true);
      return;
    }
    final generation = _generation;
    final access = await location.access();
    if (_disposed || generation != _generation) return;
    await _afterAccess(access, asked: false);
  }

  /// [계속] on the purpose notice: the OS dialog, then one reading.
  Future<void> acceptLocation() async {
    final generation = _generation;
    final access = await location.request();
    if (_disposed || generation != _generation) return;
    await _afterAccess(access, asked: true);
  }

  Future<void> _afterAccess(
    LocationAccess access, {
    required bool asked,
  }) async {
    switch (access) {
      case LocationAccess.notDetermined when !asked:
        value = const PlaceNeedLocation();
      case LocationAccess.granted:
        await _searchNearby(start.keyword, automatic: true);
      case LocationAccess.deniedForever:
        value = const PlaceAskArea(foreverDenied: true);
      case _:
        value = const PlaceAskArea();
    }
  }

  /// One rough position for one search; a failure or more than 10 s reads as "no position".
  Future<void> _searchNearby(String keyword, {bool automatic = false}) async {
    final generation = ++_generation;
    value = PlaceLoading(keyword.trim());
    ({double lat, double lng})? position;
    try {
      position = await location
          .readOnce(timeLimit: _readLimit)
          .timeout(_readLimit, onTimeout: () => null);
    } catch (_) {
      position = null;
    }
    if (_disposed || generation != _generation) return;
    if (position == null) {
      value = const PlaceAskArea();
      return;
    }
    await search(keyword, near: position, automatic: automatic);
  }

  /// [찾기] on the neighbourhood field: "{동네} {검색어}", without a position.
  Future<void> searchArea(String area, String keyword) =>
      search('${area.trim()} ${keyword.trim()}');

  Future<void> openSettings() => location.openSettings();

  /// [다시 시도]: the last search again (with a fresh position when it had one).
  void retry() =>
      _lastUsedPosition ? _searchNearby(_lastKeyword) : search(_lastKeyword);

  /// [automatic] marks the first search only; [searchArea], [retry] and [다시 찾기] never pass it.
  Future<void> search(
    String keyword, {
    ({double lat, double lng})? near,
    bool automatic = false,
  }) async {
    final query = keyword.trim();
    if (query.isEmpty) return;
    _lastKeyword = query;
    _lastUsedPosition = near != null;
    final generation = ++_generation;
    value = PlaceLoading(query);
    PlaceSearchState next;
    try {
      final judge = automatic && (judgeAutomatic?.call() ?? false);
      final result = await repository.search(
        query,
        near: near,
        judgeFirst: judge,
      );
      next = PlaceResults(
        query,
        result.source,
        result.places,
        automatic: automatic,
        usedPosition: near != null,
        firstRelevance: result.firstRelevance,
      );
    } on ApiException catch (error) {
      next = PlaceFailed(query, unavailable: error.statusCode == 503);
    } catch (_) {
      next = PlaceFailed(query);
    }
    if (_disposed || generation != _generation) return;
    value = next;
  }

  /// The plan card draft for [place]: the intake draft with only the target, number and source replaced
  /// (design.md D5). Null for a place that cannot be called (REQ-013).
  PlanDraft? draftFor(Place place) {
    if (!place.callable) return null;
    final draft = start.draft;
    return PlanDraft(
      goal: draft.goal,
      targetName: place.name,
      phoneNumber: place.phoneNumber,
      conditions: draft.conditions,
      context: draft.context,
      language: draft.language,
      phoneSource: PhoneSource.search,
      source: draft.source,
      // SPEC-SRV-002 REQ-021: a place chosen in an attachment flow keeps the mark (screen memory only).
      fromAttachment: draft.fromAttachment,
      // SPEC-MEM-001 OD-8: the "기억" lines stay on the draft, so the confirm card still shows them.
      memoryLines: draft.memoryLines,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
