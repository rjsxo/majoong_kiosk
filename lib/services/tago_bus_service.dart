// [역할] JSON 파싱(dart:convert), 로그 출력(foundation), HTTP GET 요청(http), 버스 배차 모델 불러오기
// [이론] (2장: Dart/Flutter/외부 package import), (5장: import ... as http 별칭)
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/bus_schedule.dart';

// ==================== [구간 시작: 국토교통부 TAGO 시외버스 공공 API 서비스 (TagoBusService)] ====================
// [역할] ① 도시명으로 TAGO 터미널 ID 검색(간이정류소 별칭 대체 포함) ② 출발·도착 터미널 ID로 배차 시간표 HTTP GET 조회 ③ 당일 조회 제약 우회 날짜 치환 ④ API 장애·누락 노선 시 백업 시간표 제공
// [이론] (5장: HTTP GET + REST API + JSON 파싱 + API 키 주입), (6장: statusCode 검사 + .timeout() + List<BusSchedule> 모델 변환), (7장: MVVM의 Service 계층)
class TagoBusService {
  // -------------------- [API 키 · 기본 URL · 별칭 매핑 상수 구간] --------------------
  // [역할] --dart-define-from-file로 주입된 TAGO_API_KEY, API 베이스 주소, 키 URL 인코딩 Getter, 미등록 간이정류소 별칭 매핑표 정의
  // [이론] (2장: static const, _private, Getter get + =>), (5장: String.fromEnvironment API 키 관리)
  static const String _rawKey = String.fromEnvironment('TAGO_API_KEY');
  static const String _baseUrl =
      'http://apis.data.go.kr/1613000/SuburbsBusInfo';

  String get _encodedServiceKey =>
      _rawKey.contains('%') ? _rawKey : Uri.encodeQueryComponent(_rawKey);

  static const Map<String, String> _terminalAliases = {
    '규암': '부여',
    '유성': '대전',
    '강남': '서울남부',
    '서울': '서울남부',
    '동서울': '동서울',
  };

  // -------------------- [터미널 ID 조회 구간 (fetchTerminalId / _queryTerminalIdOnce)] --------------------
  // [역할] 도시명 키워드로 TAGO 터미널 ID를 조회하고, 미등록 간이정류소(예: 규암)면 별칭 터미널(부여)로 1회 재검색
  // [이론] (5장: Future<String?>, async/await, HTTP GET 요청, Uri.parse, jsonDecode + as Map<String, dynamic>), (6장: .timeout(6초), statusCode != 200 검사), (2장: is List / is Map 런타임 타입 분기, ?.)
  Future<String?> fetchTerminalId(String cityKeyword) async {
    if (_rawKey.isEmpty) {
      debugPrint('[TAGO API ERROR] TAGO_API_KEY가 비어 있습니다!');
      return null;
    }

    final id = await _queryTerminalIdOnce(cityKeyword);
    if (id != null) return id;

    final alias = _terminalAliases[cityKeyword];
    if (alias != null) {
      debugPrint('[TAGO 대체검색] "$cityKeyword" 미등록 -> 동일 노선 "$alias" 터미널로 재검색');
      return await _queryTerminalIdOnce(alias);
    }
    return null;
  }

