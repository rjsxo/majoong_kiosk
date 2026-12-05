// [역할] 비동기 타이머(dart:async), ChangeNotifier·로그(foundation), TTS/STT 플러그인, 앱 내부 모델·레포지토리·AI 서비스 불러오기
// [이론] (2장: Dart SDK / Flutter SDK / 외부 package / 로컬 파일 import), (5장: import ... as stt 별칭), (7장: ChangeNotifier), (8장: Timer), (9장: Plugin — Platform Channel로 OS 마이크·음성합성 연결)
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../models/bus_schedule.dart';
import '../models/dialect_profile.dart';
import '../models/kiosk_state_data.dart';
import '../repositories/bus_repository.dart';
import '../repositories/dialect_profile_repository.dart';
import '../services/clova_ai_service.dart';

// ==================== [구간 시작: 키오스크 전체 상태·음성·흐름 제어 ViewModel (KioskViewModel)] ====================
// [역할] 앱 전체의 단일 상태 소스(Single Source of Truth)로서 11단계 예매 상태 머신, TTS/STT 오디오 충돌 제어, 타이머, TAGO/CLOVA 호출 중개를 총괄
// [이론] (7장: MVVM의 ViewModel 계층, extends ChangeNotifier — 상태 변경 후 notifyListeners()로 구독 중인 View(KioskScreen)에 갱신 알림)
class KioskViewModel extends ChangeNotifier {
  // -------------------- [외부 의존성(Repository / Service) 및 플러그인 객체 구간] --------------------
  // [역할] main.dart에서 주입받은 데이터·AI 객체와 앱 전체에서 재사용할 STT/TTS 플러그인 객체 보관
  // [이론] (7장: 생성자 의존성 주입 DI, BusRepository 추상 타입 의존으로 구현체 교체 용이), (9장: SpeechToText/FlutterTts 객체를 필드로 1회 생성해 재사용)
  final BusRepository busRepository;
  final ClovaAiService aiService;
  final DialectProfileRepository dialectRepository;

  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();

  // -------------------- [음성·진행 단계·동시성 가드 상태 필드 구간] --------------------
  // [역할] 현재 예매 단계(_step), 아바타 영상 포즈(_pose), 중복 실행·자가 수음·해제 후 알림 차단용 불리언 플래그 관리
  // [이론] (2장: _private 라이브러리 단위 캡슐화), (4장: 원본 상태), (7장/8장: 중복 요청 방지 _isProcessing 및 _disposed 해제 가드), (9장: TTS 자가 수음 차단 _isSpeaking/_isListening)
  bool _speechInitialized = false;
  KioskStep _step = KioskStep.idle;
  AvatarPose _pose = AvatarPose.idle;
  bool _isProcessing = false;
  bool _isSpeaking = false;
  bool _isListening = false;
  bool _disposed = false;

  // -------------------- [예매 원본 데이터 필드 구간] --------------------
  // [역할] 출발지(고정 '천안'), 선택된 도착지·날짜·배차 목록·선택 배차·선택 좌석 및 잔여 좌석 목록 보관
  // [이론] (2장: final, Nullable 타입 String?/BusSchedule?, 제네릭 List<BusSchedule>), (4장: State/ViewModel에 보관할 원본 상태 값)
  final String _departureCity = '천안';
  String? _selectedDestination;
  DateTime _selectedDate = DateTime.now();
  List<BusSchedule> _availableSchedules = [];
  BusSchedule? _selectedSchedule;
  String? _selectedSeat;
  final List<String> availableSeats = ['3', '4', '7', '8'];

  // -------------------- [음성 인식 버퍼 · 세션 방언 프로필 · 결제 카운트다운 필드 구간] --------------------
  // [역할] 안내 문구, 직전 STT 인식 1순위 및 다중 후보군, 현재 손님의 방언 학습 프로필, 결제 남은 초 보관
  String _aiMessage = '';
  String _lastRecognizedWords = '';
  List<SpeechCandidate> _lastCandidates = [];
  DialectProfile _dialectProfile = DialectProfile.empty();
  int _paymentCountdown = 5;

  // -------------------- [타이머 및 오류/재시도 카운터 필드 구간] --------------------
  // [역할] 8초 무응답/3초 유예 타이머(_silenceTimer), STT 재시도 타이머(_retryListenTimer)를 보관해 필요 시 취소하고, 최대 3회 초과 시 자동 초기화
  // [이론] (8장: Timer? 객체를 필드에 보관해야 나중에 cancel()로 중단 가능), (2장: static const 최대 재시도 상수)
  Timer? _silenceTimer;
  Timer? _retryListenTimer;
  int _sttClientErrorCount = 0;
  int _retryCount = 0;
  int _noScheduleRetryCount = 0;
  static const int _maxRetries = 3;

  // -------------------- [생성자 및 초기 설정 구간] --------------------
  // [역할] main.dart로부터 Repository/Service를 주입받고, 앱 시작 시 TTS 엔진 설정과 방언 세션 초기화를 즉시 실행
  // [이론] (2장: Named Parameters + required + Null 병합 ??), (7장: 의존성 주입 DI — ViewModel 내부에서 구체 Service를 직접 new하지 않음)
  KioskViewModel({
    required this.busRepository,
    required this.aiService,
    DialectProfileRepository? dialectRepository,
  }) : dialectRepository = dialectRepository ?? DialectProfileRepository() {
    _initTts();
    _initFreshDialectSession();
  }

