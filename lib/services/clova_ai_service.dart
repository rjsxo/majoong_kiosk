import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/kiosk_state_data.dart';

class ClovaAiService {
  static const String _clovaApiKey = String.fromEnvironment('CLOVA_API_KEY');
  static const String _endpoint =
      'https://clovastudio.stream.ntruss.com/testapp/v1/chat-completions/HCX-003';

  Future<AiParseResult> analyzeSpeech({
    required KioskStep currentStep,
    required String userSpeech,
  }) async {
    final trimmed = userSpeech.trim();
    if (trimmed.isEmpty) {
      return const AiParseResult(isUnderstood: false);
    }

    if (currentStep == KioskStep.askDate) {
      final dateRes = _parseDateExpression(trimmed);
      debugPrint('[DATE PARSER] 입력: "$trimmed" -> 날짜: ${dateRes.extractedValue}');
      if (dateRes.isUnderstood) return dateRes;
    }

    if (_clovaApiKey.isNotEmpty) {
      try {
        final systemPrompt = '''
당신은 시외버스터미널의 사투리 및 구어체 전문 AI 매표원입니다. 전국 각 지역의 다양한 사투리와 어르신들의 말투를 완벽하게 이해해야 합니다.
현재 단계(${currentStep.name})에 맞춰 어르신의 발화를 분석해 반드시 한 줄의 JSON으로만 응답하세요.
형식: {"understood": true/false, "affirmative": true/false/null, "value": "추출값"}
- 재확인 단계(confirmDestination, confirmTime, confirmSeat):
  * 긍정 표현 (경상도/전라도/충청도/제주도 방언 포함: "응", "어", "그래", "맞어", "맞다", "기여", "기지", "맞소", "좋소", "허여", "그라지", "그렇고말고", "당연하지", "예", "네"): affirmative: true
  * 부정 표현 ("아니", "아녀", "아뇨", "틀려", "아이다", "시어", "글쎄"): affirmative: false
- 목적지 단계(askDestination): 조사(으로, 로, 에서, 까지, 행 등)를 완전히 제외한 순수 도착지 지명(예: 부여, 서산, 규암, 안산, 서울)만 value에 저장.
- 날짜 단계(askDate): "내일", "모레", "글피", "11월 20일", "20일" 등 어르신이 말한 날짜를 계산해 YYYYMMDD 형식(예: 20261120)으로 value에 저장.
- 시간 단계(askTime): "제일 빠른 거/지금/첫차"면 "FASTEST", 특정 시간이면 "14:30", "17:40" 형식으로 value에 저장.
- 좌석 단계(askSeat): 원하는 좌석 번호 숫자("3", "4", "7", "8")만 value에 저장.
''';

        debugPrint('[CLOVA AI 요청] 단계: ${currentStep.name} | 발화: "$trimmed"');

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
              {'role': 'user', 'content': trimmed},
            ],
            'maxTokens': 120,
            'temperature': 0.1,
          }),
        )
            .timeout(const Duration(seconds: 5));

        final decodedBody = utf8.decode(response.bodyBytes);
        debugPrint('[CLOVA AI 응답] 상태: ${response.statusCode} | 본문: $decodedBody');

        if (response.statusCode == 200) {
          final body = jsonDecode(decodedBody);
          final content =
              body['result']?['message']?['content']?.toString() ?? '';
          final jsonStart = content.indexOf('{');
          final jsonEnd = content.lastIndexOf('}');
          if (jsonStart != -1 && jsonEnd != -1) {
            final parsed =
            jsonDecode(content.substring(jsonStart, jsonEnd + 1))
            as Map<String, dynamic>;
            String? val = parsed['value']?.toString();
            if (currentStep == KioskStep.askDestination && val != null) {
              val = _stripKoreanParticles(val);
            }
            return AiParseResult(
              isUnderstood: parsed['understood'] == true,
              isAffirmative: parsed['affirmative'] as bool?,
              extractedValue: val,
            );
          }
        }
      } catch (e) {
        debugPrint('[CLOVA AI EXCEPTION] $e -> 로컬 파서 전환');
      }
    }

    final localResult = _localDialectParser(currentStep, trimmed);
    debugPrint(
      '[LOCAL PARSER] 인식: ${localResult.isUnderstood} | 긍정: ${localResult.isAffirmative} | 값: ${localResult.extractedValue}',
    );
    return localResult;
  }

  String _stripKoreanParticles(String raw) {
    var s = raw.trim();
    const suffixes = ['으로', '로', '에서', '까지', '행', '가는', '갈래', '가유'];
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

    final monthDayMatch = RegExp(r'(\d{1,2})\s*월\s*(\d{1,2})\s*일?').firstMatch(text);
    if (monthDayMatch != null) {
      final m = int.parse(monthDayMatch.group(1)!);
      final d = int.parse(monthDayMatch.group(2)!);
      var target = DateTime(today.year, m, d);
      if (target.isBefore(today)) {
        target = DateTime(today.year + 1, m, d);
      }
      return AiParseResult(isUnderstood: true, extractedValue: _formatYmd(target));
    }

    final dayOnlyMatch = RegExp(r'(\d{1,2})\s*일').firstMatch(text);
    if (dayOnlyMatch != null) {
      final d = int.parse(dayOnlyMatch.group(1)!);
      var target = DateTime(today.year, today.month, d);
      if (target.isBefore(today)) {
        target = DateTime(today.year, today.month + 1, d);
      }
      return AiParseResult(isUnderstood: true, extractedValue: _formatYmd(target));
    }

    return const AiParseResult(isUnderstood: false);
  }

  String _formatYmd(DateTime dt) =>
      '${dt.year}${dt.month.toString().padLeft(2, '0')}${dt.day.toString().padLeft(2, '0')}';

  AiParseResult _localDialectParser(KioskStep step, String text) {
    if (step == KioskStep.confirmDestination ||
        step == KioskStep.confirmTime ||
        step == KioskStep.confirmSeat) {

      final yesWords = [
        '네', '예', '응', '어', '맞아', '맞어', '맞소', '그래', '기여', '기지', '좋아',
        '맞아요', '주이소', '허여', '그라지', '그렇고말고', '당연하지', '맞다', '좋소'
      ];
      final noWords = ['아니', '아녀', '아뇨', '다른', '딴', '틀려', '말고', '아이다', '시어'];

      for (final w in noWords) {
        if (text.contains(w)) {
          return const AiParseResult(isUnderstood: true, isAffirmative: false);
        }
      }
      for (final w in yesWords) {
        if (text.contains(w)) {
          return const AiParseResult(isUnderstood: true, isAffirmative: true);
        }
      }
      return const AiParseResult(isUnderstood: false);
    }

    if (step == KioskStep.askDestination) {
      const knownCities = [
        '안산', '서울', '대전', '부산', '인천', '청주', '광주', '대구', '울산', '수원',
        '성남', '고양', '용인', '부천', '안양', '평택', '시흥', '김포', '서산', '부여',
        '춘천', '원주', '강릉', '속초', '충주', '제천', '천안', '공주', '보령', '아산',
        '당진', '규암', '태안', '유성', '전주', '군산', '익산', '정읍', '목포', '여수', '순천'
      ];
      for (final city in knownCities) {
        if (text.contains(city)) {
          return AiParseResult(isUnderstood: true, extractedValue: city);
        }
      }
      final cleaned = _stripKoreanParticles(text.split(' ').first.replaceAll(RegExp(r'[^가-힣]'), ''));
      if (cleaned.length >= 2) {
        return AiParseResult(isUnderstood: true, extractedValue: cleaned);
      }
      return const AiParseResult(isUnderstood: false);
    }

    if (step == KioskStep.askTime) {
      if (text.contains('빠른') || text.contains('지금') || text.contains('첫') || text.contains('아무')) {
        return const AiParseResult(isUnderstood: true, extractedValue: 'FASTEST');
      }

      final timeRegex = RegExp(r'(\d{1,2})\s*시\s*(\d{1,2})?\s*분?');
      final match = timeRegex.firstMatch(text);
      if (match != null) {
        int hour = int.parse(match.group(1)!);
        int min = int.tryParse(match.group(2) ?? '0') ?? 0;
        if ((text.contains('오후') || text.contains('저녁')) && hour < 12) {
          hour += 12;
        }
        final formattedTime = '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
        return AiParseResult(isUnderstood: true, extractedValue: formattedTime);
      }

      final numMatch = RegExp(r'(\d{1,2})').firstMatch(text);
      if (numMatch != null) {
        int hour = int.parse(numMatch.group(1)!);
        if ((text.contains('오후') || text.contains('저녁')) && hour < 12) {
          hour += 12;
        }
        return AiParseResult(isUnderstood: true, extractedValue: '${hour.toString().padLeft(2, '0')}:00');
      }

      return const AiParseResult(isUnderstood: false);
    }

    if (step == KioskStep.askSeat) {
      if (text.contains('앞') || text.contains('창가') || text.contains('3')) {
        return const AiParseResult(isUnderstood: true, extractedValue: '3');
      }
      if (text.contains('4')) {
        return const AiParseResult(isUnderstood: true, extractedValue: '4');
      }
      if (text.contains('7')) {
        return const AiParseResult(isUnderstood: true, extractedValue: '7');
      }
      if (text.contains('8') || text.contains('뒤')) {
        return const AiParseResult(isUnderstood: true, extractedValue: '8');
      }
      return const AiParseResult(isUnderstood: false);
    }

    return const AiParseResult(isUnderstood: false);
  }
}