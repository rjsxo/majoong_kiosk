// [역할] JSON 인코딩·디코딩(dart:convert), 디버그 로그(foundation), HTTP 통신(http), 방언·상태 모델 불러오기
// [이론] (2장: Dart SDK / Flutter SDK / 외부 package / 로컬 파일 import), (5장: import ... as http 별칭 — 출처 명시 및 이름 충돌 방지)
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/dialect_profile.dart';
import '../models/kiosk_state_data.dart';

// ==================== [구간 시작: 방언 음운 보정 힌트 내부 모델 (_CorrectionHint)] ====================
// [역할] STT 오인식 단어를 원형 사투리로 복원한 문장(text)과 해당 권역(region)을 묶어 CLOVA 요청에 첨부
// [이론] (2장: _private — 클래스가 아닌 library(.dart 파일) 단위 접근 제한), (2장: Model Class, final 필드, const 생성자, Named Parameters + required)
class _CorrectionHint {
  final String text;
  final DialectRegion region;

  const _CorrectionHint({
    required this.text,
    required this.region,
  });
}
// ==================== [구간 끝: _CorrectionHint] ====================

// ==================== [구간 시작: CLOVA AI 발화 분석·방언 보정·로컬 백업 서비스 (ClovaAiService)] ====================
// [역할] ① STT 다중 후보군 음운 보정 ② 근거 데이터(시간표·좌석·날짜) 주입 프롬프트 생성 ③ CLOVA Studio(HCX-003) HTTP POST 호출 및 JSON 파싱 ④ 장애 시 오프라인 백업 파서 실행
// [이론] (5장: HTTP POST + JSON + API 키 주입), (6장: statusCode·timeout·모델 변환), (7장: MVVM의 Service 계층), (11장: 근거 포함 프롬프트 Grounding + 구조화된 JSON 출력)
class ClovaAiService {
  // -------------------- [API 키·엔드포인트 및 좌석 속성 상수 구간] --------------------
  // [역할] 실행 시 --dart-define-from-file=api_keys.json으로 CLOVA API 키를 주입받고, 호출 URL과 좌석 위치 속성을 상수로 정의
  // [이론] (2장: static const 클래스 상수, _private), (5장: String.fromEnvironment API 키 주입 — 코드 하드코딩 방지, Chat Completions POST 엔드포인트), (11장: 직접 호출 vs Firebase AI Logic 비교 / 좌석 속성 근거 데이터)
  static const String _clovaApiKey = String.fromEnvironment('CLOVA_API_KEY');
  static const String _endpoint =
      'https://clovastudio.stream.ntruss.com/testapp/v1/chat-completions/HCX-003';

  static const Map<String, String> _seatAttributeMap = {
    '3': '3번(앞쪽·창가)',
    '4': '4번(앞쪽·통로)',
    '7': '7번(뒤쪽·창가)',
    '8': '8번(뒤쪽·통로)',
  };

  // -------------------- [문맥별 STT 음운 오인식 보정 사전 구간] --------------------
  // [역할] 안드로이드 STT가 사투리를 비슷한 발음의 표준어로 잘못 바꾼 표현을 원형 방언으로 복원하기 위한 매핑표
  //       (재확인 단계 전용 _confirmStepCorrections와 일반 단계 공통 _generalStepCorrections로 분리해 오보정 방지)
  // [이론] (2장: 중첩 컬렉션 Map<DialectRegion, Map<String, String>>, static const), (9장: STT 오인식 보완 전략)
  static const Map<DialectRegion, Map<String, String>> _confirmStepCorrections =
  {
    DialectRegion.chungcheong: {
      '기어': '기여',
      '기아': '기여',
      '기여워': '기여',
      '구려': '그려',
      '안여': '아녀',
      '아녀요': '아녀',
      '맛슈': '맞슈',
      '맛 슈': '맞슈',
      '마슈슈': '맞슈',
      '맞수': '맞슈',
    },
    DialectRegion.gyeongsang: {
      '아이 다': '아이다',
      '마따': '맞다',
      '그래 예': '그래예',
      '마십니다': '맞심더',
      '맞십니다': '맞심더',
      '맞심다': '맞심더',
    },
    DialectRegion.jeolla: {
      '허 여': '허여',
    },
    DialectRegion.jeju: {
      '맞수 다': '맞수다',
      '기우 다': '기우다',
    },
  };

  static const Map<DialectRegion, Map<String, String>> _generalStepCorrections =
  {
    DialectRegion.chungcheong: {
      '가위': '가유',
      '맞어유': '맞아유',
      '그라유': '그래유',
    },
    DialectRegion.gyeongsang: {
      '주유소': '주이소',
      '주유': '주이소',
      '주위소': '주이소',
      '주의소': '주이소',
      '주이서': '주이소',
      '가입소': '가이소',
    },
    DialectRegion.jeolla: {
      '거 시기': '거시기',
      '긍게': '긍께',
      '그랑게': '그랑께',
      '맞당게': '맞당께',
      '시 방': '시방',
    },
    DialectRegion.jeju: {
      '옵서 예': '옵서예',
      '혼 저': '혼저',
    },
    DialectRegion.gangwon: {
      '맞드래 요': '맞드래요',
      '그랬드래 요': '그랬드래요',
    },
  };

  // -------------------- [권역별 방언 판별 사전·정규식·특화 프롬프트 가이드 구간] --------------------
  // [역할] 특징 사투리(2회 확정)와 애매 사투리(3회 확정) 어휘 목록, 충청권 어미·명사 정규식, 특화 모드 시 프롬프트에 주입할 권역별 규칙 정의
  // [이론] (2장: static const Map<DialectRegion, List<String>>, static final — 런타임 객체 RegExp는 const 불가하므로 final 선언)
  /// 지역 고유 특징이 뚜렷한 사투리 어휘 (감지 시 2회 기준 적용)
  static const Map<DialectRegion, List<String>> _distinctiveRegionalKeywords = {
    DialectRegion.chungcheong: [
      '기여',
      '기지',
      '그려',
      '그려유',
      '맞슈',
      '아녀',
      '네유',
      '예유',
      '가유',
      '갈래유',
      '갈게유',
      '할게유',
      '탈게유',
      '줄게유',
      '주세유',
      '주셔유',
      '맞아유',
      '맞어유',
      '맞구유',
      '그래유',
      '그랴유',
      '좋아유',
      '아니유',
      '괜찮아유',
      '타유',
      '있어유',
      '없어유',
      '해유',
      '로유',
      '으로유',
      '갈겨',
      '할겨',
      '그럴겨',
      '탈겨',
      '볼겨',
    ],
    DialectRegion.gyeongsang: [
      '주이소',
      '하입소',
      '가이소',
      '아이다',
      '억수로',
      '단디',
      '그래예',
      '맞심더',
      '맞습니더',
      '좋습니더',
      '머라카노',
      '가입시더',
    ],
    DialectRegion.jeolla: [
      '거시기',
      '긍께',
      '그랑께',
      '허여',
      '맞당께',
      '아따',
      '워매',
      '시방',
      '가브러',
      '간디',
      '아니랑께',
      '주쇼',
    ],
    DialectRegion.jeju: [
      '혼저',
      '옵서예',
      '맞수다',
      '아니우다',
      '기우다',
      '가쿠다',
      '하영',
      '맨도롱',
    ],
    DialectRegion.gangwon: [
      '맞드래요',
      '그랬드래요',
      '왔드래요',
      '갔드래요',
      '아니래요',
      '드래요',
    ],
  };