  // -------------------- [외부 공개 Getter 및 파생값 계산 구간] --------------------
  // [역할] private 원본 상태에 대한 읽기 전용 통로 제공 및 화면 표시용 파생 문자열(방언 배지 문구, 날짜 포맷) 계산
  // [이론] (2장: Getter get + 화살표 함수 =>, 문자열 보간), (4장/7장: 파생값은 별도 필드에 중복 저장하지 않고 원본 상태에서 계산)
  KioskStep get step => _step;
  AvatarPose get pose => _pose;
  bool get isListening => _isListening;
  bool get isSpeaking => _isSpeaking;
  String get departureCity => _departureCity;
  String? get selectedDestination => _selectedDestination;
  DateTime get selectedDate => _selectedDate;
  List<BusSchedule> get availableSchedules => _availableSchedules;
  BusSchedule? get selectedSchedule => _selectedSchedule;
  String? get selectedSeat => _selectedSeat;
  String get aiMessage => _aiMessage;
  int get paymentCountdown => _paymentCountdown;
  int get noScheduleRetryCount => _noScheduleRetryCount;
  DialectProfile get dialectProfile => _dialectProfile;

  // [역할] KioskScreen 우측 상단 배지에 표시할 현재 방언 학습·특화 상태 문구를 동적으로 생성
  String get dialectStatusLabel {
    if (_dialectProfile.isSpecialized) {
      return '${_dialectProfile.lockedRegion!.displayName} 방언 특화 적용 (이번 예매 유지)';
    }
    final leader = _dialectProfile.leadingRegion;
    if (leader != null) {
      final req = _dialectProfile.requiredThresholdFor(leader);
      final modeTag =
      _dialectProfile.hasDistinctiveFeature(leader) ? '특징감지' : '애매';
      return '방언 학습: ${leader.displayName} ${_dialectProfile.leadingCount}/$req ($modeTag)';
    }
    return '방언 학습 대기 (특징 ${DialectProfile.distinctiveThreshold}회 / 애매 ${DialectProfile.ambiguousThreshold}회)';
  }

  String get formattedSelectedDate =>
      '${_selectedDate.month}월 ${_selectedDate.day}일';

  // [역할] 재확인 단계(confirm*)에서 AI 근거 프롬프트(Grounding)에 주입할 현재 확인 대상 요약 문자열 반환
  // [이론] (2장: switch case 분기, Null-aware ?.), (11장: 근거 포함 프롬프트용 컨텍스트 조립)
  String? _buildCurrentTargetSummary() {
    switch (_step) {
      case KioskStep.confirmDestination:
        return '출발지: $_departureCity -> 도착지: ${_selectedDestination ?? "미정"}';
      case KioskStep.confirmTime:
        return '$formattedSelectedDate ${_selectedSchedule?.formattedDepTime ?? ""} 출발 ${_selectedDestination ?? ""}행 버스';
      case KioskStep.confirmSeat:
        return '${_selectedSeat ?? ""}번 좌석 (요금: ${_selectedSchedule?.charge ?? 7500}원)';
      default:
        return null;
    }
  }

  // -------------------- [방언 프로필 초기화 및 TTS/STT 엔진 초기화 구간] --------------------
  // [역할] 앱 최초 구동 시 이전 세션 잔여 방언 데이터를 지워 새 손님 대기 상태로 준비
  // [이론] (5장: Future<void>/async/await), (7장/8장: if (!_disposed) notifyListeners() — 해제된 ViewModel 알림 방지)
  Future<void> _initFreshDialectSession() async {
    _dialectProfile = await dialectRepository.resetProfile();
    debugPrint('[방언 프로필 초기화] 새 손님 대기 상태 ($dialectStatusLabel)');
    if (!_disposed) notifyListeners();
  }

  // [역할] KioskScreen 우측 상단 배지 길게 누르기(onLongPress) 이벤트 시 수동 초기화 실행
  // [이론] (4장/7장: UI 이벤트에서 호출되는 ViewModel 상태 변경 메서드)
  Future<void> resetDialectProfile() async {
    _dialectProfile = await dialectRepository.resetProfile();
    debugPrint('[방언 프로필 수동 초기화 완료]');
    if (!_disposed) notifyListeners();
  }

  // [역할] 한국어 TTS(flutter_tts) 속도 0.48(어르신 배려) 및 발화 완료 대기(awaitSpeakCompletion) 설정
  // [이론] (5장: try/catch 비동기 예외 처리), (9장: 모바일 장치 Plugin 초기화)
  Future<void> _initTts() async {
    try {
      await _tts.setLanguage('ko-KR');
      await _tts.setSpeechRate(0.48);
      await _tts.awaitSpeakCompletion(true);
      debugPrint('[TTS] 초기화 성공 (ko-KR)');
    } catch (e) {
      debugPrint('[TTS ERROR] 초기화 실패: $e');
    }
  }

