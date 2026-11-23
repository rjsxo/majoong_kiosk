enum KioskStep {
  idle,
  askDestination,
  confirmDestination,
  askDate,
  askTime,
  confirmTime,
  askSeat,
  confirmSeat,
  paymentGuide,
  paymentProcessing,
  completed,
}

enum AvatarPose {
  idle('assets/videos/idle.mp4', true),
  greeting('assets/videos/greeting.mp4', false),
  listening('assets/videos/listening.mp4', true),
  pointCenter('assets/videos/point_center.mp4', false),
  reask('assets/videos/reask.mp4', false),
  pointBottom('assets/videos/point_bottom.mp4', false),
  complete('assets/videos/complete.mp4', false);

  final String assetPath;
  final bool isLoop;
  const AvatarPose(this.assetPath, this.isLoop);
}

class AiParseResult {
  final bool isUnderstood;
  final bool? isAffirmative;
  final String? extractedValue;

  const AiParseResult({
    required this.isUnderstood,
    this.isAffirmative,
    this.extractedValue,
  });
}