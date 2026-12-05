// [역할] Material UI 위젯, 11단계 예매 상태 열거형, ViewModel 참조 불러오기
// [이론] (2장: import), (7장: MVVM의 View 계층 하위 위젯)
import 'package:flutter/material.dart';
import '../../models/kiosk_state_data.dart';
import '../../viewmodels/kiosk_view_model.dart';

// ==================== [구간 시작: 얼굴 비가림 반응형 정보 카드 위젯 (StepOverlayCard)] ====================
// [역할] 매표원의 얼굴·눈맞춤을 가리지 않도록 가슴 위치(Alignment(0.0, 0.28))에 발화 배너·경로 바·단계별 카드(날짜/시간표/좌석/결제/완료)를 화면 크기에 비례해 렌더링
// [이론] (4장: StatelessWidget — 부모 KioskScreen이 전달한 vm을 읽어 선언적으로 UI 구성), (3장: 긴 UI 코드를 의미 있는 보조 메서드(_build*)로 분리하는 리팩터링)
class StepOverlayCard extends StatelessWidget {
  final KioskViewModel vm;

  const StepOverlayCard({super.key, required this.vm});

  // -------------------- [반응형 레이아웃 및 전체 카드 배치 구간 (build)] --------------------
  // [역할] LayoutBuilder로 기기 너비·높이 제약을 읽어 배율(scale: 0.85~1.4)을 계산하고, 가슴 위치에 세로 스크롤 가능한 카드 영역 배치
  // [이론] (3장: Flutter Layout Constraints 원리 — LayoutBuilder로 부모 BoxConstraints 읽기, Align, ConstrainedBox, SingleChildScrollView 세로 overflow 방지, Column의 mainAxisSize/crossAxisAlignment),
  //       (5장: Collection if + spread ... — vm.isListening일 때만 마이크 배너 포함), (8장: clamp로 값 범위 제한)
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final scale = (w / 400.0).clamp(0.85, 1.4);
        return Align(
          alignment: const Alignment(0.0, 0.28),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: w * 0.92,
              maxHeight: h * 0.52,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (vm.isListening) ...[
                    _buildSpeakNowBanner(scale),
                    SizedBox(height: 10 * scale),
                  ],

                  _buildCenterRouteBar(scale),

                  SizedBox(height: 10 * scale),

                  _buildBottomStageCard(scale),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // -------------------- [상단 마이크 경청 배너 구간 (_buildSpeakNowBanner)] --------------------
  // [역할] STT 마이크가 열려 있을 때(vm.isListening == true) 초록색 알약 배너로 '지금 말하세요!' 표시
  // [이론] (3장: Center, Container + BoxDecoration(borderRadius: 999, boxShadow), Row(mainAxisSize: MainAxisSize.min), Icon, SizedBox, Text)
  Widget _buildSpeakNowBanner(double scale) {
    return Center(
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: 22 * scale,
          vertical: 9 * scale,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF16A34A),
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [
            BoxShadow(
              color: Colors.black45,
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.mic, color: Colors.white, size: 24 * scale),
            SizedBox(width: 8 * scale),
            Text(
              '지금 말하세요!',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20 * scale,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------- [중앙 출발지 → 도착지·날짜 경로 바 구간 (_buildCenterRouteBar)] --------------------
  // [역할] 출발지(천안), 선택된 도착지(없으면 '대기 중'), 선택 날짜 배지를 한 줄로 표시하며 좁은 화면에서는 자동 축소
  // [이론] (3장: FittedBox(BoxFit.scaleDown) 가로 overflow 방지, Row, Padding, Container, BoxDecoration), (2장: 문자열 보간, 삼항 연산자), (5장: Collection if + spread ...)
  Widget _buildCenterRouteBar(double scale) {
    final hasDest = vm.selectedDestination != null;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 16 * scale,
        vertical: 12 * scale,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.75),
        borderRadius: BorderRadius.circular(16 * scale),
        border: Border.all(color: Colors.white24, width: 1.5),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.directions_bus, color: Colors.amberAccent, size: 26),
            const SizedBox(width: 8),
            Text(
              '출발지: ${vm.departureCity}',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20 * scale,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Icon(Icons.arrow_forward, color: Colors.amberAccent, size: 24),
            ),
            Text(
              hasDest ? '도착지: ${vm.selectedDestination}' : '도착지: 대기 중',
              style: TextStyle(
                color: hasDest ? Colors.greenAccent : Colors.white70,
                fontSize: 20 * scale,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (hasDest) ...[
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  vm.formattedSelectedDate,
                  style: TextStyle(
                    color: Colors.amberAccent,
                    fontSize: 15 * scale,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // -------------------- [단계별 하단 정보 카드 분기 구간 (_buildBottomStageCard)] --------------------
  // [역할] 현재 KioskStep 값에 따라 날짜 재질문 / 배차 시간표 / 좌석 선택 / 카드 투입 안내 / 결제 카운트다운 / 예매 완료 카드를 선택적으로 반환
  // [이론] (2장: switch case 분기, Null-aware ?. 및 ??), (4장: 선언형 UI — 현재 상태에 맞는 위젯 반환), (3장: Flexible 가로 넘침 방지, SizedBox.shrink() 빈 공간),
  //       (2장/4장: GestureDetector onTap: vm.insertCardAndPay — 함수 호출()이 아닌 함수 값 자체를 Callback으로 전달), (5장/6장: CircularProgressIndicator 진행 표시)
  Widget _buildBottomStageCard(double scale) {
    switch (vm.step) {
      case KioskStep.askDate:
        return _cardContainer(
          scale: scale,
          child: Column(
            children: [
              Text(
                '당일 남은 배차가 없습니다',
                style: TextStyle(
                  color: Colors.amberAccent,
                  fontSize: 18 * scale,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 6 * scale),
              Text(
                '출발하실 날짜를 말씀해 주세요 (예: "내일", "모레")\n[확인 ${vm.noScheduleRetryCount}/3회]',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 15 * scale),
              ),
            ],
          ),
        );

      case KioskStep.askTime:
      case KioskStep.confirmTime:
        return _buildScheduleCard(scale);

      case KioskStep.askSeat:
      case KioskStep.confirmSeat:
        return _buildSeatCard(scale);

    // [이벤트: onTap — 결제 안내 카드 박스 터치 시 모의 결제 진행]
      case KioskStep.paymentGuide:
        return GestureDetector(
          onTap: vm.insertCardAndPay,
          child: _cardContainer(
            scale: scale,
            bgColor: const Color(0xFFEA580C).withOpacity(0.9),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.credit_card, color: Colors.white, size: 30 * scale),
                SizedBox(width: 12 * scale),
                Flexible(
                  child: Text(
                    '아래쪽 투입구에 카드를 넣어주세요\n(터치 시 결제 진행)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18 * scale,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

      case KioskStep.paymentProcessing:
        return _cardContainer(
          scale: scale,
          child: Column(
            children: [
              const CircularProgressIndicator(color: Colors.amberAccent),
              SizedBox(height: 10 * scale),
              Text(
                '카드 결제 진행 중... (${vm.paymentCountdown}초 후 완료)',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.amberAccent,
                  fontSize: 19 * scale,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        );

      case KioskStep.completed:
        return _cardContainer(
          scale: scale,
          bgColor: const Color(0xFF15803D).withOpacity(0.95),
          child: Column(
            children: [
              Text(
                '예매가 완료되었습니다!',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22 * scale,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 8 * scale),
              Text(
                '${vm.departureCity} ➔ ${vm.selectedDestination} (${vm.formattedSelectedDate} ${vm.selectedSchedule?.formattedDepTime ?? ''})\n좌석: ${vm.selectedSeat}번  |  요금: ${vm.selectedSchedule?.charge ?? 7500}원',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16 * scale,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );

      default:
        return const SizedBox.shrink();
    }
  }

  // -------------------- [배차 시간표 칩 목록 카드 구간 (_buildScheduleCard)] --------------------
  // [역할] 조회된 배차 목록(vm.availableSchedules)을 Wrap으로 자동 줄바꿈 배치하고, 선택된 시간표를 초록색 테두리로 강조
  // [이론] (3장: Wrap(spacing, runSpacing) 자동 줄바꿈 배치), (6장: 빈 목록 분기 schedules.isEmpty, 데이터 목록 List<BusSchedule>을 .map(...).toList()로 위젯 목록 List<Widget> 변환)
  Widget _buildScheduleCard(double scale) {
    final schedules = vm.availableSchedules;
    if (schedules.isEmpty) {
      return _cardContainer(
        scale: scale,
        child: Text(
          '예약 가능한 배차 시간이 없습니다.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.redAccent,
            fontSize: 18 * scale,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    }

    final firstTime = schedules.first.formattedDepTime;
    final lastTime = schedules.last.formattedDepTime;

    return _cardContainer(
      scale: scale,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${vm.formattedSelectedDate} 배차 시간 ($firstTime ~ $lastTime, 총 ${schedules.length}대)',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.amberAccent,
              fontSize: 16 * scale,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 8 * scale),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8 * scale,
            runSpacing: 6 * scale,
            children: schedules.map((s) {
              final isSelected =
                  vm.selectedSchedule?.formattedDepTime == s.formattedDepTime;
              return Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 10 * scale,
                  vertical: 5 * scale,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.greenAccent.shade700
                      : Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8 * scale),
                  border: Border.all(
                    color: isSelected ? Colors.white : Colors.white38,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Text(
                  s.formattedDepTime,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15 * scale,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // -------------------- [잔여 좌석 및 요금 표시 카드 구간 (_buildSeatCard)] --------------------
  // [역할] 잔여 좌석 번호(['3','4','7','8'])에 위치 설명(앞/뒤·창가/통로)을 매핑해 Wrap으로 표시하고 선택 좌석을 강조
  // [이론] (2장: Map 키 조회 seatDescriptions[seatNo] + ?? 기본값), (3장/6장: Wrap + List.map(...).toList() 반복 UI 구성)
  Widget _buildSeatCard(double scale) {
    final seatDescriptions = {
      '3': '3번(앞·창가)',
      '4': '4번(앞·통로)',
      '7': '7번(뒤·창가)',
      '8': '8번(뒤·통로)',
    };

    return _cardContainer(
      scale: scale,
      child: Column(
        children: [
          Text(
            '좌석 선택 (요금: ${vm.selectedSchedule?.charge ?? 7500}원)',
            style: TextStyle(
              color: Colors.amberAccent,
              fontSize: 17 * scale,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 8 * scale),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8 * scale,
            runSpacing: 8 * scale,
            children: vm.availableSeats.map((seatNo) {
              final isSelected = vm.selectedSeat == seatNo;
              return Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 12 * scale,
                  vertical: 7 * scale,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF16A34A)
                      : Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10 * scale),
                  border: Border.all(
                    color: isSelected ? Colors.amberAccent : Colors.white38,
                    width: isSelected ? 2.5 : 1,
                  ),
                ),
                child: Text(
                  seatDescriptions[seatNo] ?? '$seatNo번',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15 * scale,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // -------------------- [공통 반투명 카드 래퍼 헬퍼 구간 (_cardContainer)] --------------------
  // [역할] 모든 단계 카드의 공통 여백·반투명 배경·둥근 모서리·테두리 스타일을 재사용
  // [이론] (2장: Named Parameters + required + Nullable Color? + ??), (3장: Container + BoxDecoration 스타일 공통화)
  Widget _cardContainer({
    required double scale,
    required Widget child,
    Color? bgColor,
  }) {
    return Container(
      padding: EdgeInsets.all(12 * scale),
      decoration: BoxDecoration(
        color: bgColor ?? Colors.black.withOpacity(0.75),
        borderRadius: BorderRadius.circular(16 * scale),
        border: Border.all(color: Colors.white24),
      ),
      child: child,
    );
  }
}
// ==================== [구간 끝: StepOverlayCard] ====================