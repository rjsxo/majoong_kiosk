// [역할] Material UI 위젯, Provider 상태 구독 패키지, 상태 열거형, ViewModel, 하위 뷰 위젯 2종 불러오기
// [이론] (2장: Flutter SDK / 외부 package / 로컬 library import), (7장: Provider 기본 사용 1단계 — provider import)
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/kiosk_state_data.dart';
import '../viewmodels/kiosk_view_model.dart';
import 'widgets/avatar_video_player.dart';
import 'widgets/step_overlay_card.dart';

// ==================== [구간 시작: 키오스크 단일 메인 화면 (KioskScreen)] ====================
// [역할] Navigator.push() 화면 전환 없이 단일 Stack 위에서 KioskViewModel의 step·pose 상태에 따라 배경 영상, 오버레이 카드, 결제 터치 영역, 상단 방언 배지를 조건부 렌더링
// [이론] (4장: 선언형 UI — UI = f(state), 내부 상태를 직접 소유하지 않는 StatelessWidget), (7장: MVVM의 View 계층 — 상태 표시와 사용자 입력 전달만 담당)
class KioskScreen extends StatelessWidget {
  const KioskScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // -------------------- [Provider 상태 구독 구간] --------------------
    // [역할] 상위 ChangeNotifierProvider가 제공한 KioskViewModel을 찾아 구독 (notifyListeners() 호출 시 build() 자동 재실행)
    // [이론] (4장: BuildContext — 위젯 트리 현재 위치에서 상위 객체 탐색), (7장: Provider 기본 사용 4단계 — context.watch<T>()로 변경 알림 구독)
    final vm = context.watch<KioskViewModel>();

    // -------------------- [단일 화면 Stack 레이아웃 구성 구간] --------------------
    // [역할] 배경 영상 위에 대기 화면 / 예매 정보 카드 / 하단 결제 터치 / 우측 상단 방언 배지를 4개 레이어로 겹쳐 배치
    // [이론] (2장: Scaffold 화면 기본 골격), (3장: Stack 겹쳐 그리기 — children 순서대로 뒤의 자식이 위에 표시, StackFit.expand로 non-positioned 자식 확장)
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // [레이어 1: 배경 아바타 영상]
          // [역할] 현재 포즈(vm.pose)를 생성자로 내려주어 7종 실사 매표원 MP4 재생
          // [이론] (4장: 부모가 자식 위젯 생성자로 상태 값 전달)
          AvatarVideoPlayer(pose: vm.pose),

          // [레이어 2: 초기 대기 터치 오버레이 vs 진행 중 정보 카드]
          // [역할] idle 상태이면 전체 화면 터치 시작 안내를, 예매 진행 중이면 SafeArea 안의 StepOverlayCard를 표시
          // [이론] (5장: 조건부 위젯 Collection if / else — 조건에 맞는 위젯만 children 목록에 포함), (3장: SafeArea — 노치·상태바 시스템 영역 회피)
          if (vm.step == KioskStep.idle)
          // [이벤트: onTap — 예매 세션 시작]
          // [이론] (2장: Callback 익명 화살표 함수 () => ...), (3장/4장: GestureDetector 터치 제스처), (7장: 이벤트 콜백에서는 구독을 추가하지 않는 context.read<T>()로 동작 호출)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => context.read<KioskViewModel>().startKioskSession(),
              // [이론] (3장: DecoratedBox 장식 전용 위젯, Center, Padding, EdgeInsets.symmetric, FittedBox(BoxFit.scaleDown) 가로 넘침 방지, const 고정 위젯 최적화)
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.3),
                ),
                child: const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '화면을 눌러 시작해주세요',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 36,
                          fontWeight: FontWeight.bold,
                          shadows: [
                            Shadow(
                              blurRadius: 10,
                              color: Colors.black87,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          else
            SafeArea(
              child: StepOverlayCard(vm: vm),
            ),

          // [레이어 3: 결제 안내 단계(paymentGuide) 전용 하단 220px 터치 영역]
          // [역할] 매표원이 손으로 가리키는 기기 하단(카드 투입구 위치)을 터치하면 모의 결제(insertCardAndPay) 실행
          // [이론] (3장: Positioned — Stack 안에서 left/right/bottom/height로 위치·크기 지정), (5장: Collection if), (7장: context.read<T>() 이벤트 요청)
          if (vm.step == KioskStep.paymentGuide)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 220,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => context.read<KioskViewModel>().insertCardAndPay(),
                child: const SizedBox.expand(),
              ),
            ),

          // [레이어 4: 우측 상단 지역 방언 학습·특화 상태 배지]
          // [역할] 현재 방언 상태(vm.dialectStatusLabel)를 둥근 배지로 표시하고, 길게 누르면(onLongPress) 방언 학습 데이터를 수동 초기화 후 SnackBar 안내
          // [이론] (3장: SafeArea, Align, Padding, Container + BoxDecoration(borderRadius: 999 알약 모양)),
          //       (5장: 비동기 콜백 async/await 이후 context.mounted 검사 — 화면 해제 후 UI 호출 오류 방지), (6장: SnackBar 알림 표시), (7장: context.read<T>())
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 10, right: 12),
                child: GestureDetector(
                  // [이벤트: onLongPress — 방언 학습 프로필 수동 초기화]
                  onLongPress: () async {
                    await context.read<KioskViewModel>().resetDialectProfile();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('지역 방언 학습 데이터가 초기화되었습니다.'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: vm.dialectProfile.isSpecialized
                          ? const Color(0xFF15803D).withOpacity(0.88)
                          : Colors.black.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: vm.dialectProfile.isSpecialized
                            ? Colors.greenAccent
                            : Colors.white30,
                      ),
                    ),
                    child: Text(
                      vm.dialectStatusLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
// ==================== [구간 끝: KioskScreen] ====================