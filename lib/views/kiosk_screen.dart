import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/kiosk_state_data.dart';
import '../viewmodels/kiosk_view_model.dart';
import 'widgets/avatar_video_player.dart';
import 'widgets/step_overlay_card.dart';

class KioskScreen extends StatelessWidget {
  const KioskScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<KioskViewModel>();

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          AvatarVideoPlayer(pose: vm.pose),
          if (vm.step == KioskStep.idle)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => context.read<KioskViewModel>().startKioskSession(),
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
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 10, right: 12),
                child: GestureDetector(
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