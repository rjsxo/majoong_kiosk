// [역할] 배차 데이터 모델(BusSchedule)과 실제 공공데이터 API 통신 서비스(TagoBusService) 불러오기
// [이론] (2장: Dart library와 import)
import '../models/bus_schedule.dart';
import '../services/tago_bus_service.dart';

// ==================== [구간 시작: 배차 조회 저장소 계약 인터페이스 (BusRepository)] ====================
// [역할] ViewModel이 구체적인 통신 구현(TagoBusService)에 직접 의존하지 않도록 배차 조회 메서드의 약속(계약)만 정의
// [이론] (7장: Repository 계약 — abstract class로 공통 타입 선언, ViewModel·UI 수정 없이 실제 API/Demo 공급자 교체 가능), (5장: Future<T> 비동기 반환형), (2장: Named Parameters + required)
abstract class BusRepository {
  Future<List<BusSchedule>> getSchedulesForDate({
    required String departure,
    required String destination,
    required DateTime date,
  });
}
// ==================== [구간 끝: BusRepository] ====================

// ==================== [구간 시작: TAGO 배차 조회 구현체 (TagoBusRepository)] ====================
// [역할] BusRepository 계약을 구현하여 TagoBusService 호출 → 날짜 형식 변환 → 출발 시각 오름차순 정렬 후 ViewModel에 전달
// [이론] (7장: implements 계약 구현, MVVM의 Repository 계층 — 데이터 조회·가공 책임을 ViewModel에서 분리), (7장: 생성자를 통한 의존성 주입 DI)
class TagoBusRepository implements BusRepository {
  // -------------------- [의존성 필드 및 생성자 구간] --------------------
  // [역할] 실제 HTTP 통신을 담당하는 TagoBusService 객체를 외부(main.dart)에서 주입받아 보관
  // [이론] (2장: final 불변 필드 + const 생성자 + required this.service)
  final TagoBusService service;

  const TagoBusRepository({required this.service});

  // -------------------- [특정 날짜 배차 조회 및 정렬 메서드 구간] --------------------
  // [역할] DateTime을 TAGO API용 8자리 문자열('YYYYMMDD')로 변환해 배차를 조회하고, 출발 시각순으로 정렬해 반환
  // [이론] (2장: @override 메서드 재정의, 문자열 보간), (5장: Future/async/await 비동기 처리, try/catch 예외 처리), (2장: List.sort에 화살표 익명 함수 Callback (a, b) => ... 전달)
  @override
  Future<List<BusSchedule>> getSchedulesForDate({
    required String departure,
    required String destination,
    required DateTime date,
  }) async {
    final ymd =
        '${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
    try {
      final list = await service.fetchSchedules(
        depCity: departure,
        arrCity: destination,
        dateYmd: ymd,
      );

      // [역할] 조회된 배차 목록을 출발 시각(depPlandTime) 오름차순으로 정렬하여 첫차(first)·막차(last) 기준 확정
      list.sort((a, b) => a.depPlandTime.compareTo(b.depPlandTime));
      return list;
    } catch (_) {
      // [역할] 통신 오류나 예외 발생 시 앱 중단 대신 빈 목록을 반환해 ViewModel이 '배차 없음' 흐름으로 안전하게 분기하도록 처리
      return [];
    }
  }
}
// ==================== [구간 끝: TagoBusRepository] ====================