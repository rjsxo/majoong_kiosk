import 'package:flutter/material.dart';
import '../../models/kiosk_state_data.dart';
import '../../viewmodels/kiosk_view_model.dart';

class StepOverlayCard extends StatelessWidget {
  final KioskViewModel vm;

  const StepOverlayCard({super.key, required this.vm});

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