import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../models/kiosk_state_data.dart';

class AvatarVideoPlayer extends StatefulWidget {
  final AvatarPose pose;

  const AvatarVideoPlayer({super.key, required this.pose});

  @override
  State<AvatarVideoPlayer> createState() => _AvatarVideoPlayerState();
}

class _AvatarVideoPlayerState extends State<AvatarVideoPlayer> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _switchVideo(widget.pose);
  }

  @override
  void didUpdateWidget(covariant AvatarVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pose != widget.pose) {
      _switchVideo(widget.pose);
    }
  }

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

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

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