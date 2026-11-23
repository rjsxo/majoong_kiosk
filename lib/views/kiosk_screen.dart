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
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: const Text(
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
        ],
      ),
    );
  }
}