  // [역할] STT(speech_to_text)를 최초 1회만 초기화하고, 상태 변화(onStatus)와 오류(onError) 콜백을 등록
  // [이론] (9장: initialize()의 Future<bool> 반환값 확인, 이미 준비되면 재초기화 방지, 첫 initialize()에만 onStatus/onError 콜백 등록),
  //       (8장: Timer 단일 재시도 예약 및 이전 타이머 cancel()), (2장: Callback 익명 함수 전달)
  Future<bool> _ensureSpeechInitialized() async {
    if (_speechInitialized) return true;
    try {
      _speechInitialized = await _speech.initialize(
        // [이벤트: onStatus] 마이크 상태 변화('listening'/'notListening'/'done') 수신 콜백
        onStatus: (status) {
          debugPrint('[STT STATUS] 현재 마이크 상태: $status');
          if (status != 'done') return;
          if (_disposed ||
              _isSpeaking ||
              _isProcessing ||
              !_isListening ||
              _silenceTimer == null ||
              !_silenceTimer!.isActive) {
            return;
          }

          if (_lastRecognizedWords.isEmpty) {
            // [역할] error_client/error_busy가 2회 이상 누적되면 무한 재시도 폭주 중단
            if (_sttClientErrorCount >= 2) return;
            _retryListenTimer?.cancel();
            _retryListenTimer = Timer(const Duration(milliseconds: 350), () {
              if (!_disposed &&
                  !_isProcessing &&
                  !_isSpeaking &&
                  _isListening &&
                  _step != KioskStep.idle &&
                  _lastRecognizedWords.isEmpty) {
                _listenOnce();
              }
            });
          } else {
            // [역할] 수음된 문장이 있는 상태에서 STT가 done으로 끝나면 350ms 뒤 AI 분석 제출
            _cancelSilenceTimer();
            _silenceTimer = Timer(const Duration(milliseconds: 350), () {
              if (!_disposed &&
                  !_isProcessing &&
                  !_isSpeaking &&
                  _lastRecognizedWords.isNotEmpty) {
                submitUserUtterance(
                  _lastRecognizedWords,
                  candidates: List<SpeechCandidate>.from(_lastCandidates),
                );
              }
            });
          }
        },
        // [이벤트: onError] STT 오류 발생 시 호출되는 콜백 (error_client/error_busy 누적 카운트 및 재시도 취소)
        onError: (errorNotification) {
          debugPrint('[STT ERROR] ${errorNotification.errorMsg}');
          if (errorNotification.errorMsg.contains('error_client') ||
              errorNotification.errorMsg.contains('error_busy')) {
            _sttClientErrorCount++;
            _retryListenTimer?.cancel();
          }
        },
      );
      return _speechInitialized;
    } catch (e) {
      return false;
    }
  }

  // ==================== [구간 시작: 예매 세션 시작 및 1턴 음성 대화 제어 (TTS ↔ STT)] ====================
  // [역할] KioskScreen 대기 화면 터치(onTap) 시 호출: 모든 예매 변수·방언 프로필을 새 손님 기준으로 초기화하고 목적지 질문 시작
  // [이론] (4장/7장: 이벤트 → ViewModel 상태 변경 → notifyListeners() → 선언형 UI 갱신), (11장: 새 세션 시작 시 이전 근거·특화 상태 초기화)
  Future<void> startKioskSession() async {
    if (_step != KioskStep.idle) return;
    debugPrint('\n================ [새 손님 예매 세션 시작] ================');
    _retryCount = 0;
    _noScheduleRetryCount = 0;
    _selectedDestination = null;
    _selectedDate = DateTime.now();
    _availableSchedules = [];
    _selectedSchedule = null;
    _selectedSeat = null;
    _lastRecognizedWords = '';
    _lastCandidates = [];

    // 한 사람 단위로 새로 방언 학습을 시작하도록 세션 시작 시 초기화
    _dialectProfile = await dialectRepository.resetProfile();
    if (!_disposed) notifyListeners();

    await _ensureSpeechInitialized();

    _step = KioskStep.askDestination;
    await _speakAndListen(
      message: '안녕하세요 버스터미널 예매를 진행하겠습니다. 어디를 가시나요?',
      pose: AvatarPose.greeting,
    );
  }

  // [역할] TTS 안내 음성 출력과 아바타 포즈 전환을 수행하고, 자가 수음·오디오 충돌을 막은 뒤(450ms 대기) 자동으로 STT 수음을 개시하는 핵심 메서드
  // [이론] (5장: Future/async/await, Future.delayed, try/catch), (7장: notifyListeners()로 영상·UI 동기화), (8장: _cancelAllTimers()), (9장: _speech.cancel()과 _isSpeaking 가드로 TTS 자가 수음 차단)
  Future<void> _speakAndListen({
    required String message,
    required AvatarPose pose,
    bool listenAfterSpeak = true,
  }) async {
    _cancelAllTimers();
    _lastRecognizedWords = '';
    _lastCandidates = [];
    _isListening = false;
    _isSpeaking = true;
    _isProcessing = false;
    try {
      await _speech.cancel();
    } catch (_) {}

    _aiMessage = message;
    _pose = pose;
    if (!_disposed) notifyListeners();

    debugPrint('[TTS 발화 시작] "$message" (포즈: ${pose.name})');
    try {
      await _tts.speak(message);
    } catch (_) {
      await Future.delayed(const Duration(seconds: 3));
    }
    _isSpeaking = false;
    debugPrint('[TTS 발화 완료]');

    // [역할] TTS 종료 직후 안드로이드 오디오 포커스 충돌을 피하기 위해 450ms 대기
    await Future.delayed(const Duration(milliseconds: 450));
    if (_disposed || _step == KioskStep.idle) return;

    if (listenAfterSpeak &&
        _step != KioskStep.paymentProcessing &&
        _step != KioskStep.completed) {
      _pose = (_step == KioskStep.paymentGuide)
          ? AvatarPose.pointBottom
          : AvatarPose.listening;
      _isListening = true;
      if (!_disposed) notifyListeners();
      await _startListeningWithEightSecTimeout();
    } else {
      if (!_disposed) notifyListeners();
    }
  }