  /// 여러 권역에서 겹치거나 STT 정규화 경계 표현 (감지 시 3회 기준 적용)
  static const Map<DialectRegion, List<String>> _ambiguousRegionalKeywords = {
    DialectRegion.chungcheong: [
      '근디',
      '인자',
      '워디',
      '글씨',
      '맞어',
      '주셔요',
      '가셔요',
      '타셔요',
      '보셔요',
      '하셔요',
      '오셔요',
    ],
    DialectRegion.gyeongsang: [
      '그라지',
      '하모',
      '아이구',
    ],
    DialectRegion.jeolla: [
      '그라제',
      '맞제',
      '근디',
      '인자',
    ],
    DialectRegion.jeju: [
      '마씸',
    ],
    DialectRegion.gangwon: [
      '래요',
    ],
  };

  /// 충청권 용언/숫자 어미 + 유/겨 패턴 (이유·우유·자유·여유 등 일반 단어 오탐 방지)
  static final RegExp _chungcheongEndingRegex = RegExp(
    r'(?:[가-힣]+(?:가|타|해|래|게|세|셔|아|어|로|구|니|줄|할|갈|될|탈|볼)|[0-9]+(?:번|시|일))(?:유|겨)(?=\s|$|[.,?!])',
  );

  /// 충청권 예매 핵심 명사 + (이)유 패턴 (예: 부여유, 부여이유, 3번이유, 내일유, 첫차유)
  static final RegExp _chungcheongNounYuRegex = RegExp(
    r'(?:부여|천안|서울|대전|공주|논산|서산|보령|당진|아산|태안|청주|안산|수원|규암|유성|전주|내일|모레|글피|첫차|막차|빠른거|창가|통로|[0-9]+번)(?:이)?유(?=\s|$|[.,?!])',
  );

  static const Map<DialectRegion, String> _regionalPromptGuides = {
    DialectRegion.chungcheong:
    '충청권 어르신 특화: "~유", "~여", "~겨", "맞슈/기여/기지/그려(긍정)", "아녀/아니유(부정)", "갈래유/갈게유/주세유/주셔유" 표현과 생략 어투를 우선 해석하고, STT 오인식("기어/기아"->기여, "가위"->가유, "구려"->그려, "마슈/맛슈"->맞슈, "주셔요"->주셔유)을 적극 복원하세요.',
    DialectRegion.gyeongsang:
    '경상권 어르신 특화: "~이소/~입소(주이소/하입소)", "아이다(부정)", "맞심더/그래예/그라지(긍정)", "억수로/단디" 표현을 우선 해석하고, STT 오인식("주유소/주위소/주의소"->주이소, "마십니다"->맞심더)을 적극 복원하세요.',
    DialectRegion.jeolla:
    '전라권 어르신 특화: "거시기", "긍께/그랑께", "허여/맞제/맞당께(긍정)", "아니랑께(부정)", "시방(지금)" 표현을 우선 해석하고, 문맥상 생략된 목적지나 시간을 복원하세요.',
    DialectRegion.jeju:
    '제주권 어르신 특화: "맞수다/기우다(긍정)", "아니우다(부정)", "가쿠다", "혼저/하영" 표현을 우선 해석하세요.',
    DialectRegion.gangwon:
    '강원권 어르신 특화: "~드래요(맞드래요/갔드래요)", "아니래요" 종결어미를 우선 해석하세요.',
  };

  // -------------------- [단계·부정어·복합날짜·요일 보조 판별 헬퍼 구간] --------------------
  // [역할] 재확인 단계 여부, "하지 마슈" 부정어 가드, 복합 날짜("이번 주 일요일" 등) 판별, 요일 한글 변환 수행
  // [이론] (2장: _private 헬퍼 메서드, 조건식 반환, const List), (8장: clamp 범위 제한)
  bool _isConfirmStep(KioskStep step) {
    return step == KioskStep.confirmDestination ||
        step == KioskStep.confirmTime ||
        step == KioskStep.confirmSeat;
  }

  bool _hasNegationBeforeMasu(String text) {
    return text.contains('하지') ||
        text.contains('안 ') ||
        text.contains('아니') ||
        text.contains('아녀') ||
        text.contains('말') ||
        text.contains('취소') ||
        text.contains('그만');
  }

  bool _isComplexDateExpression(String text) {
    return text.contains('말고') ||
        text.contains('다음날') ||
        text.contains('요일') ||
        text.contains('주말') ||
        text.contains('다음 주') ||
        text.contains('다음주') ||
        text.contains('이번 주') ||
        text.contains('이번주');
  }

  String _weekdayKorean(int weekday) {
    const days = ['월', '화', '수', '목', '금', '토', '일'];
    return days[(weekday - 1).clamp(0, 6)];
  }

