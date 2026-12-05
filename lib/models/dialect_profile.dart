// ==================== [구간 시작: 방언 권역 열거형 (DialectRegion)] ====================
// [역할] 표준어 및 5대 방언 권역(충청·경상·전라·제주·강원)을 코드값과 한글 표시명으로 묶어 정의
// [이론] (2장: final 필드와 const 생성자), (7장: MVVM Model)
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

  // -------------------- [문자열 → 권역 Enum 변환 함수] --------------------
  // [역할] CLOVA AI 응답이나 저장소 JSON의 문자열을 안전한 DialectRegion 열거형으로 변환
  // [이론] (2장: Nullable 매개변수 String?, for-in 반복문), (9장: 객체 생성 없이 클래스명으로 호출하는 static 메서드)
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
// ==================== [구간 끝: DialectRegion] ====================

// ==================== [구간 시작: STT 다중 후보군 모델 (SpeechCandidate)] ====================
// [역할] 안드로이드 STT(speech_to_text)가 반환하는 대체 후보 문장(alternates)과 신뢰도를 묶어 AI 서비스에 전달
// [이론] (2장: Model Class, Named Parameters + required + 기본값), (9장: STT 인식 결과 모델링)
class SpeechCandidate {
  final String text;
  final double confidence;

  const SpeechCandidate({
    required this.text,
    this.confidence = -1.0,
  });
}
// ==================== [구간 끝: SpeechCandidate] ====================

// ==================== [구간 시작: 세션 방언 학습·특화 프로필 모델 (DialectProfile)] ====================
// [역할] 현재 손님(1회 예매 세션)의 권역별 사투리 누적 횟수, 특징 사투리 감지 여부, 확정된 특화 권역(lockedRegion), 수집 표현을 보관
// [이론] (2장: Model Class, static const, 컬렉션 Map/List/Set), (4장: 원본 상태 vs 파생값), (6장: JSON 직렬화/역직렬화)
class DialectProfile {
  // -------------------- [특화 활성화 기준 상수 구간] --------------------
  // [역할] 특징 사투리(2회) / 애매 사투리(3회) 차등 임계치 및 최소 우세 비율(60%) 정의
  // [이론] (2장: static const — 클래스 수준의 컴파일 타임 상수)
  /// 지역 특징이 뚜렷한 사투리 감지 시 활성화 기준 (2회)
  static const int distinctiveThreshold = 2;

  /// 애매한 사투리만 감지된 경우 활성화 기준 (3회)
  static const int ambiguousThreshold = 3;

  /// 기본(최대) 기준치 호환 상수
  static const int activationThreshold = ambiguousThreshold;
  static const double minDominanceRatio = 0.6;

  // -------------------- [원본 상태 필드 및 생성자 구간] --------------------
  // [역할] 권역별 누적 횟수(Map), 확정 권역(Nullable), 수집 표현 목록(Map<권역, List>), 특징 감지 권역 집합(Set) 보관
  // [이론] (2장: 제네릭 컬렉션 Map<K,V>, List<T>, Set<T>, Nullable 타입 DialectRegion?, const 생성자 + 기본값)
  final Map<DialectRegion, int> regionCounts;
  final DialectRegion? lockedRegion;
  final Map<DialectRegion, List<String>> learnedExpressions;
  final Set<DialectRegion> distinctiveRegions;

  const DialectProfile({
    required this.regionCounts,
    this.lockedRegion,
    required this.learnedExpressions,
    this.distinctiveRegions = const {},
  });

  // [역할] 새 손님 시작 또는 예매 완료 후 초기화 시 빈 프로필 생성
  // [이론] (6장: factory 생성자 — 초기 빈 객체를 반환)
  factory DialectProfile.empty() {
    return const DialectProfile(
      regionCounts: {},
      lockedRegion: null,
      learnedExpressions: {},
      distinctiveRegions: {},
    );
  }

  // -------------------- [파생값 계산 Getter 및 조회 메서드 구간] --------------------
  // [역할] 원본 데이터(regionCounts, lockedRegion 등)로부터 특화 여부, 필요 임계치(2회/3회), 우세 권역·비중을 동적으로 계산
  // [이론] (2장: Getter, 화살표 함수 =>, Null 병합 ??, for-in), (4장: 원본 상태에 중복 저장하지 않고 계산하는 파생값)
  bool get isSpecialized => lockedRegion != null;

  int countFor(DialectRegion region) => regionCounts[region] ?? 0;

  bool hasDistinctiveFeature(DialectRegion region) =>
      distinctiveRegions.contains(region);

  // [역할] 해당 권역에서 특징 사투리가 1회라도 감지되었으면 2회, 아니면 3회 기준 반환
  int requiredThresholdFor(DialectRegion region) {
    return hasDistinctiveFeature(region)
        ? distinctiveThreshold
        : ambiguousThreshold;
  }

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

  int get leadingRequiredThreshold {
    final leader = leadingRegion;
    return leader == null ? ambiguousThreshold : requiredThresholdFor(leader);
  }

  // -------------------- [JSON 직렬화(toJson) / 역직렬화(fromJson) 구간] --------------------
  // [역할] shared_preferences(로컬 저장소)에 JSON 문자열로 저장하기 위해 객체를 Map<String, dynamic>으로 변환
  // [이론] (3장/6장: Collection for 문법, Iterable.map + toList()), (5장: jsonEncode 입력용 Map 생성), (2장: Null-aware ?.)
  Map<String, dynamic> toJson() {
    return {
      'regionCounts': {
        for (final e in regionCounts.entries) e.key.code: e.value,
      },
      'lockedRegion': lockedRegion?.code,
      'learnedExpressions': {
        for (final e in learnedExpressions.entries) e.key.code: e.value,
      },
      'distinctiveRegions': distinctiveRegions.map((r) => r.code).toList(),
    };
  }

  // [역할] 로컬 저장소에서 jsonDecode로 읽어온 Map을 DialectProfile 모델 객체로 복원
  // [이론] (5장: 타입 캐스팅 as Map<String, dynamic>?), (6장: factory fromJson, List.map + toList(), ?? 기본값 처리)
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

    final rawDistinctive = json['distinctiveRegions'] as List<dynamic>? ?? [];
    final distinctive = <DialectRegion>{};
    for (final item in rawDistinctive) {
      final region = DialectRegion.fromCode(item.toString());
      if (region != DialectRegion.standard) {
        distinctive.add(region);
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
      distinctiveRegions: distinctive,
    );
  }
}
// ==================== [구간 끝: DialectProfile] ====================