  // [역할] 8초 무응답 감시 타이머(_silenceTimer)를 설정하고 실제 마이크 수음(_listenOnce)을 시작
  // [이론] (8장: Timer(Duration(seconds: 8), 콜백) 예약 — 만료 시 발화 있으면 제출, 없으면 무응답 처리)
  Future<void> _startListeningWithEightSecTimeout() async {
    _cancelAllTimers();
    _lastRecognizedWords = '';
    _lastCandidates = [];
    _sttClientErrorCount = 0;

    _silenceTimer = Timer(const Duration(seconds: 8), () {
      if (!_disposed && !_isProcessing && !_isSpeaking) {
        if (_lastRecognizedWords.trim().isNotEmpty) {
          submitUserUtterance(
            _lastRecognizedWords,
            candidates: List<SpeechCandidate>.from(_lastCandidates),
          );
        } else {
          _handleSilenceTimeout();
        }
      }
    });

    await _listenOnce();
  }

  // [역할] ko_KR dictation 모드로 8초간 음성을 수음하고, onResult 콜백에서 1순위 문장과 alternates 다중 후보군을 수집해 3초 유예 또는 즉시 제출
  // [이론] (9장: speech.listen + SpeechListenOptions(partialResults: true) + onResult 콜백 — await listen()이 문장을 반환하지 않고 콜백의 result.recognizedWords로 전달, 최상단 가드로 늦은 콜백·자가 수음 차단),
  //       (2장: where/map/toList 컬렉션 변환), (8장: 발화 중 3초 침묵 유예 Timer 재설정)
  Future<void> _listenOnce() async {
    final isReady = await _ensureSpeechInitialized();
    if (!isReady || _disposed || _isSpeaking || _isProcessing || !_isListening) {
      return;
    }

    try {
      if (_speech.isListening) {
        await _speech.cancel();
        await Future.delayed(const Duration(milliseconds: 150));
      }
      if (_disposed || _isSpeaking || _isProcessing || !_isListening) return;

      await _speech.listen(
        localeId: 'ko_KR',
        listenFor: const Duration(seconds: 8),
        pauseFor: const Duration(seconds: 3),
        listenOptions: stt.SpeechListenOptions(
          listenMode: stt.ListenMode.dictation,
          partialResults: true,
          cancelOnError: false,
          onDevice: false,
        ),
        // [이벤트: onResult] STT 인식 중간/최종 결과 수신 콜백
        onResult: (result) {
          // [역할] TTS 발화 중·AI 처리 중·듣기 종료 후 늦게 도착한 콜백을 즉시 차단하는 안전 가드
          if (_disposed || _isSpeaking || _isProcessing || !_isListening) {
            return;
          }

          final words = result.recognizedWords.trim();
          if (words.isEmpty) return;

          _sttClientErrorCount = 0;
          _lastRecognizedWords = words;
          // [역할] 사투리 오인식 복원을 위해 1순위 외 alternates 후보 전체와 신뢰도를 SpeechCandidate 목록으로 보존
          _lastCandidates = result.alternates
              .where((a) => a.recognizedWords.trim().isNotEmpty)
              .map(
                (a) => SpeechCandidate(
              text: a.recognizedWords.trim(),
              confidence: a.confidence,
            ),
          )
              .toList();

          if (_lastCandidates.isEmpty) {
            _lastCandidates = [SpeechCandidate(text: words)];
          }

          debugPrint(
            '[STT 인식중] 1순위: "$words" | 전체후보(${_lastCandidates.length}): ${_lastCandidates.map((c) => c.text).toList()} (최종: ${result.finalResult})',
          );

          _cancelSilenceTimer();
          if (result.finalResult) {
            submitUserUtterance(
              words,
              candidates: List<SpeechCandidate>.from(_lastCandidates),
            );
          } else {
            // [역할] 중간 결과(finalResult == false) 수신 중에는 3초간 추가 발화를 기다린 뒤 자동 제출
            _silenceTimer = Timer(const Duration(seconds: 3), () {
              if (!_disposed &&
                  !_isProcessing &&
                  !_isSpeaking &&
                  _lastRecognizedWords.isNotEmpty) {
                submitUserUtterance(
                  _lastRecognizedWords,
                  candidates: List<SpeechCandidate>.from(_lastCandidates),
                );
              }
            });
          }
        },
      );
    } catch (_) {}
  }

  // -------------------- [무응답 타임아웃 및 단계별 재질문 문구 구간] --------------------
  // [역할] 8초 무응답 발생 시 카운터를 늘려 재질문(reask)하고, 3회 연속 무응답이면 초기 대기 화면(resetToIdle)으로 자동 복귀
  // [이론] (2장: switch case), (8장/9장: 타이머 만료 시 _speech.cancel() 및 상태 복구)
  Future<void> _handleSilenceTimeout() async {
    _cancelAllTimers();
    _isListening = false;
    try {
      await _speech.cancel();
    } catch (_) {}

    _retryCount++;
    debugPrint('[TIMEOUT 경고] 무응답 $_retryCount / $_maxRetries');

    if (_retryCount >= _maxRetries) {
      await _speakAndListen(
        message: '말씀이 없으셔서 처음 화면으로 돌아갑니다.',
        pose: AvatarPose.greeting,
        listenAfterSpeak: false,
      );
      resetToIdle();
      return;
    }

    await _speakAndListen(
      message: '어르신, 말씀이 없으시네요. ${_getRepeatPromptForCurrentStep()}',
      pose: AvatarPose.reask,
    );
  }

