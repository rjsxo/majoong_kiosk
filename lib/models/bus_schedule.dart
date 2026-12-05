// ==================== [구간 시작: 버스 배차 모델 클래스 (BusSchedule)] ====================
// [역할] 국토교통부 TAGO API에서 받아온 시외버스 1건의 배차 정보를 앱 내부 객체로 표현하는 데이터 모델
// [이론] (2장: Model Class), (6장: JSON → 모델 객체 변환), (7장: MVVM의 Model 계층)
class BusSchedule {
  // -------------------- [필드 선언 구간] --------------------
  // [역할] 노선ID, 출발지, 도착지, 출발예정시각(YYYYMMDDHHMM), 도착예정시각, 등급, 요금 보관
  // [이론] (2장: final 불변 필드 — const 생성자를 선언하려면 모든 인스턴스 필드가 final이어야 함)
  final String routeId;
  final String depPlaceNm;
  final String arrPlaceNm;
  final String depPlandTime;
  final String arrPlandTime;
  final String gradeNm;
  final int charge;

  // -------------------- [생성자 구간] --------------------
  // [역할] 모든 배차 속성을 필수로 전달받아 불변 BusSchedule 객체 생성
  // [이론] (2장: const 생성자), (2장: Named Parameters 중괄호 {}), (2장: required 필수 인자 + this.필드 축약 초기화)
  const BusSchedule({
    required this.routeId,
    required this.depPlaceNm,
    required this.arrPlaceNm,
    required this.depPlandTime,
    required this.arrPlandTime,
    required this.gradeNm,
    required this.charge,
  });

  // -------------------- [파생값 Getter 구간: 화면 표시용 시각 / 비교용 DateTime] --------------------
  // [역할] 12자리 문자열('202611081410')을 화면 표시·음성 안내용 'HH:mm'('14:10') 형태로 가공해 반환
  // [이론] (2장: Getter get 키워드 — () 없이 속성처럼 접근), (2장: 문자열 보간 '$hour:$min'), (4장: 원본 상태에서 계산하는 파생값)
  String get formattedDepTime {
    if (depPlandTime.length >= 12) {
      final hour = depPlandTime.substring(8, 10);
      final min = depPlandTime.substring(10, 12);
      return '$hour:$min';
    }
    return depPlandTime;
  }

  // [역할] 12자리 문자열을 DateTime 객체로 변환하여 현재 시각 이후 잔여 배차 필터링(isAfter)에 사용
  // [이론] (2장: Nullable 타입 DateTime? — 파싱 실패 시 null 반환), (2장: Getter), (4장: 파생값)
  DateTime? get depDateTime {
    if (depPlandTime.length >= 12) {
      final y = int.tryParse(depPlandTime.substring(0, 4));
      final m = int.tryParse(depPlandTime.substring(4, 6));
      final d = int.tryParse(depPlandTime.substring(6, 8));
      final h = int.tryParse(depPlandTime.substring(8, 10));
      final min = int.tryParse(depPlandTime.substring(10, 12));
      if (y != null && m != null && d != null && h != null && min != null) {
        return DateTime(y, m, d, h, min);
      }
    }
    return null;
  }

  // -------------------- [JSON 역직렬화 구간] --------------------
  // [역할] TAGO API 응답의 JSON Map 데이터를 타입 안전한 BusSchedule 객체로 변환 (필드 누락 시 기본값 방어)
  // [이론] (6장: factory fromJson 생성자 — jsonDecode 결과 Map<String, dynamic>을 모델 객체로 변환), (2장: Null 병합 연산자 ??)
  factory BusSchedule.fromJson(Map<String, dynamic> json) {
    return BusSchedule(
      routeId: (json['routeId'] ?? 'ROUTE_01').toString(),
      depPlaceNm: (json['depPlaceNm'] ?? '천안').toString(),
      arrPlaceNm: (json['arrPlaceNm'] ?? '서울').toString(),
      depPlandTime: (json['depPlandTime'] ?? '202611081410').toString(),
      arrPlandTime: (json['arrPlandTime'] ?? '202611081520').toString(),
      gradeNm: (json['gradeNm'] ?? '우등').toString(),
      charge: int.tryParse(json['charge'].toString()) ?? 9800,
    );
  }
}
// ==================== [구간 끝: BusSchedule] ====================