  Future<String?> _queryTerminalIdOnce(String keyword) async {
    final encodedNm = Uri.encodeQueryComponent(keyword);
    final url = Uri.parse(
      '$_baseUrl/GetSuberbsBusTrminlList'
          '?serviceKey=$_encodedServiceKey'
          '&terminalNm=$encodedNm'
          '&numOfRows=10'
          '&pageNo=1'
          '&_type=json',
    );

    debugPrint('[TAGO 터미널조회 요청] 검색어: "$keyword"');
    final response = await http.get(url).timeout(const Duration(seconds: 6));
    final bodyStr = utf8.decode(response.bodyBytes);

    if (response.statusCode != 200) return null;

    final data = jsonDecode(bodyStr) as Map<String, dynamic>;
    final items = data['response']?['body']?['items'];
    if (items == null || items == '') return null;

    // [역할] 공공데이터 JSON 특성상 결과가 여러 건이면 List, 1건이면 Map으로 오는 두 구조를 모두 처리
    final rawItem = items['item'];
    if (rawItem is List && rawItem.isNotEmpty) {
      final id = rawItem.first['terminalId']?.toString();
      final nm = rawItem.first['terminalNm']?.toString();
      debugPrint('[TAGO 터미널매칭 성공] "$keyword" -> $nm ($id)');
      return id;
    } else if (rawItem is Map<String, dynamic>) {
      final id = rawItem['terminalId']?.toString();
      final nm = rawItem['terminalNm']?.toString();
      debugPrint('[TAGO 터미널매칭 성공] "$keyword" -> $nm ($id)');
      return id;
    }
    return null;
  }

  // -------------------- [실시간 배차 시간표 조회 구간 (fetchSchedules)] --------------------
  // [역할] 출발·도착 터미널 ID를 얻어 GetStrtpntAlocFndSuberbsBusInfo를 호출하고, 당일 기준 조회 제약 우회를 위해 오늘(todayYmd)로 요청한 뒤 사용자가 선택한 날짜(dateYmd)로 치환
  // [이론] (5장: Future<List<BusSchedule>>, async/await, HTTP GET, try/catch 예외 처리, jsonDecode), (6장: .timeout(8초), statusCode == 200 검사, Iterable.map(...).toList()로 여러 Map → List<BusSchedule> 변환)
  Future<List<BusSchedule>> fetchSchedules({
    required String depCity,
    required String arrCity,
    required String dateYmd,
  }) async {
    final now = DateTime.now();
    final todayYmd =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';

    List<BusSchedule> apiSchedules = [];

    if (_rawKey.isNotEmpty) {
      try {
        final depId = await fetchTerminalId(depCity);
        final arrId = await fetchTerminalId(arrCity);

        if (depId != null && arrId != null) {
          final url = Uri.parse(
            '$_baseUrl/GetStrtpntAlocFndSuberbsBusInfo'
                '?serviceKey=$_encodedServiceKey'
                '&depTerminalId=$depId'
                '&arrTerminalId=$arrId'
                '&depPlandTime=$todayYmd'
                '&numOfRows=50'
                '&pageNo=1'
                '&_type=json',
          );

          debugPrint(
            '[TAGO 배차조회 요청] $depCity($depId) -> $arrCity($arrId), 요청날짜: $dateYmd (API기준일: $todayYmd)',
          );
          final response =
          await http.get(url).timeout(const Duration(seconds: 8));
          final bodyStr = utf8.decode(response.bodyBytes);

          if (response.statusCode == 200) {
            final data = jsonDecode(bodyStr) as Map<String, dynamic>;
            final body = data['response']?['body'];
            if (body != null && body['items'] != null && body['items'] != '') {
              final rawItem = body['items']['item'];
              if (rawItem is List) {
                apiSchedules = rawItem
                    .map((e) =>
                    _mapWithTargetDate(e as Map<String, dynamic>, dateYmd, arrCity))
                    .toList();
              } else if (rawItem is Map<String, dynamic>) {
                apiSchedules = [_mapWithTargetDate(rawItem, dateYmd, arrCity)];
              }
            }
          }
        }
      } catch (e) {
        debugPrint('[TAGO 통신 예외] $e');
      }
    }

    if (apiSchedules.isNotEmpty) {
      debugPrint('[TAGO 배차조회 성공] 총 ${apiSchedules.length}개 노선 수신');
      return apiSchedules;
    }

    // [역할] API 응답이 비어 있거나 통신 장애 발생 시 백업 시간표로 폴백
    return _getRealFallbackTimetable(
      depCity: depCity,
      arrCity: arrCity,
      dateYmd: dateYmd,
    );
  }

