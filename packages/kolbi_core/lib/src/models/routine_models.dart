import 'package:meta/meta.dart';

/// SPEC-ROUTINE-001 design.md D1.1: how often a routine fires.
enum RoutineFreq { daily, weekly, monthly }

final _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

/// When a routine fires, on the Seoul wall clock (OD-6).
@immutable
class RoutineSchedule {
  RoutineSchedule({
    required this.freq,
    required this.time,
    List<int> weekdays = const [],
    this.dayOfMonth,
    this.tz = 'Asia/Seoul',
  }) : weekdays = freq == RoutineFreq.weekly
           ? List.unmodifiable({...weekdays}.toList()..sort())
           : const [];

  /// Null when [json] is not a schedule this app understands (REQ-013).
  static RoutineSchedule? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final freq = RoutineFreq.values
        .where((f) => f.name == json['freq'])
        .firstOrNull;
    final time = json['time'];
    if (freq == null || time is! String || !_time.hasMatch(time)) return null;
    final tz = json['tz'] ?? 'Asia/Seoul';
    if (tz != 'Asia/Seoul') return null;
    switch (freq) {
      case RoutineFreq.daily:
        return RoutineSchedule(freq: freq, time: time);
      case RoutineFreq.weekly:
        final days = json['weekdays'];
        if (days is! List || days.isEmpty) return null;
        if (days.any((d) => d is! int || d < 1 || d > 7)) return null;
        return RoutineSchedule(
          freq: freq,
          time: time,
          weekdays: days.cast<int>(),
        );
      case RoutineFreq.monthly:
        final day = json['dayOfMonth'];
        if (day is! int || day < 1 || day > 31) return null;
        return RoutineSchedule(freq: freq, time: time, dayOfMonth: day);
    }
  }

  final RoutineFreq freq;

  /// "HH:mm".
  final String time;

  /// ISO weekdays 1 (Mon) to 7 (Sun), sorted and unique; empty unless weekly.
  final List<int> weekdays;

  /// 1 to 31, monthly only.
  final int? dayOfMonth;
  final String tz;

  int get hour => int.parse(time.substring(0, 2));
  int get minute => int.parse(time.substring(3, 5));

  Map<String, Object?> toJson() => {
    'freq': freq.name,
    'time': time,
    if (freq == RoutineFreq.weekly) 'weekdays': weekdays,
    if (freq == RoutineFreq.monthly) 'dayOfMonth': dayOfMonth,
    'tz': tz,
  };

  @override
  bool operator ==(Object other) =>
      other is RoutineSchedule &&
      other.freq == freq &&
      other.time == time &&
      _sameList(other.weekdays, weekdays) &&
      other.dayOfMonth == dayOfMonth &&
      other.tz == tz;

  @override
  int get hashCode =>
      Object.hash(freq, time, Object.hashAll(weekdays), dayOfMonth, tz);

  @override
  String toString() => 'RoutineSchedule(${toJson()})';
}

bool _sameList(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// One reminder routine from `/v1/routines` (design.md D1.1).
@immutable
class Routine {
  const Routine({
    required this.id,
    required this.title,
    required this.schedule,
    required this.openUrl,
    required this.enabled,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    this.kind = 'reminder',
  });

  /// Null for anything this app cannot read; never throws (REQ-013). Unknown fields are ignored.
  static Routine? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final title = json['title'];
    final kind = json['kind'] ?? 'reminder';
    final schedule = RoutineSchedule.tryFromJson(json['schedule']);
    final openUrl = json['openUrl'];
    final enabled = json['enabled'];
    final version = json['version'];
    final createdAt = _date(json['createdAt']);
    final updatedAt = _date(json['updatedAt']);
    if (id is! String || id.isEmpty || title is! String || kind != 'reminder') {
      return null;
    }
    if (schedule == null || (openUrl != null && openUrl is! String)) {
      return null;
    }
    if (enabled is! bool || version is! int) return null;
    if (createdAt == null || updatedAt == null) return null;
    return Routine(
      id: id,
      title: title,
      schedule: schedule,
      openUrl: openUrl as String?,
      enabled: enabled,
      createdAt: createdAt,
      updatedAt: updatedAt,
      version: version,
    );
  }

  /// `{routines: [...]}`, skipping entries this app cannot read.
  static List<Routine> listFromJson(Object? json) {
    final list = json is Map ? json['routines'] : null;
    if (list is! List) return const [];
    return list.map(tryFromJson).nonNulls.toList(growable: false);
  }

  final String id;
  final String kind;
  final String title;
  final RoutineSchedule schedule;
  final String? openUrl;
  final bool enabled;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind,
    'title': title,
    'schedule': schedule.toJson(),
    'openUrl': openUrl,
    'enabled': enabled,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'version': version,
  };

  Routine copyWith({
    String? title,
    RoutineSchedule? schedule,
    String? openUrl,
    bool clearOpenUrl = false,
    bool? enabled,
    int? version,
    DateTime? updatedAt,
  }) => Routine(
    id: id,
    title: title ?? this.title,
    schedule: schedule ?? this.schedule,
    openUrl: clearOpenUrl ? null : (openUrl ?? this.openUrl),
    enabled: enabled ?? this.enabled,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    version: version ?? this.version,
  );
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toUtc() : null;

/// `POST /v1/routines` input: what the routine sheet (SCR-H06) or the assistant fills in.
@immutable
class RoutineDraft {
  const RoutineDraft({
    required this.title,
    required this.schedule,
    this.openUrl,
  });

  final String title;
  final RoutineSchedule schedule;

  /// Null = no address (the reminder then opens the routine screen).
  final String? openUrl;

  Map<String, Object?> toJson() => {
    'title': title,
    'schedule': schedule.toJson(),
    'openUrl': openUrl,
  };
}

/// `POST /v1/routines/:id`: only the fields to change; [clearOpenUrl] sends `openUrl: null`.
@immutable
class RoutinePatch {
  const RoutinePatch({
    this.title,
    this.schedule,
    this.openUrl,
    this.clearOpenUrl = false,
  });

  final String? title;
  final RoutineSchedule? schedule;
  final String? openUrl;
  final bool clearOpenUrl;

  Map<String, Object?> toJson() => {
    'title': ?title,
    if (schedule case final s?) 'schedule': s.toJson(),
    if (clearOpenUrl)
      'openUrl': null
    else if (openUrl != null)
      'openUrl': openUrl,
  };
}
