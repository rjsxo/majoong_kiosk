import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../models/bus_schedule.dart';
import '../models/kiosk_state_data.dart';
import '../repositories/bus_repository.dart';
import '../services/clova_ai_service.dart';

class KioskViewModel extends ChangeNotifier {
  final BusRepository busRepository;
  final ClovaAiService aiService;

  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _speechInitialized = false;
  KioskStep _step = KioskStep.idle;
  AvatarPose _pose = AvatarPose.idle;
  bool _isProcessing = false;
  bool _isSpeaking = false;
  bool _isListening = false;
  bool _disposed = false;

  final String _departureCity = '천안';
  String? _selectedDestination;
  DateTime _selectedDate = DateTime.now();
  List<BusSchedule> _availableSchedules = [];
  BusSchedule? _selectedSchedule;
  String? _selectedSeat;
  final List<String> availableSeats = ['3', '4', '7', '8'];

  String _aiMessage = '';
  String _lastRecognizedWords = '';
  int _paymentCountdown = 5;

  Timer? _silenceTimer;
  int _retryCount = 0;
  int _noScheduleRetryCount = 0;
  static const int _maxRetries = 3;

  KioskViewModel({
    required this.busRepository,
    required this.aiService,
  }) {
    _initTts();
  }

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

  String get formattedSelectedDate =>
      '${_selectedDate.month}월 ${_selectedDate.day}일';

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

  Future<bool> _ensureSpeechInitialized() async {
    if (_speechInitialized) return true;
    try {
      _speechInitialized = await _speech.initialize(
        onStatus: (status) {
          debugPrint('[STT STATUS] 현재 마이크 상태: $status');
          if ((status == 'notListening' || status == 'done') &&
              !_isSpeaking &&
              !_isProcessing &&
              _silenceTimer != null &&
              _silenceTimer!.isActive &&
              _lastRecognizedWords.isEmpty) {
            Future.delayed(const Duration(milliseconds: 250), () {
              if (!_disposed &&
                  !_isProcessing &&
                  !_isSpeaking &&
                  _step != KioskStep.idle) {
                _listenOnce();
              }
            });
          }
        },
        onError: (errorNotification) {
          debugPrint('[STT ERROR] ${errorNotification.errorMsg}');
        },
      );
      return _speechInitialized;
    } catch (e) {
      return false;
    }
  }

  Future<void> startKioskSession() async {
    if (_step != KioskStep.idle) return;
    debugPrint('\n================ [세션 시작] ================');
    _retryCount = 0;
    _noScheduleRetryCount = 0;
    _selectedDestination = null;
    _selectedDate = DateTime.now();
    _availableSchedules = [];
    _selectedSchedule = null;
    _selectedSeat = null;
    _lastRecognizedWords = '';

    await _ensureSpeechInitialized();

    _step = KioskStep.askDestination;
    await _speakAndListen(
      message: '안녕하세요 버스터미널 예매를 진행하겠습니다. 어디를 가시나요?',
      pose: AvatarPose.greeting,
    );
  }

