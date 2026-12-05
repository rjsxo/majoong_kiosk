// [역할] Material 위젯, 영상 재생 플러그인(video_player), 아바타 포즈 열거형 불러오기
// [이론] (2장: import), (9장: Plugin — video_player가 Platform Channel로 Android/iOS 네이티브 비디오 디코더 연결)
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../models/kiosk_state_data.dart';

// ==================== [구간 시작: 무깜빡임 실사 아바타 영상 재생 위젯 (AvatarVideoPlayer)] ====================
// [역할] 부모(KioskScreen)로부터 전달받은 AvatarPose에 해당하는 무음 MP4 영상을 화면에 재생하고, 포즈 변경 시 검은 화면 깜빡임 없이 전환
// [이론] (4장: StatefulWidget — VideoPlayerController처럼 위젯 자체가 수명·상태를 직접 보관해야 하므로 State 객체 분리, StatefulWidget 자체는 불변(final 필드 + const 생성자))
class AvatarVideoPlayer extends StatefulWidget {
  final AvatarPose pose;

  const AvatarVideoPlayer({super.key, required this.pose});

  @override
  State<AvatarVideoPlayer> createState() => _AvatarVideoPlayerState();
}

// ==================== [구간 시작: 영상 컨트롤러 생명주기 관리 State (_AvatarVideoPlayerState)] ====================
// [역할] VideoPlayerController의 생성·초기화·교체·해제(dispose)를 State 생명주기에 맞춰 안전하게 관리
// [이론] (2장: _private 라이브러리 내부 전용 클래스), (4장: State가 가변 필드(_controller, _isInitialized)를 보관하고 build()에서 읽음)
class _AvatarVideoPlayerState extends State<AvatarVideoPlayer> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;

  // -------------------- [State 생명주기: 최초 초기화 (initState)] --------------------
  // [역할] 위젯이 트리에 처음 붙을 때 1회 호출되어 초기 widget.pose의 MP4 영상을 로드
  // [이론] (4장: State 생명주기 initState() — build보다 먼저 1회 실행, widget.pose로 StatefulWidget 생성자 데이터 접근)
  @override
  void initState() {
    super.initState();
    _switchVideo(widget.pose);
  }

  // -------------------- [State 생명주기: 부모 포즈 변경 감지 (didUpdateWidget)] --------------------
  // [역할] 부모(KioskScreen)가 새 pose로 재빌드할 때 이전 pose와 비교해 달라진 경우에만 새 영상으로 전환
  // [이론] (4장: StatefulWidget은 새로 생성되어도 같은 위치의 State는 유지되며, didUpdateWidget()으로 변경된 생성자 프로퍼티 감지)
  @override
  void didUpdateWidget(covariant AvatarVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pose != widget.pose) {
      _switchVideo(widget.pose);
    }
  }

  // -------------------- [무깜빡임 비동기 영상 교체 구간 (_switchVideo)] --------------------
  // [역할] 새 컨트롤러를 먼저 initialize()·play() 완료한 뒤 setState()로 교체하고, 그 다음에 이전 컨트롤러를 dispose()하여 검은 화면 깜빡임 제거
  // [이론] (5장: Future<void>/async/await, try/catch 예외 처리, await 이후 if (!mounted) return — 해제된 State에 setState() 호출 방지),
  //       (4장: setState() — 상태 변경 후 UI 재빌드 요청), (1장/3장: pubspec.yaml에 등록된 assets/videos/ 에셋 로드)
  Future<void> _switchVideo(AvatarPose pose) async {
    final previousController = _controller;
    final nextController = VideoPlayerController.asset(pose.assetPath);

    try {
      await nextController.initialize();
      await nextController.setLooping(pose.isLoop);
      await nextController.setVolume(0.0);
      await nextController.play();

      if (!mounted) {
        await nextController.dispose();
        return;
      }

      setState(() {
        _controller = nextController;
        _isInitialized = true;
      });
      // [역할] 새 영상이 화면에 교체된 뒤에야 이전 컨트롤러를 해제해 전환 중 빈 화면(깜빡임) 원천 차단
      await previousController?.dispose();
    } catch (e) {
      await nextController.dispose();
      if (mounted) {
        setState(() {
          _isInitialized = false;
        });
      }
    }
  }

  // -------------------- [State 생명주기: 자원 정리 (dispose)] --------------------
  // [역할] 위젯이 트리에서 영구 제거될 때 소유한 VideoPlayerController를 해제해 메모리 누수 방지
  // [이론] (4장/8장/9장: State.dispose() 규칙 — 내가 만들고 소유한 컨트롤러는 반드시 dispose()에서 정리 후 super.dispose() 호출)
  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  // -------------------- [영상 렌더링 UI 구간 (build)] --------------------
  // [역할] 남색 배경(#0F172A) 위에 초기화 완료 시 원본 비율을 유지(BoxFit.contain)해 상하체 잘림 없이 영상 표시, 로딩 중에는 원형 인디케이터 표시
  // [이론] (3장: Container 배경색, SizedBox.expand, FittedBox + BoxFit.contain — 비율 유지·잘림 없음), (5장/6장: 로딩 중 CircularProgressIndicator 표시)
  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0F172A),
      child: (_isInitialized &&
          _controller != null &&
          _controller!.value.isInitialized)
          ? SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: _controller!.value.size.width,
            height: _controller!.value.size.height,
            child: VideoPlayer(_controller!),
          ),
        ),
      )
          : const Center(
        child: CircularProgressIndicator(color: Colors.amberAccent),
      ),
    );
  }
}
// ==================== [구간 끝: AvatarVideoPlayer] ====================