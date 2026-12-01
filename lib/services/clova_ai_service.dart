import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/dialect_profile.dart';
import '../models/kiosk_state_data.dart';

class _CorrectionHint {
  final String text;
  final DialectRegion region;

  const _CorrectionHint({
    required this.text,
    required this.region,
  });
}

class ClovaAiService {
  static const String _clovaApiKey = String.fromEnvironment('CLOVA_API_KEY');
  static const String _endpoint =
      'https://clovastudio.stream.ntruss.com/testapp/v1/chat-completions/HCX-003';

  static const Map<DialectRegion, Map<String, String>> _confirmStepCorrections =
  {
    DialectRegion.chungcheong: {
      '기어': '기여',
      '기아': '기여',
      '기여워': '기여',
      '구려': '그려',
      '안여': '아녀',
      '아녀요': '아녀',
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

  static const Map<DialectRegion, List<String>> _regionalKeywords = {
    DialectRegion.chungcheong: [
      '기여',
      '기지',
      '그려',
      '아녀',
      '가유',
      '갈래유',
      '주세유',
      '맞아유',
      '맞어유',
      '그래유',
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
      '그라지',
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
      '그라제',
      '맞제',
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

  static final RegExp _chungcheongEndingRegex = RegExp(
    r'[가-힣]+(?:가|타|해|래|세|셔|아|어|로|줄|할|갈|될)(?:유|겨)(?=\s|$|[.,?!])',
  );

  static const Map<DialectRegion, String> _regionalPromptGuides = {
    DialectRegion.chungcheong:
    '충청권 어르신 특화: "~유", "~여", "기여/기지/그려(긍정)", "아녀/아니유(부정)", "갈래유/주세유" 표현과 생략 어투를 우선 해석하고, STT 오인식("기어/기아"->기여, "가위"->가유, "구려"->그려)을 적극 복원하세요.',
    DialectRegion.gyeongsang:
    '경상권 어르신 특화: "~이소/~입소(주이소/하입소)", "아이다(부정)", "맞심더/그래예/그라지(긍정)", "억수로/단디" 표현을 우선 해석하고, STT 오인식("주유소/주위소/주의소"->주이소, "마십니다"->맞심더)을 적극 복원하세요.',
    DialectRegion.jeolla:
    '전라권 어르신 특화: "거시기", "긍께/그랑께", "허여/맞제/맞당께(긍정)", "아니랑께(부정)", "시방(지금)" 표현을 우선 해석하고, 문맥상 생략된 목적지나 시간을 복원하세요.',
    DialectRegion.jeju:
    '제주권 어르신 특화: "맞수다/기우다(긍정)", "아니우다(부정)", "가쿠다", "혼저/하영" 표현을 우선 해석하세요.',
    DialectRegion.gangwon:
    '강원권 어르신 특화: "~드래요(맞드래요/갔드래요)", "아니래요" 종결어미를 우선 해석하세요.',
  };

  bool _isConfirmStep(KioskStep step) {
    return step == KioskStep.confirmDestination ||
        step == KioskStep.confirmTime ||
        step == KioskStep.confirmSeat;
  }

  Future<AiParseResult> analyzeSpeech({
    required KioskStep currentStep,
    required String userSpeech,
    List<SpeechCandidate> candidates = const [],
    DialectProfile? dialectProfile,
  }) async {
    final trimmed = userSpeech.trim();
    if (trimmed.isEmpty) {
      return const AiParseResult(isUnderstood: false);
    }

    final lockedRegion = dialectProfile?.lockedRegion;
    final rawCandidateTexts = _collectUniqueCandidateTexts(trimmed, candidates);
    final correctionHints = _buildCorrectionHints(
      rawCandidateTexts,
      currentStep,
      lockedRegion,
    );
    final correctedTexts = correctionHints.map((h) => h.text).toList();

    final localDialectHit = _detectRegionLocally(
      [...rawCandidateTexts, ...correctedTexts],
      lockedRegion,
    );

    if (currentStep == KioskStep.askDate) {
      for (final text in [...correctedTexts, ...rawCandidateTexts]) {
        final dateRes = _parseDateExpression(text);
        if (dateRes.isUnderstood) {
          debugPrint(
            '[DATE PARSER] 입력: "$trimmed" -> 날짜: ${dateRes.extractedValue} | 방언: ${localDialectHit.$1.code}',
          );
          return AiParseResult(
            isUnderstood: true,
            extractedValue: dateRes.extractedValue,
            detectedRegion: localDialectHit.$1,
            detectedDialectPhrase: localDialectHit.$2,
            normalizedText: text,
          );
        }
      }
    }

    if (_clovaApiKey.isNotEmpty) {
      try {
        final systemPrompt = _buildSystemPrompt(currentStep, dialectProfile);
        final userPayload = _buildUserPayload(
          primaryText: trimmed,
          candidates: candidates,
          correctionHints: correctionHints,
        );

        debugPrint(
          '[CLOVA AI 요청] 단계: ${currentStep.name} | 특화지역: ${lockedRegion?.displayName ?? "미확정"} | 후보수: ${rawCandidateTexts.length} | 보정후보: ${correctionHints.map((h) => "${h.text}(${h.region.displayName})").toList()} | 발화: "$trimmed"',
        );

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
            'maxTokens': 200,
            'temperature': 0.1,
          }),
        )
            .timeout(const Duration(seconds: 5));

        final decodedBody = utf8.decode(response.bodyBytes);
        debugPrint(
          '[CLOVA AI 응답] 상태: ${response.statusCode} | 본문: $decodedBody',
        );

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
            final isHighConfidence = confidenceRaw == 'high';

            final clovaPhrase =
            _sanitizeDialectPhrase(parsed['dialectPhrase']?.toString());

            final (resolvedRegion, resolvedPhrase) = _resolveDialectRegion(
              localHit: localDialectHit,
              clovaRegion: clovaRegion,
              clovaPhrase: clovaPhrase,
              clovaHighConfidence: isHighConfidence,
              lockedRegion: lockedRegion,
            );

            debugPrint(
              '[방언 판별 결과] 로컬사전: ${localDialectHit.$1.code} | CLOVA: ${clovaRegion.code}($confidenceRaw) -> 최종: ${resolvedRegion.code} (표현: $resolvedPhrase)',
            );

            final normalized = parsed['normalized']?.toString();

            return AiParseResult(
              isUnderstood: _parseBool(parsed['understood']),
              isAffirmative: _parseNullableBool(parsed['affirmative']),
              extractedValue: val,
              detectedRegion: resolvedRegion,
              detectedDialectPhrase: resolvedPhrase,
              normalizedText: normalized == 'null' ? null : normalized,
            );
          }
        }
      } catch (e) {
        debugPrint('[CLOVA AI EXCEPTION] $e -> 로컬 파서 전환');
      }
    }

