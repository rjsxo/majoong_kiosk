// [역할] 같은 models 폴더 내의 방언 권역(DialectRegion) 타입을 사용하기 위해 불러오기
// [이론] (2장: Dart library와 import)
import 'dialect_profile.dart';

// ==================== [구간 시작: 11단계 예매 상태 머신 열거형 (KioskStep)] ====================
// [역할] 단일 화면(KioskScreen)에서 현재 예매 진행 단계를 표현하고, UI 렌더링 및 AI 분석 분기의 기준이 되는 11개 상태 정의
// [이론] (4장: 선언형 UI — UI = f(state)의 핵심 원본 상태 타입), (7장: MVVM Model)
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
// ==================== [구간 끝: KioskStep] ====================

// ==================== [구간 시작: 실사 아바타 영상 포즈 열거형 (AvatarPose)] ====================
// [역할] 매표원 동작 7종에 대해 실제 MP4 에셋 파일 경로(assetPath)와 무한 반복 여부(isLoop)를 매핑
// [이론] (1장/3장: assets 리소스 경로 등록과 매핑), (2장: final 필드 + const 생성자)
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
// ==================== [구간 끝: AvatarPose] ====================

// ==================== [구간 시작: AI 발화 분석 결과 모델 (AiParseResult)] ====================
// [역할] CLOVA AI(또는 오프라인 로컬 파서)가 해석한 1턴 발화의 구조화 JSON 결과를 ViewModel에 전달하는 데이터 모델
// [이론] (2장: Model Class, final/const 생성자, Named Parameters + required + 기본값, Nullable ?), (11장: 구조화된 출력 JSON의 앱 모델화)
class AiParseResult {
  final bool isUnderstood;
  final bool? isAffirmative;
  final String? extractedValue;
  final DialectRegion detectedRegion;
  final String? detectedDialectPhrase;
  final String? normalizedText;
  final bool isDistinctiveDialect;

  const AiParseResult({
    required this.isUnderstood,
    this.isAffirmative,
    this.extractedValue,
    this.detectedRegion = DialectRegion.standard,
    this.detectedDialectPhrase,
    this.normalizedText,
    this.isDistinctiveDialect = false,
  });
}
// ==================== [구간 끝: AiParseResult] ====================