  String _getRepeatPromptForCurrentStep() {
    switch (_step) {
      case KioskStep.askDestination:
        return '어디로 가시는지 도착지를 말씀해 주세요.';
      case KioskStep.confirmDestination:
        return '말씀하신 목적지가 $_selectedDestination 맞을까요? 맞으면 네, 아니면 아니요라고 말씀해 주세요.';
      case KioskStep.askDate:
        return '언제 출발하실지 내일이나 모레처럼 오늘 이후 날짜를 말씀해 주세요.';
      case KioskStep.askTime:
        return '몇 시쯤 출발하는 버스를 타시겠어요?';
      case KioskStep.confirmTime:
        return '${_selectedSchedule?.formattedDepTime} 출발 버스가 맞을까요?';
      case KioskStep.askSeat:
        return '원하시는 좌석 번호를 말씀해 주세요.';
      case KioskStep.confirmSeat:
        return '$_selectedSeat번 좌석으로 예매할까요?';
      default:
        return '다시 한 번 말씀해 주세요.';
    }
  }
  // ==================== [구간 끝: 1턴 음성 대화 제어] ====================

  // ==================== [구간 시작: 사용자 발화 AI 제출 · 방언 학습 · 11단계 상태 전이] ====================
  // [역할] 수음된 발화를 CLOVA AI에 전달하고(중복 요청 차단), 이해된 발화만 세션 방언 프로필에 누적한 뒤 다음 예매 단계로 전이
  // [이론] (5장: try/finally — 조기 return이나 예외가 발생해도 finally에서 _isProcessing = false 작업 중 상태 반드시 해제),
  //       (7장/8장: if (_isProcessing) return 중복 요청 방지 가드),
  //       (11장: 근거 주입 Grounding — 현재 시간표·잔여 좌석·기준일·확인정보를 함께 전달해 자유 발화 해석)
  Future<void> submitUserUtterance(
      String utterance, {
        List<SpeechCandidate>? candidates,
      }) async {
    if (_isProcessing || _isSpeaking || utterance.trim().isEmpty) return;
    _isProcessing = true;
    _isListening = false;
    _cancelAllTimers();
    try {
      await _speech.cancel();
    } catch (_) {}
    if (!_disposed) notifyListeners();

    final effectiveCandidates = candidates ??
        (_lastCandidates.isNotEmpty
            ? List<SpeechCandidate>.from(_lastCandidates)
            : [SpeechCandidate(text: utterance.trim())]);

    debugPrint('\n----------------------------------------');
    debugPrint(
      '[USER -> AI] 최종 발화: "$utterance" | 후보: ${effectiveCandidates.map((e) => e.text).toList()} (단계: $_step)',
    );

    try {
      // [역할] 결제 안내 단계에서 사용자가 말하면(예: "넣었어유") 카드 투입과 동일하게 결제 진행
      if (_step == KioskStep.paymentGuide) {
        _isProcessing = false;
        await insertCardAndPay();
        return;
      }

      // 현재 단계의 실제 선택지(시간표·좌석·기준일·확인정보)를 근거 데이터로 함께 전달
      final result = await aiService.analyzeSpeech(
        currentStep: _step,
        userSpeech: utterance,
        candidates: effectiveCandidates,
        dialectProfile: _dialectProfile,
        availableTimes:
        _availableSchedules.map((s) => s.formattedDepTime).toList(),
        availableSeats: availableSeats,
        referenceDate: DateTime.now(),
        currentTargetSummary: _buildCurrentTargetSummary(),
      );

      // [역할] 이해 실패(isUnderstood == false) 발화는 방언 학습에서 제외하고 현재 단계 재질문
      if (!result.isUnderstood) {
        _isProcessing = false;
        await _speakAndListen(
          message: '죄송합니다 어르신, 잘 못 알아들었습니다. ${_getRepeatPromptForCurrentStep()}',
          pose: AvatarPose.reask,
        );
        return;
      }

      await _recordDialectIfDetected(result, utterance);

      _retryCount = 0;
      await _advanceStateWithAiResult(result);
    } finally {
      _isProcessing = false;
    }
  }

  // [역할] AI/로컬 사전이 방언을 감지하면 DialectProfileRepository에 누적 기록하고 상단 방언 배지 UI를 갱신
  // [이론] (7장: Repository에 데이터 저장 위임 후 notifyListeners()로 View 갱신)
  Future<void> _recordDialectIfDetected(
      AiParseResult result,
      String rawUtterance,
      ) async {
    if (result.detectedRegion == DialectRegion.standard) return;

    final wasSpecialized = _dialectProfile.isSpecialized;
    final updated = await dialectRepository.recordDialectObservation(
      region: result.detectedRegion,
      expression: result.detectedDialectPhrase ?? rawUtterance,
      isDistinctive: result.isDistinctiveDialect,
    );
    _dialectProfile = updated;

    final count = updated.countFor(result.detectedRegion);
    final req = updated.requiredThresholdFor(result.detectedRegion);
    final ratioPct =
    (updated.dominanceRatioFor(result.detectedRegion) * 100).round();
    final kindLabel = result.isDistinctiveDialect ? '특징사투리(2회기준)' : '애매사투리(3회기준)';
    debugPrint(
      '[세션 방언 학습] ${result.detectedRegion.displayName} ($count/$req, 비중 $ratioPct%, $kindLabel) | 표현: "${result.detectedDialectPhrase ?? rawUtterance}"',
    );

    if (!wasSpecialized && updated.isSpecialized) {
      debugPrint(
        '================ [이번 손님 지역 방언 특화 활성화: ${updated.lockedRegion!.displayName}] ================',
      );
    }

    if (!_disposed) notifyListeners();
  }