    final localResult = _localDialectParser(
      step: currentStep,
      candidateTexts: [...correctedTexts, ...rawCandidateTexts],
      lockedRegion: lockedRegion,
      detectedRegion: localDialectHit.$1,
      detectedPhrase: localDialectHit.$2,
    );
    debugPrint(
      '[LOCAL PARSER] 인식: ${localResult.isUnderstood} | 긍정: ${localResult.isAffirmative} | 값: ${localResult.extractedValue} | 방언: ${localResult.detectedRegion.code}',
    );
    return localResult;
  }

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

  (DialectRegion, String?) _resolveDialectRegion({
    required (DialectRegion, String?) localHit,
    required DialectRegion clovaRegion,
    required String? clovaPhrase,
    required bool clovaHighConfidence,
    required DialectRegion? lockedRegion,
  }) {
    if (localHit.$1 != DialectRegion.standard) {
      return (localHit.$1, localHit.$2 ?? clovaPhrase);
    }

    if (clovaPhrase != null) {
      final phraseCheck = _detectRegionLocally([clovaPhrase], lockedRegion);
      if (phraseCheck.$1 != DialectRegion.standard) {
        return (phraseCheck.$1, clovaPhrase);
      }
    }

    if (clovaRegion != DialectRegion.standard &&
        clovaHighConfidence &&
        clovaPhrase != null) {
      return (clovaRegion, clovaPhrase);
    }

    return (DialectRegion.standard, null);
  }

  String _buildSystemPrompt(
      KioskStep currentStep,
      DialectProfile? dialectProfile,
      ) {
    final lockedRegion = dialectProfile?.lockedRegion;
    final specializedSection = StringBuffer();

    if (lockedRegion != null) {
      specializedSection.writeln(
        '\n[지역 방언 특화 모드 활성화: ${lockedRegion.displayName}]',
      );
      specializedSection.writeln(
        '이 키오스크는 ${lockedRegion.displayName} 지역에 고정 설치되어 있으며, 해당 지역 어르신의 사투리 발화가 주로 들어옵니다.',
      );
      final guide = _regionalPromptGuides[lockedRegion];
      if (guide != null) {
        specializedSection.writeln('- 특화 규칙: $guide');
      }
      final samples = dialectProfile?.expressionsFor(lockedRegion) ?? const [];
      if (samples.isNotEmpty) {
        specializedSection.writeln(
          '- 이 키오스크에서 실제 수집된 지역 발화 기록: ${samples.join(", ")}',
        );
      }
      specializedSection.writeln(
        '- 단, 실제 발화에 방언 표현이 없는 순수 표준어(예: "8번", "내일")는 반드시 region을 "standard", dialectPhrase를 null로 응답하세요.',
      );
    }

    return '''
당신은 시외버스터미널의 사투리 및 구어체 전문 AI 매표원입니다.
사용자 입력에는 음성인식(STT) 1순위 결과와 여러 STT 후보군, 방언 음운 보정 후보가 함께 제공됩니다.
사투리가 표준어로 오인식된 경우에도 후보군과 발음 유사성을 종합해 어르신의 원래 의도를 정확히 복원하세요.
현재 단계(${currentStep.name})에 맞춰 분석한 뒤 반드시 한 줄의 JSON으로만 응답하세요.
형식: {"understood": true/false, "affirmative": true/false/null, "value": "추출값", "region": "standard|chungcheong|gyeongsang|jeolla|jeju|gangwon", "regionConfidence": "high|low", "dialectPhrase": null 또는 "실제 사투리 단어", "normalized": "표준어 해석"}
- 권역(region) 분류 기준표 (반드시 아래 기준을 엄격히 따르세요):
  * chungcheong (충청): "기여", "기지", "그려", "아녀", "아니유", "~유(가유, 갈래유, 주세유, 맞아유, 그래유)", "~겨(갈겨, 할겨)"
  * gyeongsang (경상): "주이소", "하입소", "가이소", "아이다", "맞심더", "그래예", "그라지", "억수로", "단디" (STT 오인식 "주유소/주위소"->주이소, "마십니다"->맞심더 포함)
  * jeolla (전라): "거시기", "긍께", "그랑께", "허여", "맞제", "맞당께", "아니랑께", "시방", "주쇼"
  * jeju (제주): "맞수다", "아니우다", "기우다", "가쿠다", "혼저", "옵서예"
  * gangwon (강원): "맞드래요", "갔드래요", "아니래요", "~드래요"
  * standard (표준어): 명확한 지역 방언이 없는 일반 구어체·표준어 (이 경우 dialectPhrase는 반드시 null)
- regionConfidence 규칙: 실제 방언 단어가 있을 때만 "high", 없거나 애매하면 "low"와 region "standard", dialectPhrase null로 응답하세요.
- 재확인 단계(confirmDestination, confirmTime, confirmSeat):
  * 긍정 표현 ("응", "어", "그래", "맞어", "맞다", "기여", "기지", "그려", "맞소", "좋소", "허여", "그라지", "그렇고말고", "당연하지", "예", "네", "맞수다", "맞드래요", "그래유", "맞아유"): affirmative: true
  * 부정 표현 ("아니", "아녀", "아뇨", "틀려", "아이다", "시어", "글쎄", "아니유", "아니랑께", "아니우다"): affirmative: false
- 목적지 단계(askDestination): 조사 및 방언 어미(으로, 로, 에서, 까지, 행, 유, 이소 등)를 완전히 제외한 순수 도착지 지명(예: 부여, 서산, 규암, 안산, 서울)만 value에 저장.
- 날짜 단계(askDate): "내일", "모레", "글피", "11월 20일", "20일" 등 어르신이 말한 날짜를 계산해 YYYYMMDD 형식(예: 20261202)으로 value에 저장.
- 시간 단계(askTime): "제일 빠른 거/지금/시방/첫차"면 "FASTEST", 특정 시간이면 "14:30", "17:40" 형식으로 value에 저장. 시간 관련 내용이 없으면 반드시 understood: false로 응답.
- 좌석 단계(askSeat): 원하는 좌석 번호 숫자("3", "4", "7", "8")만 value에 저장. 좌석 번호가 없으면 understood: false로 응답.$specializedSection
''';
  }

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

    final seenTexts = <String>{...rawTexts};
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
        }
        applyRules(_generalStepCorrections[region]);

        if (updated != text && seenTexts.add(updated)) {
          hints.add(_CorrectionHint(text: updated, region: region));
        }
      }
    }

    return hints;
  }

  (DialectRegion, String?) _detectRegionLocally(
      List<String> texts,
      DialectRegion? lockedRegion,
      ) {
    final scores = <DialectRegion, int>{};
    final matchedPhrase = <DialectRegion, String>{};

    for (final text in texts) {
      for (final entry in _regionalKeywords.entries) {
        final region = entry.key;
        for (final keyword in entry.value) {
          if (text.contains(keyword)) {
            scores[region] = (scores[region] ?? 0) + 2;
            matchedPhrase.putIfAbsent(region, () => keyword);
          }
        }
      }

      final ccMatch = _chungcheongEndingRegex.firstMatch(text);
      if (ccMatch != null) {
        scores[DialectRegion.chungcheong] =
            (scores[DialectRegion.chungcheong] ?? 0) + 2;
        matchedPhrase.putIfAbsent(
          DialectRegion.chungcheong,
              () => ccMatch.group(0)!,
        );
      }
    }

    if (scores.isEmpty) {
      return (DialectRegion.standard, null);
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

    return (bestRegion, matchedPhrase[bestRegion]);
  }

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

  String _stripKoreanParticles(String raw, [DialectRegion? lockedRegion]) {
    var s = raw.trim();
    final suffixes = <String>[
      if (lockedRegion == DialectRegion.chungcheong) ...[
        '으로유',
        '로유',
        '갈래유',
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

  AiParseResult _parseDateExpression(String text) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (text.contains('오늘') || text.contains('당일') || text.contains('언제든')) {
      return const AiParseResult(
        isUnderstood: true,
        extractedValue: 'PAST_OR_TODAY',
      );
    }
    if (text.contains('내일') || text.contains('명일') || text.contains('낼')) {
      return AiParseResult(
        isUnderstood: true,
        extractedValue: _formatYmd(today.add(const Duration(days: 1))),
      );
    }
    if (text.contains('모레') || text.contains('모래')) {
      return AiParseResult(
        isUnderstood: true,
        extractedValue: _formatYmd(today.add(const Duration(days: 2))),
      );
    }
    if (text.contains('글피')) {
      return AiParseResult(
        isUnderstood: true,
        extractedValue: _formatYmd(today.add(const Duration(days: 3))),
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

  AiParseResult _localDialectParser({
    required KioskStep step,
    required List<String> candidateTexts,
    required DialectRegion? lockedRegion,
    required DialectRegion detectedRegion,
    required String? detectedPhrase,
  }) {
    for (final text in candidateTexts) {
      final parsed = _parseSingleTextLocally(
        step: step,
        text: text,
        lockedRegion: lockedRegion,
        detectedRegion: detectedRegion,
        detectedPhrase: detectedPhrase,
      );
      if (parsed.isUnderstood) {
        return parsed;
      }
    }
    return AiParseResult(
      isUnderstood: false,
      detectedRegion: detectedRegion,
      detectedDialectPhrase: detectedPhrase,
    );
  }

  AiParseResult _parseSingleTextLocally({
    required KioskStep step,
    required String text,
    required DialectRegion? lockedRegion,
    required DialectRegion detectedRegion,
    required String? detectedPhrase,
  }) {
    if (_isConfirmStep(step)) {
      final regionalYes = <String>[
        if (lockedRegion == DialectRegion.chungcheong) ...[
          '기여',
          '기지',
          '그려',
          '그래유',
          '맞아유',
          '맞어유',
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
          );
        }
      }
      return AiParseResult(
        isUnderstood: false,
        detectedRegion: detectedRegion,
        detectedDialectPhrase: detectedPhrase,
      );
    }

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
        );
      }
      return AiParseResult(
        isUnderstood: false,
        detectedRegion: detectedRegion,
        detectedDialectPhrase: detectedPhrase,
      );
    }

    if (step == KioskStep.askTime) {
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
        );
      }

      return AiParseResult(
        isUnderstood: false,
        detectedRegion: detectedRegion,
        detectedDialectPhrase: detectedPhrase,
      );
    }

    if (step == KioskStep.askSeat) {
      if (text.contains('앞') || text.contains('창가') || text.contains('3')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '3',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
        );
      }
      if (text.contains('4')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '4',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
        );
      }
      if (text.contains('7')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '7',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
        );
      }
      if (text.contains('8') || text.contains('뒤')) {
        return AiParseResult(
          isUnderstood: true,
          extractedValue: '8',
          detectedRegion: detectedRegion,
          detectedDialectPhrase: detectedPhrase,
        );
      }
      return AiParseResult(
        isUnderstood: false,
        detectedRegion: detectedRegion,
        detectedDialectPhrase: detectedPhrase,
      );
    }

    return AiParseResult(
      isUnderstood: false,
      detectedRegion: detectedRegion,
      detectedDialectPhrase: detectedPhrase,
    );
  }
}