  // ==================== [핵심 메서드 시작: 발화 종합 분석 파이프라인 (analyzeSpeech)] ====================
  // [역할] ViewModel에서 호출되는 메인 AI 분석 진입점
  //       흐름: ① STT 후보군 수집·음운 보정·로컬 방언 선탐지 → ② 단순 날짜 선행 파싱 → ③ CLOVA HCX-003 HTTP POST 호출 및 JSON 파싱 → ④ 실패·타임아웃 시 오프라인 로컬 파서 폴백
  // [이론] (5장: Future<AiParseResult>, async/await, HTTP POST, headers Bearer 인증, jsonEncode/jsonDecode, as Map<String, dynamic>, try/catch),
  //       (6장: response.statusCode == 200 검사, .timeout(6초) 대기 시간 제한),
  //       (11장: 근거 포함 프롬프트 Grounding, 구조화된 JSON 출력 파싱, 실패 시 안전 폴백)
  Future<AiParseResult> analyzeSpeech({
    required KioskStep currentStep,
    required String userSpeech,
    List<SpeechCandidate> candidates = const [],
    DialectProfile? dialectProfile,
    List<String> availableTimes = const [],
    List<String> availableSeats = const [],
    DateTime? referenceDate,
    String? currentTargetSummary,
  }) async {
    final trimmed = userSpeech.trim();
    if (trimmed.isEmpty) {
      return const AiParseResult(isUnderstood: false);
    }

    // [역할] 1단계: STT 다중 후보군 중복 제거(최대 5개) → 음운 보정 힌트 생성 → 로컬 방언 사전 1차 탐지
    // [이론] (3장: spread 연산자 ...로 두 리스트 결합)
    final nowRef = referenceDate ?? DateTime.now();
    final lockedRegion = dialectProfile?.lockedRegion;
    final rawCandidateTexts = _collectUniqueCandidateTexts(trimmed, candidates);
    final correctionHints = _buildCorrectionHints(
      rawCandidateTexts,
      currentStep,
      lockedRegion,
    );
    final correctedTexts = correctionHints.map((h) => h.text).toList();

    final localDialectHit = _detectRegionLocally(
      rawCandidateTexts,
      correctedTexts,
      lockedRegion,
    );

    // [역할] 2단계: askDate 단계에서 단순 날짜("내일", "모레" 등)는 API 왕복 없이 즉시 파싱해 속도 단축
    // 단순 날짜 표현("내일", "모레", "글피", "12월 7일")은 빠르게 선행 처리하되,
    // 복합/요일 표현("내일 말고 모레", "이번 주 일요일", "다음 주 화요일")은 CLOVA가 문맥으로 계산하도록 넘김
    if (currentStep == KioskStep.askDate && !_isComplexDateExpression(trimmed)) {
      for (final text in [...correctedTexts, ...rawCandidateTexts]) {
        if (_isComplexDateExpression(text)) continue;
        final dateRes = _parseDateExpression(text, nowRef);
        if (dateRes.isUnderstood) {
          debugPrint(
            '[DATE PARSER] 입력: "$trimmed" -> 날짜: ${dateRes.extractedValue} | 방언: ${localDialectHit.$1.code} (특징:${localDialectHit.$3})',
          );
          return AiParseResult(
            isUnderstood: true,
            extractedValue: dateRes.extractedValue,
            detectedRegion: localDialectHit.$1,
            detectedDialectPhrase: localDialectHit.$2,
            normalizedText: text,
            isDistinctiveDialect: localDialectHit.$3,
          );
        }
      }
    }

    // [역할] 3단계: API 키가 있으면 근거 포함 시스템 프롬프트 + 후보군 페이로드를 만들어 CLOVA Studio(HCX-003)에 HTTP POST 요청
    if (_clovaApiKey.isNotEmpty) {
      try {
        final systemPrompt = _buildSystemPrompt(
          currentStep,
          dialectProfile,
          availableTimes: availableTimes,
          availableSeats: availableSeats,
          referenceDate: nowRef,
          currentTargetSummary: currentTargetSummary,
        );
        final userPayload = _buildUserPayload(
          primaryText: trimmed,
          candidates: candidates,
          correctionHints: correctionHints,
        );

        debugPrint(
          '[CLOVA AI 요청] 단계: ${currentStep.name} | 특화지역: ${lockedRegion?.displayName ?? "미확정"} | 후보수: ${rawCandidateTexts.length} | 보정후보: ${correctionHints.map((h) => "${h.text}(${h.region.displayName})").toList()} | 발화: "$trimmed"',
        );

        // [이론] (5장: http.post + Authorization Bearer 헤더 + Content-Type JSON + jsonEncode 본문 + Chat Completions messages 구조 + maxTokens/temperature 파라미터), (6장: Future.timeout)
        final response = await http
            .post(
          Uri.parse(_endpoint),
          headers: {
            'Authorization': 'Bearer $_clovaApiKey',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'messages': [
              {'role': 'system', 'content': systemPrompt},
              {'role': 'user', 'content': userPayload},
            ],
            'maxTokens': 220,
            'temperature': 0.1,
          }),
        )
            .timeout(const Duration(seconds: 6));

        // [역할] 한글 깨짐 방지를 위해 bodyBytes를 UTF-8로 디코딩
        final decodedBody = utf8.decode(response.bodyBytes);
        debugPrint(
          '[CLOVA AI 응답] 상태: ${response.statusCode} | 본문: $decodedBody',
        );

        // [역할] HTTP 200 정상 응답 시 중첩 JSON(result → message → content)에서 '{...}' JSON 블록만 추출·파싱해 AiParseResult 반환
        // [이론] (5장: 중첩 Map 키 접근, jsonDecode + as Map<String, dynamic>), (6장: statusCode == 200 검사), (2장: Record 구조분해 할당 final (a, b, c) = ...)
        if (response.statusCode == 200) {
          final body = jsonDecode(decodedBody);
          final content =
              body['result']?['message']?['content']?.toString() ?? '';
          final jsonStart = content.indexOf('{');
          final jsonEnd = content.lastIndexOf('}');
          if (jsonStart != -1 && jsonEnd != -1) {
            final parsed = jsonDecode(
              content.substring(jsonStart, jsonEnd + 1),
            ) as Map<String, dynamic>;

            String? val = parsed['value']?.toString();
            if (val == 'null') val = null;
            if (currentStep == KioskStep.askDestination && val != null) {
              val = _stripKoreanParticles(val, lockedRegion);
            }

            final clovaRegion =
            DialectRegion.fromCode(parsed['region']?.toString());
            final confidenceRaw =
                parsed['regionConfidence']?.toString().toLowerCase() ?? 'low';

            final clovaPhrase =
            _sanitizeDialectPhrase(parsed['dialectPhrase']?.toString());

            final (resolvedRegion, resolvedPhrase, isDistinctive) =
            _resolveDialectRegion(
              localHit: localDialectHit,
              clovaRegion: clovaRegion,
              clovaPhrase: clovaPhrase,
              clovaConfidence: confidenceRaw,
              lockedRegion: lockedRegion,
            );

            debugPrint(
              '[방언 판별 결과] 로컬사전: ${localDialectHit.$1.code}(특징:${localDialectHit.$3}) | CLOVA: ${clovaRegion.code}($confidenceRaw) -> 최종: ${resolvedRegion.code} (특징:$isDistinctive, 표현:$resolvedPhrase)',
            );

            final normalized = parsed['normalized']?.toString();

            return AiParseResult(
              isUnderstood: _parseBool(parsed['understood']),
              isAffirmative: _parseNullableBool(parsed['affirmative']),
              extractedValue: val,
              detectedRegion: resolvedRegion,
              detectedDialectPhrase: resolvedPhrase,
              normalizedText: normalized == 'null' ? null : normalized,
              isDistinctiveDialect: isDistinctive,
            );
          }
        }
      } catch (e) {
        // [이론] (5장/6장: catch 예외 처리 — 네트워크 장애·타임아웃 시 앱 중단 없이 로컬 파서로 안전 전환)
        debugPrint('[CLOVA AI EXCEPTION] $e -> 로컬 파서 전환');
      }
    }