  // [역할] 11단계 상태 머신의 핵심 전이 엔진: 현재 _step과 AiParseResult를 엄격히 검증(정규식·잔여좌석·미래날짜)하고 TAGO 배차 조회 및 다음 단계 안내 수행
  // [이론] (2장: switch case 분기, Null 안전 검사), (6장: where/toList 필터링, firstWhere + orElse), (7장: BusRepository를 통해 BusSchedule 모델 목록 수신),
  //       (11장: 3자 중개 구조 — AI는 JSON 파라미터 추출만 담당하고, 실제 배차 조회·유효성 검증·안내 문장 조합은 앱 코드가 직접 통제해 오발권 방지)
  Future<void> _advanceStateWithAiResult(AiParseResult result) async {
    switch (_step) {
    // [단계 1] 도착지 입력 검증(2자 이상) → confirmDestination 전이
      case KioskStep.askDestination:
        final dest = result.extractedValue?.trim();
        if (dest == null || dest.length < 2) {
          await _speakAndListen(
            message: '죄송합니다 어르신, 도착지를 다시 말씀해 주세요.',
            pose: AvatarPose.reask,
          );
          return;
        }
        _selectedDestination = dest;
        _step = KioskStep.confirmDestination;
        await _speakAndListen(
          message: '말씀하신 도착지가 $_selectedDestination 맞을까요?',
          pose: AvatarPose.pointCenter,
        );
        break;

    // [단계 2] 도착지 재확인 → 긍정 시 TAGO 당일 잔여 배차 조회(있으면 askTime, 막차 종료면 askDate) / 부정 시 askDestination
      case KioskStep.confirmDestination:
        if (result.isAffirmative == null) {
          await _speakAndListen(
            message: '죄송합니다 어르신, 잘 못 알아들었습니다. ${_getRepeatPromptForCurrentStep()}',
            pose: AvatarPose.reask,
          );
          return;
        }
        if (result.isAffirmative == true) {
          final now = DateTime.now();
          _selectedDate = now;
          _noScheduleRetryCount = 0;

          final allToday = await busRepository.getSchedulesForDate(
            departure: _departureCity,
            destination: _selectedDestination!,
            date: now,
          );

          final remainingToday = allToday.where((s) {
            final dt = s.depDateTime;
            return dt != null && dt.isAfter(now);
          }).toList();

          if (remainingToday.isNotEmpty) {
            _availableSchedules = remainingToday;
            _step = KioskStep.askTime;
            final firstTime = remainingToday.first.formattedDepTime;
            final lastTime = remainingToday.last.formattedDepTime;
            final timeStr = '${now.hour}시 ${now.minute}분';
            await _speakAndListen(
              message:
              '오늘 현재 시각 $timeStr 기준, $_selectedDestination행 버스는 $firstTime부터 $lastTime까지 총 ${remainingToday.length}대 있습니다. 몇 시 차를 타시겠어요?',
              pose: AvatarPose.pointCenter,
            );
          } else {
            _availableSchedules = [];
            _noScheduleRetryCount = 1;
            _step = KioskStep.askDate;
            await _speakAndListen(
              message:
              '오늘 현재 시각 이후에는 $_selectedDestination행 버스 정보가 없습니다. 내일이나 모레 등 출발하실 날짜를 말씀해 주세요.',
              pose: AvatarPose.reask,
            );
          }
        } else {
          _selectedDestination = null;
          _step = KioskStep.askDestination;
          await _speakAndListen(
            message: '네, 도착지를 다시 말씀해 주세요. 어디로 가시나요?',
            pose: AvatarPose.reask,
          );
        }
        break;

    // [단계 3] 당일 막차 종료 후 날짜 추가 입력 → 미래 날짜(YYYYMMDD) 검증 후 TAGO 조회 (3회 배차없음 시 resetToIdle)
      case KioskStep.askDate:
        final val = result.extractedValue?.trim();
        if (val == 'PAST_OR_TODAY' || val == null || val.length != 8) {
          await _speakAndListen(
            message: '오늘 이후 날짜로만 예약이 가능합니다. 내일이나 모레처럼 다시 말씀해 주세요.',
            pose: AvatarPose.reask,
          );
          return;
        }

        final y = int.tryParse(val.substring(0, 4));
        final m = int.tryParse(val.substring(4, 6));
        final d = int.tryParse(val.substring(6, 8));
        if (y == null || m == null || d == null) {
          await _speakAndListen(
            message: '죄송합니다 어르신, 출발하실 날짜를 다시 말씀해 주세요.',
            pose: AvatarPose.reask,
          );
          return;
        }

        final targetDate = DateTime(y, m, d);
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        if (!targetDate.isAfter(today)) {
          await _speakAndListen(
            message: '오늘 이후 날짜로만 예약이 가능합니다. 내일이나 모레처럼 다시 말씀해 주세요.',
            pose: AvatarPose.reask,
          );
          return;
        }

        _selectedDate = targetDate;

        final dateSchedules = await busRepository.getSchedulesForDate(
          departure: _departureCity,
          destination: _selectedDestination!,
          date: _selectedDate,
        );

        if (dateSchedules.isNotEmpty) {
          _noScheduleRetryCount = 0;
          _availableSchedules = dateSchedules;
          _step = KioskStep.askTime;
          final firstTime = dateSchedules.first.formattedDepTime;
          final lastTime = dateSchedules.last.formattedDepTime;
          await _speakAndListen(
            message:
            '$m월 $d일 $_selectedDestination행 버스는 첫차 $firstTime부터 막차 $lastTime까지 총 ${dateSchedules.length}대 존재합니다. 몇 시 차를 타시겠어요?',
            pose: AvatarPose.pointCenter,
          );
        } else {
          _availableSchedules = [];
          _noScheduleRetryCount++;
          debugPrint('[배차없음 누적] $_noScheduleRetryCount / $_maxRetries');

          if (_noScheduleRetryCount >= _maxRetries) {
            await _speakAndListen(
              message:
              '죄송합니다. 3회 확인 결과 $_departureCity에서 $_selectedDestination 가는 노선은 존재하지 않습니다. 처음 화면으로 돌아갑니다.',
              pose: AvatarPose.reask,
              listenAfterSpeak: false,
            );
            resetToIdle();
            return;
          }

          await _speakAndListen(
            message: '$m월 $d일에도 예약 가능한 버스가 없습니다. 다른 날짜를 말씀해 주세요.',
            pose: AvatarPose.reask,
          );
        }
        break;

    // [단계 4] 출발 시각 선택 → FASTEST/FIRST(첫차), LAST/LATEST(막차), 또는 H:mm/HH:mm 정규식 검증 후 최근접 배차 매칭 → confirmTime
      case KioskStep.askTime:
        if (_availableSchedules.isEmpty) {
          await _speakAndListen(
            message: '예약 가능한 시간대가 없습니다.',
            pose: AvatarPose.reask,
            listenAfterSpeak: false,
          );
          resetToIdle();
          return;
        }

        final rawVal = result.extractedValue?.trim();
        final upperVal = rawVal?.toUpperCase();
        final isFastest = upperVal == 'FASTEST' || upperVal == 'FIRST';
        final isLast = upperVal == 'LAST' || upperVal == 'LATEST';

        String? normalizedTime;
        if (rawVal != null) {
          final timeMatch = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(rawVal);
          if (timeMatch != null) {
            final hour = int.parse(timeMatch.group(1)!).toString().padLeft(2, '0');
            final minute = timeMatch.group(2)!;
            normalizedTime = '$hour:$minute';
          }
        }

        if (!isFastest && !isLast && normalizedTime == null) {
          await _speakAndListen(
            message: '죄송합니다 어르신, 원하시는 출발 시간을 다시 말씀해 주세요.',
            pose: AvatarPose.reask,
          );
          return;
        }

        if (isFastest) {
          _selectedSchedule = _availableSchedules.first;
        } else if (isLast) {
          _selectedSchedule = _availableSchedules.last;
        } else {
          _selectedSchedule = _availableSchedules.firstWhere(
                (s) => s.formattedDepTime.compareTo(normalizedTime!) >= 0,
            orElse: () => _availableSchedules.last,
          );
        }

        _step = KioskStep.confirmTime;
        await _speakAndListen(
          message:
          '$formattedSelectedDate ${_selectedSchedule!.formattedDepTime}에 출발하는 $_selectedDestination행 버스가 맞을까요?',
          pose: AvatarPose.pointCenter,
        );
        break;

    // [단계 5] 출발 시각 재확인 → 긍정 시 askSeat / 부정 시 askTime
      case KioskStep.confirmTime:
        if (result.isAffirmative == null) {
          await _speakAndListen(
            message: '죄송합니다 어르신, 잘 못 알아들었습니다. ${_getRepeatPromptForCurrentStep()}',
            pose: AvatarPose.reask,
          );
          return;
        }
        if (result.isAffirmative == true) {
          _step = KioskStep.askSeat;
          await _speakAndListen(
            message: '현재 앞쪽 3번, 4번과 뒤쪽 7번, 8번 좌석이 남아 있습니다. 몇 번 자리로 드릴까요?',
            pose: AvatarPose.pointCenter,
          );
        } else {
          _selectedSchedule = null;
          _step = KioskStep.askTime;
          await _speakAndListen(
            message: '원하시는 출발 시간을 다시 말씀해 주세요.',
            pose: AvatarPose.reask,
          );
        }
        break;

    // [단계 6] 좌석 선택 → 숫자 추출 후 잔여 좌석(['3','4','7','8']) 포함 여부 검증 → confirmSeat
      case KioskStep.askSeat:
        final rawSeat = result.extractedValue?.trim();
        final seat = rawSeat?.replaceAll(RegExp(r'[^0-9]'), '');
        if (seat == null || !availableSeats.contains(seat)) {
          await _speakAndListen(
            message: '남아있는 3번, 4번, 7번, 8번 좌석 중 원하시는 번호를 말씀해 주세요.',
            pose: AvatarPose.reask,
          );
          return;
        }
        _selectedSeat = seat;
        _step = KioskStep.confirmSeat;
        await _speakAndListen(
          message:
          '$_selectedSeat번 좌석, 요금은 ${_selectedSchedule?.charge ?? 9800}원입니다. 이 자리가 맞을까요?',
          pose: AvatarPose.pointCenter,
        );
        break;

    // [단계 7] 좌석·요금 재확인 → 긍정 시 paymentGuide(하단 카드 투입구 손짓 안내) / 부정 시 askSeat
      case KioskStep.confirmSeat:
        if (result.isAffirmative == null) {
          await _speakAndListen(
            message: '죄송합니다 어르신, 잘 못 알아들었습니다. ${_getRepeatPromptForCurrentStep()}',
            pose: AvatarPose.reask,
          );
          return;
        }
        if (result.isAffirmative == true) {
          _step = KioskStep.paymentGuide;
          await _speakAndListen(
            message: '어르신, 제가 손으로 가리키는 아래쪽 투입구에 카드를 넣어주세요.',
            pose: AvatarPose.pointBottom,
            listenAfterSpeak: true,
          );
        } else {
          _selectedSeat = null;
          _step = KioskStep.askSeat;
          await _speakAndListen(
            message: '남아있는 3번, 4번, 7번, 8번 좌석 중 원하시는 번호를 말씀해 주세요.',
            pose: AvatarPose.pointCenter,
          );
        }
        break;

      default:
        break;
    }
  }
  // ==================== [구간 끝: AI 제출 및 상태 전이] ====================

