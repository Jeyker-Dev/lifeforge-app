/// Why a planned area did not get its planned time during a week (S4).
enum NeglectReason {
  noTime('no_time'),
  forgot('forgot'),
  unrealisticPlan('unrealistic_plan'),
  other('other');

  const NeglectReason(this.wireName);

  /// Value exchanged with the API.
  final String wireName;

  static NeglectReason fromWireName(String value) =>
      NeglectReason.values.firstWhere((reason) => reason.wireName == value);
}

/// An area flagged as neglected during a weekly review, with its reason.
class NeglectedArea {
  const NeglectedArea({required this.areaId, required this.reason});

  factory NeglectedArea.fromJson(Map<String, dynamic> json) => NeglectedArea(
    areaId: json['area_id'] as String,
    reason: NeglectReason.fromWireName(json['reason'] as String),
  );

  final String areaId;
  final NeglectReason reason;

  Map<String, dynamic> toJson() => {
    'area_id': areaId,
    'reason': reason.wireName,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NeglectedArea &&
          areaId == other.areaId &&
          reason == other.reason;

  @override
  int get hashCode => Object.hash(areaId, reason);
}

/// A saved weekly review: one per user and week (S2).
class WeeklyReview {
  const WeeklyReview({
    required this.id,
    required this.weekStart,
    required this.neglectedAreas,
    required this.updatedAt,
    this.lesson,
    this.deletedAt,
    this.serverUpdatedAt,
    this.pendingSync = false,
  });

  final String id;

  /// Monday of the reviewed week, as a UTC midnight calendar date.
  final DateTime weekStart;
  final List<NeglectedArea> neglectedAreas;
  final String? lesson;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? serverUpdatedAt;

  /// True when the review has a pending entry in the local sync outbox.
  final bool pendingSync;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WeeklyReview &&
          id == other.id &&
          weekStart == other.weekStart &&
          _listEquals(neglectedAreas, other.neglectedAreas) &&
          lesson == other.lesson &&
          updatedAt == other.updatedAt &&
          deletedAt == other.deletedAt &&
          serverUpdatedAt == other.serverUpdatedAt &&
          pendingSync == other.pendingSync;

  @override
  int get hashCode => Object.hash(
    id,
    weekStart,
    Object.hashAll(neglectedAreas),
    lesson,
    updatedAt,
    deletedAt,
    serverUpdatedAt,
    pendingSync,
  );

  static bool _listEquals(List<NeglectedArea> a, List<NeglectedArea> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