    // [역할] 4단계: API 키 미설정, HTTP 실패, 타임아웃, JSON 파싱 실패 시 내장 오프라인 방언 파서(_localDialectParser)로 대체 처리
    final localResult = _localDialectParser(
      step: currentStep,
      candidateTexts: [...correctedTexts, ...rawCandidateTexts],
      lockedRegion: lockedRegion,
      detectedRegion: localDialectHit.$1,
      detectedPhrase: localDialectHit.$2,
      isDistinctive: localDialectHit.$3,
      referenceDate: nowRef,
    );
    debugPrint(
      '[LOCAL PARSER] 인식: ${localResult.isUnderstood} | 긍정: ${localResult.isAffirmative} | 값: ${localResult.extractedValue} | 방언: ${localResult.detectedRegion.code} (특징:${localResult.isDistinctiveDialect})',
    );
    return localResult;
  }
  // ==================== [핵심 메서드 끝: analyzeSpeech] ====================

  // -------------------- [방언 표현 정제 및 최종 권역 결정 구간] --------------------
  // [역할] CLOVA가 dialectPhrase에 "없음", "표준어", "감지된 사투리 없음" 같은 허위 문구를 넣은 경우 null로 정제
  // [이론] (2장: Nullable String?, for-in)
  String? _sanitizeDialectPhrase(String? raw) {
    final cleaned = raw?.trim();
    if (cleaned == null || cleaned.isEmpty || cleaned == 'null') {
      return null;
    }
    const invalidTokens = ['없음', '표준어', '감지된', '해당', 'none'];
    for (final token in invalidTokens) {
      if (cleaned.toLowerCase().contains(token)) {
        return null;
      }
    }
    return cleaned;
  }

  // [역할] 로컬 방언 사전 결과와 CLOVA AI 판별 결과를 3단계 우선순위(1:로컬사전 → 2:CLOVA 표현 교차검증 → 3:CLOVA 단독 high/medium)로 종합해 최종 권역·표현·특징여부 결정
  // [이론] (2장: Dart Record 타입 (DialectRegion, String?, bool) — 여러 값을 한 묶음으로 반환), (11장: AI 응답 검증 — 지명만으로 방언 오탐하는 환각 차단)
  (DialectRegion, String?, bool) _resolveDialectRegion({
    required (DialectRegion, String?, bool) localHit,
    required DialectRegion clovaRegion,
    required String? clovaPhrase,
    required String clovaConfidence,
    required DialectRegion? lockedRegion,
  }) {
    final isClovaHigh = clovaConfidence == 'high';
    final isClovaMedium = clovaConfidence == 'medium';

    // 1. 로컬 방언 사전/정규식에서 감지된 경우
    if (localHit.$1 != DialectRegion.standard) {
      final distinctive = localHit.$3 ||
          (isClovaHigh &&
              clovaRegion == localHit.$1 &&
              clovaPhrase != null);
      return (localHit.$1, localHit.$2 ?? clovaPhrase, distinctive);
    }

    // 2. CLOVA가 추출한 사투리 표현을 로컬 사전으로 교차 검증
    if (clovaPhrase != null) {
      final phraseCheck =
      _detectRegionLocally([clovaPhrase], const [], lockedRegion);
      if (phraseCheck.$1 != DialectRegion.standard) {
        return (phraseCheck.$1, clovaPhrase, phraseCheck.$3 || isClovaHigh);
      }
    }

    // 3. CLOVA AI 단독 판별 (high -> 특징 사투리 2회 기준, medium -> 애매 사투리 3회 기준)
    if (clovaRegion != DialectRegion.standard && clovaPhrase != null) {
      if (isClovaHigh) {
        return (clovaRegion, clovaPhrase, true);
      }
      if (isClovaMedium) {
        return (clovaRegion, clovaPhrase, false);
      }
    }

    return (DialectRegion.standard, null, false);
  }

  // -------------------- [근거 주입(Grounding) 및 시스템/유저 프롬프트 조립 구간] --------------------
  // [역할] 현재 화면의 실제 오늘 날짜·요일, 확인 중인 예매 정보, 예약 가능한 실제 배차 시간표 전체, 잔여 좌석 위치 속성을 프롬프트 근거 문자열로 조립
  // [이론] (11장: 근거를 포함한 프롬프트 Grounding — AI가 모르는 실시간 데이터는 앱이 조회해 프롬프트에 주입함으로써 환각 방지 및 "막차/앞쪽 창가/이번 주 일요일" 자유 발화 해석 가능)
  String _buildStepGroundingContext({
    required KioskStep currentStep,
    required List<String> availableTimes,
    required List<String> availableSeats,
    required DateTime referenceDate,
    String? currentTargetSummary,
  }) {
    final buf = StringBuffer();
    final y = referenceDate.year;
    final m = referenceDate.month;
    final d = referenceDate.day;
    final wd = _weekdayKorean(referenceDate.weekday);
    final todayYmd = _formatYmd(referenceDate);

    buf.writeln('\n[현재 화면의 실제 근거 데이터 (반드시 이 목록 안에서 선택)]');
    buf.writeln('- 오늘 날짜: $y년 $m월 $d일 ($wd요일, $todayYmd)');

    if (currentTargetSummary != null && currentTargetSummary.trim().isNotEmpty) {
      buf.writeln('- 현재 확인 중인 예매 정보: $currentTargetSummary');
    }

    if (currentStep == KioskStep.askTime && availableTimes.isNotEmpty) {
      final indexed = <String>[];
      for (int i = 0; i < availableTimes.length; i++) {
        indexed.add('${i + 1}번째:${availableTimes[i]}');
      }
      buf.writeln(
        '- 현재 예약 가능한 실제 배차 시간표 (총 ${availableTimes.length}대): [${indexed.join(", ")}]',
      );
      buf.writeln(
        '- 첫차: ${availableTimes.first} / 막차(마지막 차): ${availableTimes.last}',
      );
    }

    if (currentStep == KioskStep.askSeat && availableSeats.isNotEmpty) {
      final described = availableSeats
          .map((s) => _seatAttributeMap[s] ?? '$s번')
          .join(', ');
      buf.writeln('- 현재 남아있는 좌석 및 위치 속성: [$described]');
    }

    return buf.toString();
  }

  // [역할] AI 매표원 역할 지시, 고정 JSON 출력 형식, 5대 권역 분류표, 단계별 추출 규칙, 화면 근거 데이터, 세션 방언 특화 규칙을 결합한 시스템 프롬프트 생성
  // [이론] (2장: 삼중 따옴표 ''' 여러 줄 문자열 + 문자열 보간 $), (5장: 프롬프트 설계 — 작업 + 출력 형식/조건 + 대상 데이터 구체화), (11장: 구조화된 출력 JSON 형식 강제 + systemInstruction 개념)
  String _buildSystemPrompt(
      KioskStep currentStep,
      DialectProfile? dialectProfile, {
        required List<String> availableTimes,
        required List<String> availableSeats,
        required DateTime referenceDate,
        String? currentTargetSummary,
      }) {
    final lockedRegion = dialectProfile?.lockedRegion;
    final specializedSection = StringBuffer();

    if (lockedRegion != null) {
      specializedSection.writeln(
        '\n[현재 손님 지역 방언 특화 모드 활성화: ${lockedRegion.displayName}]',
      );
      specializedSection.writeln(
        '현재 예매 중인 손님은 ${lockedRegion.displayName} 방언 사용자로 판별되었습니다. 이후 발화도 해당 지역 사투리 규칙을 우선 적용하세요.',
      );
      final guide = _regionalPromptGuides[lockedRegion];
      if (guide != null) {
        specializedSection.writeln('- 특화 규칙: $guide');
      }
      final samples = dialectProfile?.expressionsFor(lockedRegion) ?? const [];
      if (samples.isNotEmpty) {
        specializedSection.writeln(
          '- 이번 세션에서 수집된 손님 발화 표현: ${samples.join(", ")}',
        );
      }
      specializedSection.writeln(
        '- 단, 실제 발화에 방언 표현이 없는 순수 표준어(예: "8번", "내일", "부여로 갈게요")는 반드시 region을 "standard", regionConfidence를 "low", dialectPhrase를 null로 응답하세요.',
      );
    }

    final groundingSection = _buildStepGroundingContext(
      currentStep: currentStep,
      availableTimes: availableTimes,
      availableSeats: availableSeats,
      referenceDate: referenceDate,
      currentTargetSummary: currentTargetSummary,
    );

    return '''
당신은 시외버스터미널의 사투리 및 자유 구어체 전문 AI 매표원입니다.
어르신이 정해진 명령어가 아닌 일상적이고 자유로운 문장(랜덤 발화, 비유, 조건 설명, 사투리)으로 말하더라도 아래의 [현재 화면의 실제 근거 데이터]와 대화 문맥을 바탕으로 의도를 정확히 추론해 매핑하세요.
사용자 입력에는 음성인식(STT) 1순위 결과와 여러 STT 후보군, 방언 음운 보정 후보가 함께 제공됩니다.
현재 단계(${currentStep.name})에 맞춰 분석한 뒤 반드시 한 줄의 JSON으로만 응답하세요.
형식: {"understood": true/false, "affirmative": true/false/null, "value": "추출값", "region": "standard|chungcheong|gyeongsang|jeolla|jeju|gangwon", "regionConfidence": "high|medium|low", "dialectPhrase": null 또는 "실제 사투리 단어", "normalized": "표준어 해석"}
- 권역(region) 분류 기준표 (반드시 아래 기준을 엄격히 따르세요):
  * chungcheong (충청): "맞슈", "기여", "기지", "그려", "아녀", "아니유", "~유(가유, 갈래유, 갈게유, 주세유, 주셔유, 맞아유, 그래유, 부여유, 3번유)", "~겨(갈겨, 할겨)"
  * gyeongsang (경상): "주이소", "하입소", "가이소", "아이다", "맞심더", "그래예", "그라지", "억수로", "단디" (STT 오인식 "주유소/주위소"->주이소, "마십니다"->맞심더 포함)
  * jeolla (전라): "거시기", "긍께", "그랑께", "허여", "맞제", "맞당께", "아니랑께", "시방", "주쇼"
  * jeju (제주): "맞수다", "아니우다", "기우다", "가쿠다", "혼저", "옵서예"
  * gangwon (강원): "맞드래요", "갔드래요", "아니래요", "~드래요"
  * standard (표준어): 명확한 지역 방언이 없는 일반 구어체·표준어 (이 경우 dialectPhrase는 반드시 null)
- regionConfidence 규칙 (매우 중요):
  * "high": 해당 권역의 고유 특징이 뚜렷한 사투리 어휘나 종결어미(예: 주이소, 맞심더, 맞슈, 기여, 그려, ~유, ~겨, 거시기, 긍께, 맞수다, ~드래요)가 명확히 감지된 경우
  * "medium": 사투리 어투나 경계 표현(예: 근디, 인자, 주셔요, 가셔요, 타셔요, 그라제, 맞제, 하모 등)이 있으나 여러 지역에 걸치거나 표준어와 경계가 애매한 경우
  * "low": 방언이 없는 일반 표준어·구어체인 경우 (도착지 지명만으로 방언 판정 금지, region은 "standard", dialectPhrase는 null)
- 재확인 단계(confirmDestination, confirmTime, confirmSeat):
  * 정해진 단어뿐 아니라 문맥 의도로 긍정/부정을 판정하세요.
  * 긍정 예: "응/네/예/맞아/맞슈/기여/그려/맞심더/허여/맞수다/맞드래요" 뿐 아니라 "그걸로 끊어줘", "좋아유 그거로 해", "그래 그 차 탈게", "괜찮네" 등 -> affirmative: true
  * 주의: 재확인 단계에서 앞에 "하지", "안", "취소" 같은 부정어 없이 단독으로 "마슈" 또는 "맛슈"가 들어오면 충청권 긍정 표현 "맞슈"의 STT 오인식이므로 반드시 affirmative: true, dialectPhrase: "맞슈"로 응답하세요.
  * 부정 예: "아니/아녀/아이다/아니랑께/하지 마슈" 뿐 아니라 "좀 늦는데 바꿀래", "다른 걸로", "다시 고를래", "틀렸어" 등 -> affirmative: false
- 목적지 단계(askDestination): 잡담이나 수식어("서울 말고 부여", "부여 터미널 가는 거 하나 끊어줘")가 섞여 있어도 최종 도착지 지명 하나만 조사·방언 어미 없이 추출해 value에 저장(예: 부여, 서산, 규암, 안산, 서울).
- 날짜 단계(askDate): 근거 데이터의 오늘 날짜와 요일을 기준으로 "내일", "모레", "글피", "사흘 뒤", "이번 주 일요일", "다음 주 월요일", "내일 말고 모레", "12월 20일" 등 자연어 날짜를 정확히 계산해 YYYYMMDD 형식(예: 20261207)으로 value에 저장. 오늘이거나 과거 날짜를 말하면 value에 "PAST_OR_TODAY" 저장.
- 시간 단계(askTime): 근거 데이터의 [현재 예약 가능한 실제 배차 시간표]를 보고 어르신의 어떤 자연어 표현도 가장 알맞은 실제 배차 시각("HH:mm")으로 매핑해 value에 저장하세요.
  * 예: "첫차/제일 빠른 거/지금/시방/아무거나" -> 첫차 시각 또는 "FASTEST"
  * 예: "마지막 차/막차/제일 늦은 거/제일 늦게 가는 거/끝차" -> 막차 시각 또는 "LAST"
  * 예: "두 번째 차", "점심 먹고 탈 차(12~14시)", "오후 첫차(12시 이후 첫 배차)", "저녁쯤(17~19시)", "3시 전 차" -> 시간표 목록에서 조건에 맞는 실제 시각("HH:mm")을 직접 선택해 value에 저장.
  * 시간이나 배차 선택 의도가 전혀 없으면 understood: false로 응답.
- 좌석 단계(askSeat): 근거 데이터의 [남아있는 좌석 및 위치 속성]을 보고 어르신의 자유로운 요청을 가장 알맞은 좌석 번호 숫자("3", "4", "7", "8") 하나로 매핑해 value에 저장하세요.
  * 예: "멀미해서 앞쪽 창가" -> "3", "화장실 가기 편한 앞쪽 통로" -> "4", "뒤쪽 창밖 보이는 자리" -> "7", "맨 뒤 통로" -> "8", "아무 자리나 편한 걸로" -> "3".
  * 좌석 선택 의도가 전혀 없으면 understood: false로 응답.$groundingSection$specializedSection
''';
  }

  // [역할] CLOVA user 메시지로 보낼 1순위 발화 + STT 다중 후보군(신뢰도 포함) + 방언 음운 보정 후보 문자열 생성
  // [이론] (2장: Named Parameters + required, Iterable.map + join), (9장: STT 다중 후보군 활용)
  String _buildUserPayload({
    required String primaryText,
    required List<SpeechCandidate> candidates,
    required List<_CorrectionHint> correctionHints,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('1순위 발화: "$primaryText"');

    if (candidates.isNotEmpty) {
      final formattedCandidates = candidates.take(5).map((c) {
        if (c.confidence >= 0) {
          return '"${c.text}"(신뢰도:${c.confidence.toStringAsFixed(2)})';
        }
        return '"${c.text}"';
      }).join(', ');
      buffer.writeln('STT 다중 후보군: [$formattedCandidates]');
    }

    if (correctionHints.isNotEmpty) {
      final formattedHints = correctionHints
          .take(3)
          .map((h) => '"${h.text}"(${h.region.displayName} 보정)')
          .join(', ');
      buffer.writeln('방언 음운 보정 후보: [$formattedHints]');
    }

    return buffer.toString().trim();
  }

  // -------------------- [STT 다중 후보 수집 · 음운 보정 힌트 생성 · 로컬 방언 판별 구간] --------------------
  // [역할] 1순위 텍스트와 alternates 후보에서 중복을 제거(Set)해 최대 5개 고유 문장 리스트 추출
  // [이론] (2장: Set<String> 중복 제거, 함수 안에 선언하는 중첩(로컬) 함수 — 함수 선언 위치 3가지 중 ③)
  List<String> _collectUniqueCandidateTexts(
      String primary,
      List<SpeechCandidate> candidates,
      ) {
    final seen = <String>{};
    final result = <String>[];

    void addIfValid(String text) {
      final cleaned = text.trim();
      if (cleaned.isNotEmpty && seen.add(cleaned)) {
        result.add(cleaned);
      }
    }

    addIfValid(primary);
    for (final c in candidates) {
      addIfValid(c.text);
      if (result.length >= 5) break;
    }
    return result;
  }

  // [역할] 특화 권역(lockedRegion) 규칙을 최우선 순서로 배치해 재확인/일반 단계별 STT 오인식 치환 힌트(_CorrectionHint) 생성 (단독 "마슈"는 부정어 없을 때만 "맞슈"로 보정)
  // [이론] (3장: Collection if + spread 연산자 ...), (2장: 함수 내부 로컬 함수 applyRules, 익명 콜백 (m) => ...)
  List<_CorrectionHint> _buildCorrectionHints(
      List<String> rawTexts,
      KioskStep step,
      DialectRegion? lockedRegion,
      ) {
    final orderedRegions = <DialectRegion>[
      if (lockedRegion != null && lockedRegion != DialectRegion.standard)
        lockedRegion,
      ...DialectRegion.values.where(
            (r) => r != DialectRegion.standard && r != lockedRegion,
      ),
    ];

    final seenHintTexts = <String>{};
    final hints = <_CorrectionHint>[];
    final isConfirm = _isConfirmStep(step);

    for (final text in rawTexts) {
      for (final region in orderedRegions) {
        var updated = text;

        void applyRules(Map<String, String>? rules) {
          if (rules == null) return;
          for (final entry in rules.entries) {
            final pattern =
            RegExp('(^|\\s)${RegExp.escape(entry.key)}(?=\\s|\$)');
            updated = updated.replaceAllMapped(
              pattern,
                  (m) => '${m.group(1)}${entry.value}',
            );
          }
        }

        if (isConfirm) {
          applyRules(_confirmStepCorrections[region]);
          if (region == DialectRegion.chungcheong &&
              !_hasNegationBeforeMasu(updated)) {
            updated = updated.replaceAllMapped(
              RegExp(r'(^|\s)마슈(?=\s|$)'),
                  (m) => '${m.group(1)}맞슈',
            );
          }
        }
        applyRules(_generalStepCorrections[region]);

        if (updated != text && seenHintTexts.add(updated)) {
          hints.add(_CorrectionHint(text: updated, region: region));
        }
      }
    }

    return hints;
  }

  // [역할] 원문 후보군과 보정 후보군을 사전·정규식으로 점수화해 (감지 권역, 매칭 표현, 특징 사투리 여부)를 로컬에서 1차 판별
  // [이론] (2장: Record 반환 타입, Map 점수 누적, 내부 함수, for-in)
  /// 반환값: (감지 권역, 매칭된 사투리 단어, 지역 특징 뚜렷함 여부)
  (DialectRegion, String?, bool) _detectRegionLocally(
      List<String> rawTexts,
      List<String> correctedTexts,
      DialectRegion? lockedRegion,
      ) {
    final scores = <DialectRegion, int>{};
    final matchedPhrase = <DialectRegion, String>{};
    final isDistinctiveMap = <DialectRegion, bool>{};

    void recordDistinctive(DialectRegion region, String phrase) {
      scores[region] = (scores[region] ?? 0) + 3;
      if (isDistinctiveMap[region] != true) {
        matchedPhrase[region] = phrase;
      } else {
        matchedPhrase.putIfAbsent(region, () => phrase);
      }
      isDistinctiveMap[region] = true;
    }

    // 1. 실제 STT 발화 원문/후보군 검사
    for (final text in rawTexts) {
      for (final entry in _distinctiveRegionalKeywords.entries) {
        final region = entry.key;
        for (final keyword in entry.value) {
          if (text.contains(keyword)) {
            recordDistinctive(region, keyword);
          }
        }
      }

      final ccMatch = _chungcheongEndingRegex.firstMatch(text);
      if (ccMatch != null) {
        recordDistinctive(DialectRegion.chungcheong, ccMatch.group(0)!);
      }

      final ccNounMatch = _chungcheongNounYuRegex.firstMatch(text);
      if (ccNounMatch != null) {
        recordDistinctive(DialectRegion.chungcheong, ccNounMatch.group(0)!);
      }

      for (final entry in _ambiguousRegionalKeywords.entries) {
        final region = entry.key;
        for (final keyword in entry.value) {
          if (text.contains(keyword)) {
            scores[region] = (scores[region] ?? 0) + 2;
            matchedPhrase.putIfAbsent(region, () => keyword);
            isDistinctiveMap.putIfAbsent(region, () => false);
          }
        }
      }
    }

    // 2. 음운 보정 힌트(간접 추정)로만 매칭된 경우는 애매한 사투리(distinctive = false, 3회 기준)로 기록
    for (final text in correctedTexts) {
      for (final entry in _distinctiveRegionalKeywords.entries) {
        final region = entry.key;
        for (final keyword in entry.value) {
          if (text.contains(keyword)) {
            scores[region] = (scores[region] ?? 0) + 2;
            matchedPhrase.putIfAbsent(region, () => keyword);
            isDistinctiveMap.putIfAbsent(region, () => false);
          }
        }
      }
    }

    if (scores.isEmpty) {
      return (DialectRegion.standard, null, false);
    }

    DialectRegion bestRegion = DialectRegion.standard;
    int bestScore = 0;

    for (final entry in scores.entries) {
      final bonus = (lockedRegion != null && entry.key == lockedRegion) ? 1 : 0;
      final totalScore = entry.value + bonus;
      if (totalScore > bestScore) {
        bestScore = totalScore;
        bestRegion = entry.key;
      }
    }

    return (
    bestRegion,
    matchedPhrase[bestRegion],
    isDistinctiveMap[bestRegion] ?? false,
    );
  }

  // -------------------- [JSON 값 변환 · 조사 제거 · 날짜 파싱 유틸 구간] --------------------
  // [역할] AI JSON 응답의 bool 값이 실제 bool 또는 문자열("true"/"false")로 올 때 안전하게 변환
  // [이론] (2장: dynamic 타입, is 타입 확인 연산자, Nullable bool?)
  bool _parseBool(dynamic raw) {
    if (raw is bool) return raw;
    if (raw is String) return raw.toLowerCase() == 'true';
    return false;
  }

  bool? _parseNullableBool(dynamic raw) {
    if (raw == null) return null;
    if (raw is bool) return raw;
    if (raw is String) {
      final lower = raw.toLowerCase();
      if (lower == 'true') return true;
      if (lower == 'false') return false;
    }
    return null;
  }

  // [역할] 목적지 지명 끝의 조사·방언 어미('으로유', '주이소', '로' 등)를 긴 어미부터 제거해 순수 지명만 추출
  // [이론] (2장: 선택적 위치 매개변수 [DialectRegion? lockedRegion], List.sort 익명 콜백), (3장: Collection if + spread ...)
  String _stripKoreanParticles(String raw, [DialectRegion? lockedRegion]) {
    var s = raw.trim();
    final suffixes = <String>[
      if (lockedRegion == DialectRegion.chungcheong) ...[
        '으로유',
        '로유',
        '갈래유',
        '갈게유',
        '가유',
        '이유',
        '유',
      ],
      if (lockedRegion == DialectRegion.gyeongsang) ...[
        '주이소',
        '가이소',
        '이소',
        '예',
      ],
      if (lockedRegion == DialectRegion.jeolla) ...[
        '랑께',
        '당께',
        '가브러',
        '잉',
      ],
      '으로유',
      '갈래유',
      '갈게유',
      '주이소',
      '으로',
      '에서',
      '까지',
      '가는',
      '갈래',
      '가유',
      '로유',
      '이유',
      '로',
      '행',
      '유',
    ];

    suffixes.sort((a, b) => b.length.compareTo(a.length));
    for (final suf in suffixes) {
      if (s.endsWith(suf) && s.length > suf.length + 1) {
        s = s.substring(0, s.length - suf.length);
        break;
      }
    }
    return s;
  }

  // [역할] "오늘/내일/모레/글피/사흘/나흘/M월 D일/D일" 표현을 기준 날짜(referenceDate) 기반 'YYYYMMDD' 문자열로 변환
  // [이론] (2장: 선택적 위치 매개변수, DateTime 연산 및 문자열 보간, => 화살표 함수)
  AiParseResult _parseDateExpression(String text, [DateTime? referenceDate]) {
    final now = referenceDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (text.contains('오늘') || text.contains('당일') || text.contains('언제든')) {
      return const AiParseResult(
        isUnderstood: true,
        extractedValue: 'PAST_OR_TODAY',
      );
    }
    if (text.contains('글피') || text.contains('사흘')) {
      return AiParseResult(
        isUnderstood: true,
        extractedValue: _formatYmd(today.add(const Duration(days: 3))),
      );
    }
    if (text.contains('나흘')) {
      return AiParseResult(
        isUnderstood: true,
        extractedValue: _formatYmd(today.add(const Duration(days: 4))),
      );
    }
    if (text.contains('모레') || text.contains('모래')) {
      return AiParseResult(
        isUnderstood: true,
        extractedValue: _formatYmd(today.add(const Duration(days: 2))),
      );
    }
    if (text.contains('내일') || text.contains('명일') || text.contains('낼')) {
      return AiParseResult(
        isUnderstood: true,
        extractedValue: _formatYmd(today.add(const Duration(days: 1))),
      );
    }

    final monthDayMatch =
    RegExp(r'(\d{1,2})\s*월\s*(\d{1,2})\s*일?').firstMatch(text);
    if (monthDayMatch != null) {
      final m = int.parse(monthDayMatch.group(1)!);
      final d = int.parse(monthDayMatch.group(2)!);
      var target = DateTime(today.year, m, d);
      if (target.isBefore(today)) {
        target = DateTime(today.year + 1, m, d);
      }
      return AiParseResult(
        isUnderstood: true,
        extractedValue: _formatYmd(target),
      );
    }

    final dayOnlyMatch = RegExp(r'(\d{1,2})\s*일').firstMatch(text);
    if (dayOnlyMatch != null) {
      final d = int.parse(dayOnlyMatch.group(1)!);
      var target = DateTime(today.year, today.month, d);
      if (target.isBefore(today)) {
        target = DateTime(today.year, today.month + 1, d);
      }
      return AiParseResult(
        isUnderstood: true,
        extractedValue: _formatYmd(target),
      );
    }

    return const AiParseResult(isUnderstood: false);
  }

  String _formatYmd(DateTime dt) =>
      '${dt.year}${dt.month.toString().padLeft(2, '0')}${dt.day.toString().padLeft(2, '0')}';

  // ==================== [오프라인 백업 파서 구간 (_localDialectParser / _parseSingleTextLocally)] ====================
  // [역할] CLOVA API 통신 실패·타임아웃 시 후보 문장들을 순회하며 특화 권역 어휘 우선 규칙으로 날짜·긍부정·목적지·시간(첫차/막차/HH:mm)·좌석(3/4/7/8)을 오프라인 파싱
  // [이론] (2장: Named Parameters + required, for-in), (3장: Collection if + spread ...), (6장/11장: 외부 API 장애 시 앱 핵심 흐름을 유지하는 폴백 전략)
  AiParseResult _localDialectParser({
    required KioskStep step,
    required List<String> candidateTexts,
    required DialectRegion? lockedRegion,
    required DialectRegion detectedRegion,
    required String? detectedPhrase,
    required bool isDistinctive,
    required DateTime referenceDate,
  }) {
    for (final text in candidateTexts) {
      final parsed = _parseSingleTextLocally(
        step: step,
        text: text,
        lockedRegion: lockedRegion,
        detectedRegion: detectedRegion,
        detectedPhrase: detectedPhrase,
        isDistinctive: isDistinctive,
        referenceDate: referenceDate,
      );
      if (parsed.isUnderstood) {
        return parsed;
      }
    }
    return AiParseResult(
      isUnderstood: false,
      detectedRegion: detectedRegion,
      detectedDialectPhrase: detectedPhrase,
      isDistinctiveDialect: isDistinctive,
    );
  }

  AiParseResult _parseSingleTextLocally({
    required KioskStep step,
    required String text,
    required DialectRegion? lockedRegion,
    required DialectRegion detectedRegion,
    required String? detectedPhrase,
    required bool isDistinctive,
    required DateTime referenceDate,
  }) {
    // [역할] 오프라인 백업 ① 날짜 단계 파싱
    if (step == KioskStep.askDate) {
      final d = _parseDateExpression(text, referenceDate);
      if (d.isUnderstood) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: d.extractedValue,
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }
      return AiParseResult(
        isUnderstood: false,
        detectedRegion: detectedRegion,
        detectedDialectPhrase: detectedPhrase,
        isDistinctiveDialect: isDistinctive,
      );
    }

    // [역할] 오프라인 백업 ② 재확인 단계(confirm*) 긍/부정 판별 (특화 지역 어휘 우선 검사)
    if (_isConfirmStep(step)) {
      final regionalYes = <String>[
        if (lockedRegion == DialectRegion.chungcheong) ...[
          '맞슈',
          '기여',
          '기지',
          '그려',
          '그려유',
          '네유',
          '예유',
          '그래유',
          '맞아유',
          '맞어유',
          '맞구유',
          '좋아유',
        ],
        if (lockedRegion == DialectRegion.gyeongsang) ...[
          '맞다',
          '맞심더',
          '그래예',
          '그라지',
          '주이소',
          '하입소',
        ],
        if (lockedRegion == DialectRegion.jeolla) ...[
          '허여',
          '맞제',
          '맞당께',
          '긍께',
          '그라제',
        ],
        if (lockedRegion == DialectRegion.jeju) ...['맞수다', '기우다'],
        if (lockedRegion == DialectRegion.gangwon) ...['맞드래요'],
      ];

      final regionalNo = <String>[
        if (lockedRegion == DialectRegion.chungcheong) ...['아녀', '아니유'],
        if (lockedRegion == DialectRegion.gyeongsang) ...['아이다'],
        if (lockedRegion == DialectRegion.jeolla) ...['아니랑께'],
        if (lockedRegion == DialectRegion.jeju) ...['아니우다'],
        if (lockedRegion == DialectRegion.gangwon) ...['아니래요'],
      ];

      final yesWords = [
        ...regionalYes,
        '네',
        '예',
        '응',
        '어',
        '맞아',
        '맞어',
        '맞소',
        '맞슈',
        '그래',
        '기여',
        '기지',
        '그려',
        '좋아',
        '맞아요',
        '주이소',
        '허여',
        '그라지',
        '그렇고말고',
        '당연하지',
        '맞다',
        '좋소',
        '맞수다',
        '맞드래요',
        '끊어',
        '그걸로',
      ];
      final noWords = [
        ...regionalNo,
        '아니',
        '아녀',
        '아뇨',
        '다른',
        '딴',
        '틀려',
        '말고',
        '바꿀',
        '바꿔',
        '취소',
        '아이다',
        '시어',
        '아니우다',
      ];

      for (final w in noWords) {
        if (text.contains(w)) {
          return AiParseResult(
            isUnderstood: true,
            isAffirmative: false,
            detectedRegion: detectedRegion,
            detectedDialectPhrase: detectedPhrase,
            isDistinctiveDialect: isDistinctive,
          );
        }
      }
      for (final w in yesWords) {
        if (text.contains(w)) {
          return AiParseResult(
            isUnderstood: true,
            isAffirmative: true,
            detectedRegion: detectedRegion,
            detectedDialectPhrase: detectedPhrase,
            isDistinctiveDialect: isDistinctive,
          );
        }
      }
      return AiParseResult(
        isUnderstood: false,
        detectedRegion: detectedRegion,
        detectedDialectPhrase: detectedPhrase,
        isDistinctiveDialect: isDistinctive,
      );
    }

    // [역할] 오프라인 백업 ③ 목적지 단계 지명 매칭 및 조사 제거
    if (step == KioskStep.askDestination) {
      const knownCities = [
        '안산',
        '서울',
        '대전',
        '부산',
        '인천',
        '청주',
        '광주',
        '대구',
        '울산',
        '수원',
        '성남',
        '고양',
        '용인',
        '부천',
        '안양',
        '평택',
        '시흥',
        '김포',
        '서산',
        '부여',
        '춘천',
        '원주',
        '강릉',
        '속초',
        '충주',
        '제천',
        '천안',
        '공주',
        '보령',
        '아산',
        '당진',
        '규암',
        '태안',
        '유성',
        '전주',
        '군산',
        '익산',
        '정읍',
        '목포',
        '여수',
        '순천',
        '논산',
      ];
      for (final city in knownCities) {
        if (text.contains(city)) {
          return AiParseResult(
            isUnderstood: true,
            extractedValue: city,
            detectedRegion: detectedRegion,
            detectedDialectPhrase: detectedPhrase,
            isDistinctiveDialect: isDistinctive,
          );
        }
      }
      final cleaned = _stripKoreanParticles(
        text.split(' ').first.replaceAll(RegExp(r'[^가-힣]'), ''),
        lockedRegion,
      );
      if (cleaned.length >= 2) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: cleaned,
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }
      return AiParseResult(
        isUnderstood: false,
        detectedRegion: detectedRegion,
        detectedDialectPhrase: detectedPhrase,
        isDistinctiveDialect: isDistinctive,
      );
    }

    // [역할] 오프라인 백업 ④ 시간 선택 단계(막차 LAST / 첫차 FASTEST / 'N시 M분' 정규식 파싱)
    if (step == KioskStep.askTime) {
      if (text.contains('마지막') ||
          text.contains('막차') ||
          text.contains('늦게') ||
          text.contains('늦은') ||
          text.contains('끝차')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: 'LAST',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }

      if (text.contains('빠른') ||
          text.contains('지금') ||
          text.contains('시방') ||
          text.contains('첫') ||
          text.contains('아무')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: 'FASTEST',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }

      final timeRegex = RegExp(r'(\d{1,2})\s*시\s*(\d{1,2})?\s*분?');
      final match = timeRegex.firstMatch(text);
      if (match != null) {
        int hour = int.parse(match.group(1)!);
        int min = int.tryParse(match.group(2) ?? '0') ?? 0;
        if ((text.contains('오후') || text.contains('저녁')) && hour < 12) {
          hour += 12;
        }
        final formattedTime =
            '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
        return AiParseResult(
          isUnderstood: true,
          extractedValue: formattedTime,
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }

      final numMatch = RegExp(r'(\d{1,2})').firstMatch(text);
      if (numMatch != null) {
        int hour = int.parse(numMatch.group(1)!);
        if ((text.contains('오후') || text.contains('저녁')) && hour < 12) {
          hour += 12;
        }
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '${hour.toString().padLeft(2, '0')}:00',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }

      return AiParseResult(
        isUnderstood: false,
        detectedRegion: detectedRegion,
        detectedDialectPhrase: detectedPhrase,
        isDistinctiveDialect: isDistinctive,
      );
    }

    // [역할] 오프라인 백업 ⑤ 좌석 선택 단계(좌석 번호 및 앞/뒤/창가/통로 속성 키워드 매핑)
    if (step == KioskStep.askSeat) {
      if (text.contains('3')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '3',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }
      if (text.contains('4')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '4',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }
      if (text.contains('7')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '7',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }
      if (text.contains('8')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '8',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }
      if (text.contains('뒤') && text.contains('창')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '7',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }
      if (text.contains('뒤') && text.contains('통로')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '8',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }
      if (text.contains('통로')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '4',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }
      if (text.contains('앞') || text.contains('창') || text.contains('아무')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '3',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }
      if (text.contains('뒤')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '8',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
          isDistinctiveDialect: isDistinctive,
        );
      }
      return AiParseResult(
        isUnderstood: false,
        detectedRegion: detectedRegion,
        detectedDialectPhrase: detectedPhrase,
        isDistinctiveDialect: isDistinctive,
      );
    }

    return AiParseResult(
      isUnderstood: false,
      detectedRegion: detectedRegion,
      detectedDialectPhrase: detectedPhrase,
      isDistinctiveDialect: isDistinctive,
    );
  }
}
// ==================== [구간 끝: ClovaAiService] ====================