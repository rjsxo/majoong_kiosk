// [역할] JSON 변환(dart:convert), 기기 로컬 저장소 플러그인(shared_preferences), 방언 모델 불러오기
// [이론] (2장: Dart SDK / 외부 package import), (5장: jsonDecode·jsonEncode), (9장: Plugin — Platform Channel로 OS 로컬 저장소 연결)
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/dialect_profile.dart';

// ==================== [구간 시작: 지역 방언 프로필 로컬 저장소 (DialectProfileRepository)] ====================
// [역할] 세션 중 감지된 방언 학습 데이터(DialectProfile)를 shared_preferences에 JSON 문자열로 저장·조회·누적·초기화
// [이론] (7장: MVVM의 Repository 계층 — 저장 방식을 숨겨 ViewModel은 DialectProfile 모델만 다룸), (10장 비교: 클라우드 Firestore 대신 단일 기기 로컬 저장소 사용, 추후 구현체만 교체 가능)
class DialectProfileRepository {
  // -------------------- [내부 상수 선언 구간] --------------------
  // [역할] 저장소 키 이름과 권역별 최대 보관 표현 개수(15개)를 파일 내부 전용 상수로 고정
  // [이론] (2장: static const 클래스 상수, _private — library 단위 접근 제한)
  static const String _storageKey = 'majoong_dialect_profile_v2';
  static const int _maxStoredExpressions = 15;

  // -------------------- [프로필 불러오기 구간 (loadProfile)] --------------------
  // [역할] 기기 저장소에서 JSON 문자열을 읽어 DialectProfile 객체로 복원 (데이터 없거나 오류 시 빈 프로필 반환)
  // [이론] (5장: Future/async/await, try/catch 예외 처리, jsonDecode + as Map<String, dynamic> 타입 캐스팅), (6장: fromJson 모델 객체 변환), (2장: Nullable String? 검사)
  Future<DialectProfile> loadProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) {
        return DialectProfile.empty();
      }
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return DialectProfile.fromJson(decoded);
    } catch (_) {
      return DialectProfile.empty();
    }
  }

  // -------------------- [방언 감지 누적 및 특화 판정 구간 (recordDialectObservation)] --------------------
  // [역할] 감지된 사투리 권역·표현·특징 여부를 기존 프로필에 누적하고, 차등 임계치(특징 2회 / 애매 3회) 및 우세 비율(60% 이상) 충족 시 특화 권역(lockedRegion) 확정
  // [이론] (2장: Named Parameters + required + Nullable String? + 기본값, Map/Set/List 복사, for-in, ??, ?.), (3장/6장: Collection for 문법), (4장: 불변 모델 갱신 — 새 객체 생성 후 반환)
  Future<DialectProfile> recordDialectObservation({
    required DialectRegion region,
    String? expression,
    bool isDistinctive = false,
  }) async {
    final current = await loadProfile();
    if (region == DialectRegion.standard) {
      return current;
    }

    // [역할] 기존 권역별 누적 횟수 Map을 복사한 뒤 현재 감지 권역 횟수 +1
    final nextCounts = Map<DialectRegion, int>.from(current.regionCounts);
    final updatedCount = (nextCounts[region] ?? 0) + 1;
    nextCounts[region] = updatedCount;

    // [역할] 지역 고유 특징 사투리(distinctive)가 감지된 권역을 Set에 기록 (2회 기준 적용 대상)
    final nextDistinctive = Set<DialectRegion>.from(current.distinctiveRegions);
    if (isDistinctive) {
      nextDistinctive.add(region);
    }

    // [역할] 권역별 실제 수집 표현 목록을 복사하고 중복 없이 최대 15개까지 유지 (초과 시 가장 오래된 항목 제거)
    final nextExpressions = <DialectRegion, List<String>>{
      for (final entry in current.learnedExpressions.entries)
        entry.key: List<String>.from(entry.value),
    };

    final cleanedExpr = expression?.trim() ?? '';
    if (cleanedExpr.isNotEmpty) {
      final list = nextExpressions.putIfAbsent(region, () => <String>[]);
      if (!list.contains(cleanedExpr)) {
        list.add(cleanedExpr);
        if (list.length > _maxStoredExpressions) {
          list.removeAt(0);
        }
      }
    }

    // [역할] 전체 방언 누적 횟수 대비 현재 권역의 우세 비중(dominanceRatio) 계산
    int totalDialectCount = 0;
    for (final entry in nextCounts.entries) {
      if (entry.key == DialectRegion.standard) continue;
      totalDialectCount += entry.value;
    }

    final dominanceRatio =
    totalDialectCount == 0 ? 0.0 : updatedCount / totalDialectCount;

    // [역할] 특징 사투리 감지 시 2회, 애매한 사투리만 감지 시 3회 임계치 적용 후 우세 비중 60% 이상이면 특화 모드(lockedRegion) 확정
    final requiredThreshold = nextDistinctive.contains(region)
        ? DialectProfile.distinctiveThreshold
        : DialectProfile.ambiguousThreshold;

    DialectRegion? nextLocked = current.lockedRegion;
    if (nextLocked == null &&
        updatedCount >= requiredThreshold &&
        dominanceRatio >= DialectProfile.minDominanceRatio) {
      nextLocked = region;
    }

    final updated = DialectProfile(
      regionCounts: nextCounts,
      lockedRegion: nextLocked,
      learnedExpressions: nextExpressions,
      distinctiveRegions: nextDistinctive,
    );

    await _saveProfile(updated);
    return updated;
  }

  // -------------------- [프로필 초기화 구간 (resetProfile)] --------------------
  // [역할] 새 손님 시작, 예매 완료(resetToIdle), 상단 배지 길게 누르기 시 저장된 방언 데이터를 삭제하고 빈 프로필 반환
  // [이론] (5장: Future/async/await, try/catch), (11장: AI 근거·세션 상태 초기화 원칙 — 이전 손님의 특화가 다음 손님에게 남지 않도록 폐기)
  Future<DialectProfile> resetProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
    } catch (_) {}
    return DialectProfile.empty();
  }

  // -------------------- [프로필 직렬화 및 저장 헬퍼 구간 (_saveProfile)] --------------------
  // [역할] DialectProfile 객체를 toJson() → jsonEncode()로 JSON 문자열로 변환해 기기 저장소에 영구 기록
  // [이론] (2장: _private 내부 전용 메서드), (5장: Future<void> 반환형, jsonEncode — Dart Map → JSON String 직렬화)
  Future<void> _saveProfile(DialectProfile profile) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(profile.toJson()));
    } catch (_) {}
  }
}
// ==================== [구간 끝: DialectProfileRepository] ====================