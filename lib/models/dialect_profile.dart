enum DialectRegion {
  standard('standard', '표준어'),
  chungcheong('chungcheong', '충청권'),
  gyeongsang('gyeongsang', '경상권'),
  jeolla('jeolla', '전라권'),
  jeju('jeju', '제주권'),
  gangwon('gangwon', '강원권');

  final String code;
  final String displayName;

  const DialectRegion(this.code, this.displayName);

  static DialectRegion fromCode(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return DialectRegion.standard;
    }
    final normalized = raw.trim().toLowerCase();
    for (final region in DialectRegion.values) {
      if (region.code == normalized || region.displayName == raw.trim()) {
        return region;
      }
    }
    if (normalized.contains('충청')) return DialectRegion.chungcheong;
    if (normalized.contains('경상')) return DialectRegion.gyeongsang;
    if (normalized.contains('전라')) return DialectRegion.jeolla;
    if (normalized.contains('제주')) return DialectRegion.jeju;
    if (normalized.contains('강원')) return DialectRegion.gangwon;
    return DialectRegion.standard;
  }
}

class SpeechCandidate {
  final String text;
  final double confidence;

  const SpeechCandidate({
    required this.text,
    this.confidence = -1.0,
  });
}

class DialectProfile {
  static const int productionThreshold = 50;
  static const int testThreshold = 3;
  static const int activationThreshold = testThreshold;
  static const double minDominanceRatio = 0.6;

  final Map<DialectRegion, int> regionCounts;
  final DialectRegion? lockedRegion;
  final Map<DialectRegion, List<String>> learnedExpressions;

  const DialectProfile({
    required this.regionCounts,
    this.lockedRegion,
    required this.learnedExpressions,
  });

  factory DialectProfile.empty() {
    return const DialectProfile(
      regionCounts: {},
      lockedRegion: null,
      learnedExpressions: {},
    );
  }

  bool get isSpecialized => lockedRegion != null;

  int countFor(DialectRegion region) => regionCounts[region] ?? 0;

  int get totalDialectCount {
    int total = 0;
    for (final entry in regionCounts.entries) {
      if (entry.key == DialectRegion.standard) continue;
      total += entry.value;
    }
    return total;
  }

  double dominanceRatioFor(DialectRegion region) {
    final total = totalDialectCount;
    if (total == 0) return 0.0;
    return countFor(region) / total;
  }

  List<String> expressionsFor(DialectRegion region) =>
      learnedExpressions[region] ?? const [];

  DialectRegion? get leadingRegion {
    DialectRegion? best;
    int maxCount = 0;
    for (final entry in regionCounts.entries) {
      if (entry.key == DialectRegion.standard) continue;
      if (entry.value > maxCount) {
        maxCount = entry.value;
        best = entry.key;
      }
    }
    return best;
  }

  int get leadingCount {
    final leader = leadingRegion;
    return leader == null ? 0 : countFor(leader);
  }

  Map<String, dynamic> toJson() {
    return {
      'regionCounts': {
        for (final e in regionCounts.entries) e.key.code: e.value,
      },
      'lockedRegion': lockedRegion?.code,
      'learnedExpressions': {
        for (final e in learnedExpressions.entries) e.key.code: e.value,
      },
    };
  }

  factory DialectProfile.fromJson(Map<String, dynamic> json) {
    final rawCounts = json['regionCounts'] as Map<String, dynamic>? ?? {};
    final counts = <DialectRegion, int>{};
    for (final entry in rawCounts.entries) {
      final region = DialectRegion.fromCode(entry.key);
      if (region != DialectRegion.standard) {
        counts[region] = (entry.value as num?)?.toInt() ?? 0;
      }
    }

    final rawExpressions =
        json['learnedExpressions'] as Map<String, dynamic>? ?? {};
    final expressions = <DialectRegion, List<String>>{};
    for (final entry in rawExpressions.entries) {
      final region = DialectRegion.fromCode(entry.key);
      if (region != DialectRegion.standard && entry.value is List) {
        expressions[region] =
            (entry.value as List).map((e) => e.toString()).toList();
      }
    }

    final rawLocked = json['lockedRegion']?.toString();
    final parsedLocked =
    rawLocked == null ? null : DialectRegion.fromCode(rawLocked);

    return DialectProfile(
      regionCounts: counts,
      lockedRegion:
      parsedLocked == DialectRegion.standard ? null : parsedLocked,
      learnedExpressions: expressions,
    );
  }
}