  // ==================== [구간 시작: 모의 결제 처리 · 세션 초기화 · 자원 정리(dispose)] ====================
  // [역할] 하단 220px 터치·카드 박스 터치·음성 발화 시 5초 카운트다운(Future.delayed) 후 완료 안내(complete.mp4)를 재생하고 3초 뒤 초기 대기 화면으로 자동 복귀
  // [이론] (5장: Future.delayed 비동기 대기, async/await), (7장/8장: 매 1초마다 _paymentCountdown 변경 후 notifyListeners()로 UI 갱신, _disposed 검사)
  Future<void> insertCardAndPay() async {
    if (_step != KioskStep.paymentGuide &&
        _step != KioskStep.paymentProcessing) {
      return;
    }
    _cancelAllTimers();
    _isListening = false;
    try {
      await _speech.cancel();
    } catch (_) {}

    _step = KioskStep.paymentProcessing;
    _paymentCountdown = 5;
    _aiMessage = '카드를 확인하고 있습니다. 잠시만 기다려 주세요...';
    if (!_disposed) notifyListeners();

    for (int i = 5; i > 0; i--) {
      if (_disposed || _step != KioskStep.paymentProcessing) return;
      _paymentCountdown = i;
      notifyListeners();
      await Future.delayed(const Duration(seconds: 1));
    }

    if (_disposed) return;

    _step = KioskStep.completed;
    await _speakAndListen(
      message: '예매가 완료되었습니다! 카드를 먼저 뽑으시고 아래에서 나오는 승차권을 챙겨주세요.',
      pose: AvatarPose.complete,
      listenAfterSpeak: false,
    );

    await Future.delayed(const Duration(seconds: 3));
    if (!_disposed) resetToIdle();
  }