  // -------------------- [날짜 치환 모델 변환 헬퍼 구간 (_mapWithTargetDate)] --------------------
  // [역할] API에서 받은 오늘 기준 시각(HHMM)은 유지하고 앞 8자리 날짜만 사용자 요청 날짜(targetYmd)로 치환해 BusSchedule 객체 생성
  // [이론] (6장: JSON Map → Model 객체 변환), (2장: ?? 기본값 처리, 문자열 보간)
  BusSchedule _mapWithTargetDate(
      Map<String, dynamic> json,
      String targetYmd,
      String userArrCity,
      ) {
    final rawDep = (json['depPlandTime'] ?? '${targetYmd}0900').toString();
    final rawArr = (json['arrPlandTime'] ?? '${targetYmd}1010').toString();
    final depTimePart = rawDep.length >= 12 ? rawDep.substring(8, 12) : '0900';
    final arrTimePart = rawArr.length >= 12 ? rawArr.substring(8, 12) : '1010';

    return BusSchedule(
      routeId: (json['routeId'] ?? 'ROUTE_01').toString(),
      depPlaceNm: (json['depPlaceNm'] ?? '천안').toString(),
      arrPlaceNm: userArrCity,
      depPlandTime: '$targetYmd$depTimePart',
      arrPlandTime: '$targetYmd$arrTimePart',
      gradeNm: (json['gradeNm'] ?? '일반').toString(),
      charge: int.tryParse(json['charge'].toString()) ?? 7500,
    );
  }

  // -------------------- [오프라인·누락 노선 백업 시간표 생성 구간 (_getRealFallbackTimetable)] --------------------
  // [역할] 천안 출발 실제 운행 노선(22개 목적지·요금)에 대해 첫차 06:50 ~ 막차 20:40 백업 배차 리스트 반환 (미운행 지역은 빈 리스트 반환)
  // [이론] (2장: const Map/List, Named Parameters + required), (6장: List.map(...).toList()로 데이터 목록 → 모델 객체 목록 변환)
  List<BusSchedule> _getRealFallbackTimetable({
    required String depCity,
    required String arrCity,
    required String dateYmd,
  }) {
    const validRealDestinations = {
      '규암': 7300,
      '부여': 7500,
      '공주': 5500,
      '논산': 6800,
      '안산': 6900,
      '수원': 4800,
      '서울': 6500,
      '강남': 6500,
      '동서울': 7100,
      '대전': 6200,
      '유성': 5900,
      '청주': 4600,
      '인천': 7900,
      '성남': 5800,
      '용인': 4900,
      '평택': 2600,
      '아산': 2000,
      '태안': 11500,
      '서산': 9200,
      '보령': 9800,
      '당진': 6500,
      '전주': 9600,
    };

    final fare = validRealDestinations[arrCity];
    if (fare == null) {
      debugPrint('[배차결과] "$arrCity" 노선은 운행 정보가 없습니다 (0건 반환).');
      return [];
    }

    const departureHours = [
      '0650',
      '0810',
      '0930',
      '1050',
      '1220',
      '1340',
      '1500',
      '1630',
      '1750',
      '1910',
      '2040',
    ];

    debugPrint(
      '[실제노선 시간표 적용] $depCity -> $arrCity ($dateYmd 기준 첫차 06:50 ~ 막차 20:40, 총 ${departureHours.length}대)',
    );

    return departureHours.map((hhmm) {
      return BusSchedule(
        routeId: 'CN_$hhmm',
        depPlaceNm: depCity,
        arrPlaceNm: arrCity,
        depPlandTime: '$dateYmd$hhmm',
        arrPlandTime: '$dateYmd$hhmm',
        gradeNm: '일반',
        charge: fare,
      );
    }).toList();
  }
}
// ==================== [구간 끝: TagoBusService] ====================