  Future<void> _speakAndListen({
    required String message,
    required AvatarPose pose,
    bool listenAfterSpeak = true,
  }) async {
    _cancelSilenceTimer();
    _lastRecognizedWords = '';
    _isListening = false;
    try {
      await _speech.stop();
    } catch (_) {}

    _aiMessage = message;
    _pose = pose;
    _isSpeaking = true;
    if (!_disposed) notifyListeners();

    debugPrint('[TTS 발화 시작] "$message" (포즈: ${pose.name})');
    try {
      await _tts.speak(message);
    } catch (_) {
      await Future.delayed(const Duration(seconds: 3));
    }
    _isSpeaking = false;
    debugPrint('[TTS 발화 완료]');

    await Future.delayed(const Duration(milliseconds: 400));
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

  Future<void> _startListeningWithEightSecTimeout() async {
    _cancelSilenceTimer();
    _lastRecognizedWords = '';

    _silenceTimer = Timer(const Duration(seconds: 8), () {
      if (!_disposed && !_isProcessing) {
        if (_lastRecognizedWords.trim().isNotEmpty) {
          submitUserUtterance(_lastRecognizedWords);
        } else {
          _handleSilenceTimeout();
        }
      }
    });

    await _listenOnce();
  }

  Future<void> _listenOnce() async {
    final isReady = await _ensureSpeechInitialized();
    if (!isReady || _disposed) return;

    try {
      _isListening = true;
      if (!_disposed) notifyListeners();

      await _speech.listen(
        localeId: 'ko_KR',
        listenFor: const Duration(seconds: 8),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: false,
        onResult: (result) {
          final words = result.recognizedWords.trim();
          if (words.isEmpty) return;

          _lastRecognizedWords = words;
          debugPrint('[STT 인식중] "$words" (최종: ${result.finalResult})');

          _cancelSilenceTimer();
          if (result.finalResult) {
            submitUserUtterance(words);
          } else {
            _silenceTimer = Timer(const Duration(seconds: 3), () {
              if (!_disposed &&
                  !_isProcessing &&
                  _lastRecognizedWords.isNotEmpty) {
                submitUserUtterance(_lastRecognizedWords);
              }
            });
          }
        },
      );
    } catch (_) {}
  }

  Future<void> _handleSilenceTimeout() async {
    _isListening = false;
    try {
      await _speech.stop();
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

  Future<void> submitUserUtterance(String utterance) async {
    if (_isProcessing || utterance.trim().isEmpty) return;
    _isProcessing = true;
    _isListening = false;
    _cancelSilenceTimer();
    try {
      await _speech.stop();
    } catch (_) {}
    if (!_disposed) notifyListeners();

    debugPrint('\n----------------------------------------');
    debugPrint('[USER -> AI] 최종 발화: "$utterance" (단계: $_step)');

    try {
      if (_step == KioskStep.paymentGuide) {
        _isProcessing = false;
        await insertCardAndPay();
        return;
      }

      final result = await aiService.analyzeSpeech(
        currentStep: _step,
        userSpeech: utterance,
      );

      if (!result.isUnderstood) {
        _isProcessing = false;
        await _speakAndListen(
          message: '죄송합니다 어르신, 잘 못 알아들었습니다. ${_getRepeatPromptForCurrentStep()}',
          pose: AvatarPose.reask,
        );
        return;
      }

      _retryCount = 0;
      await _advanceStateWithAiResult(result);
    } finally {
      _isProcessing = false;
    }
  }

  Future<void> _advanceStateWithAiResult(AiParseResult result) async {
    switch (_step) {
      case KioskStep.askDestination:
        _selectedDestination = result.extractedValue ?? '안산';
        _step = KioskStep.confirmDestination;
        await _speakAndListen(
          message: '말씀하신 도착지가 $_selectedDestination 맞을까요?',
          pose: AvatarPose.pointCenter,
        );
        break;

      case KioskStep.confirmDestination:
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
            final timeStr =
                '${now.hour}시 ${now.minute}분';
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

      case KioskStep.askDate:
        final val = result.extractedValue;
        if (val == 'PAST_OR_TODAY' || val == null || val.length != 8) {
          await _speakAndListen(
            message: '오늘 이후 날짜로만 예약이 가능합니다. 내일이나 모레처럼 다시 말씀해 주세요.',
            pose: AvatarPose.reask,
          );
          return;
        }

        final y = int.parse(val.substring(0, 4));
        final m = int.parse(val.substring(4, 6));
        final d = int.parse(val.substring(6, 8));
        _selectedDate = DateTime(y, m, d);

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
            message:
            '$m월 $d일에도 예약 가능한 버스가 없습니다. 다른 날짜를 말씀해 주세요.',
            pose: AvatarPose.reask,
          );
        }
        break;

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

        final val = result.extractedValue ?? 'FASTEST';
        if (val == 'FASTEST') {
          _selectedSchedule = _availableSchedules.first;
        } else {
          _selectedSchedule = _availableSchedules.firstWhere(
                (s) => s.formattedDepTime.compareTo(val) >= 0,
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

      case KioskStep.confirmTime:
        if (result.isAffirmative == true) {
          _step = KioskStep.askSeat;
          await _speakAndListen(
            message:
            '현재 앞쪽 3번, 4번과 뒤쪽 7번, 8번 좌석이 남아 있습니다. 몇 번 자리로 드릴까요?',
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

      case KioskStep.askSeat:
        _selectedSeat = result.extractedValue ?? '3';
        _step = KioskStep.confirmSeat;
        await _speakAndListen(
          message:
          '$_selectedSeat번 좌석, 요금은 ${_selectedSchedule?.charge ?? 9800}원입니다. 이 자리가 맞을까요?',
          pose: AvatarPose.pointCenter,
        );
        break;

      case KioskStep.confirmSeat:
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

  Future<void> insertCardAndPay() async {
    if (_step != KioskStep.paymentGuide && _step != KioskStep.paymentProcessing) {
      return;
    }
    _cancelSilenceTimer();
    _isListening = false;
    try {
      await _speech.stop();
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

  void resetToIdle() {
    _cancelSilenceTimer();
    try {
      _speech.stop();
      _tts.stop();
    } catch (_) {}
    _step = KioskStep.idle;
    _pose = AvatarPose.idle;
    _isProcessing = false;
    _isSpeaking = false;
    _isListening = false;
    _retryCount = 0;
    _noScheduleRetryCount = 0;
    _selectedDestination = null;
    _selectedDate = DateTime.now();
    _availableSchedules = [];
    _selectedSchedule = null;
    _selectedSeat = null;
    _lastRecognizedWords = '';
    if (!_disposed) notifyListeners();
  }

  void _cancelSilenceTimer() {
    _silenceTimer?.cancel();
    _silenceTimer = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelSilenceTimer();
    _speech.stop();
    _tts.stop();
    super.dispose();
  }
}