  // [역할] 예매 완료·무응답 3회·배차 없음 3회 시 모든 예매 상태와 타이머·음성을 정리하고 다음 손님을 위해 지역 방언 특화 프로필까지 자동 초기화
  // [이론] (4장: 단일 화면 구조에서 Navigator.pop 없이 상태 초기화 한 번으로 대기 화면 복귀), (8장/9장: 타이머·STT·TTS 정리), (11장: 세션 종료 시 AI 근거·특화 상태 자동 폐기)
  void resetToIdle() {
    _cancelAllTimers();
    try {
      _speech.cancel();
      _tts.stop();
    } catch (_) {}
    _step = KioskStep.idle;
    _pose = AvatarPose.idle;
    _isProcessing = false;
    _isSpeaking = false;
    _isListening = false;
    _sttClientErrorCount = 0;
    _retryCount = 0;
    _noScheduleRetryCount = 0;
    _selectedDestination = null;
    _selectedDate = DateTime.now();
    _availableSchedules = [];
    _selectedSchedule = null;
    _selectedSeat = null;
    _lastRecognizedWords = '';
    _lastCandidates = [];

    // 예매 완료 또는 세션 종료 시 다음 손님을 위해 지역 방언 특화 상태 자동 초기화
    _dialectProfile = DialectProfile.empty();
    unawaited(dialectRepository.resetProfile());
    debugPrint('[세션 종료] 다음 손님을 위해 지역 방언 특화 프로필 자동 초기화 완료');

    if (!_disposed) notifyListeners();
  }

  // [역할] 보관 중인 타이머를 안전하게 취소하고 null로 비우는 헬퍼 메서드
  // [이론] (8장: Timer?.cancel() 후 null 대입으로 잔여 타이머 중복 실행 방지)
  void _cancelSilenceTimer() {
    _silenceTimer?.cancel();
    _silenceTimer = null;
  }

  void _cancelAllTimers() {
    _cancelSilenceTimer();
    _retryListenTimer?.cancel();
    _retryListenTimer = null;
  }

  // [역할] Provider가 제거될 때 호출되는 ViewModel 생명주기 종료 메서드: _disposed=true 설정 후 소유한 타이머·STT·TTS 자원을 모두 정리
  // [이론] (4장/7장/8장/9장: dispose() 자원 정리 책임 — 소유자가 만든 타이머·음성 세션 정리 및 dispose 이후 notifyListeners() 호출 원천 차단, super.dispose() 호출)
  @override
  void dispose() {
    _disposed = true;
    _cancelAllTimers();
    _speech.cancel();
    _tts.stop();
    super.dispose();
  }
}
// ==================== [구간 끝: KioskViewModel] ====================