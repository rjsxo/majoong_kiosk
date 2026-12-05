# 마중(Ma-Joong) 코드 기반 기말고사 실기 대비 정리

> **작성 목적:** 기말고사가 단순 이론 암기가 아니라 **우리 팀(마중) 실제 코드 내에서 동작 흐름, 이벤트 연결 위치, 적용된 이론을 설명하는 서술형**으로 출제됨에 따라, 최종 제출 소스(`lib/`)의 실제 클래스·함수·변수명을 근거로 바로 답안을 작성할 수 있게 정리한 문서입니다.

---

## 1. 동작 흐름도 (실제 코드 실행 순서)

### 1-1. 앱 시작 및 초기화 흐름
```text
main() [lib/main.dart]
 └─ runApp(const MajungKioskApp())
     └─ ChangeNotifierProvider<KioskViewModel>(create: ...)
         ├─ TagoBusService() → TagoBusRepository(service) 생성
         ├─ ClovaAiService() 생성
         ├─ DialectProfileRepository() 생성
         └─ KioskViewModel(busRepository, aiService, dialectRepository) 생성
             ├─ 생성자 내부: _initTts() (ko-KR, 속도 0.48, awaitSpeakCompletion: true)
             └─ 생성자 내부: _initFreshDialectSession() (새 손님 대기를 위해 방언 프로필 초기화)
                 └─ 완료 시 notifyListeners() → KioskScreen 우측 상단 배지 갱신
     └─ MaterialApp(home: const KioskScreen())
         └─ KioskScreen.build()
             ├─ final vm = context.watch<KioskViewModel>()
             └─ Stack [ AvatarVideoPlayer(pose: vm.pose), StepOverlayCard(vm: vm), 상단 배지, 하단 결제 영역 ]
```

### 1-2. 1턴 음성 대화 및 AI·API 처리 상세 흐름 (가장 중요한 핵심 흐름)
```text
[1] 사용자 화면 터치 (idle 상태)
    └─ KioskScreen의 GestureDetector.onTap → vm.startKioskSession()
        ├─ 예매 변수(_selectedDestination 등), 카운터 및 방언 프로필(dialectRepository.resetProfile) 초기화
        ├─ _ensureSpeechInitialized() → speech_to_text 초기화 및 onStatus / onError 콜백 등록
        └─ _step = KioskStep.askDestination → _speakAndListen(안내문구, AvatarPose.greeting)

[2] TTS 안내 발화 및 자가 수음 차단 (_speakAndListen)
    ├─ _cancelAllTimers() (기존 타이머 정리)
    ├─ _isListening = false, _isSpeaking = true, _isProcessing = false
    ├─ await _speech.cancel() (잔여 마이크 세션 강제 종료)
    ├─ notifyListeners() → AvatarVideoPlayer가 새 pose 영상으로 전환
    ├─ await _tts.speak(message) (발화 완료까지 대기)
    ├─ _isSpeaking = false
    └─ await Future.delayed(450ms) (안드로이드 오디오 포커스 충돌 방지)
        └─ _startListeningWithEightSecTimeout() 호출

[3] STT 음성 수음 및 타이머 제어 (_listenOnce)
    ├─ _isListening = true, _pose = AvatarPose.listening → notifyListeners()
    ├─ _silenceTimer = Timer(8초, _handleSilenceTimeout) 시작
    └─ _speech.listen(localeId: 'ko_KR', listenMode: ListenMode.dictation, onResult: ...)
        ├─ [가드] if (_disposed || _isSpeaking || _isProcessing || !_isListening) return;
        ├─ result.recognizedWords → _lastRecognizedWords 저장
        ├─ result.alternates → _lastCandidates (List<SpeechCandidate>) 저장
        ├─ 말하기 감지 시 _silenceTimer를 3초 유예 타이머로 재설정
        └─ result.finalResult == true 또는 onStatus == 'done' (350ms 후)
            └─ submitUserUtterance(_lastRecognizedWords, candidates: _lastCandidates) 호출

[4] AI 분석 및 상태 전이 (submitUserUtterance)
    ├─ [중복 방지] if (_isProcessing || _isSpeaking) return; → _isProcessing = true, _isListening = false
    ├─ final aiResult = await aiService.analyzeSpeech(
    │     currentStep: _step, userSpeech: utterance, candidates: effectiveCandidates,
    │     dialectProfile: _dialectProfile, availableTimes: ..., availableSeats: ...,
    │     referenceDate: DateTime.now(), currentTargetSummary: _buildCurrentTargetSummary())
    │   ├─ [askDate 단계] 단순 날짜는 _parseDateExpression() 선행 변환, 복합·요일 표현(_isComplexDateExpression)은 CLOVA에 위임
    │   ├─ _collectUniqueCandidateTexts() (최대 5개 후보 수집)
    │   ├─ _buildCorrectionHints() (재확인/일반 문맥별 사투리 오인식 보정 힌트 생성, 단독 "마슈"→"맞슈" 부정어 가드 포함)
    │   ├─ _buildStepGroundingContext() (오늘 날짜·요일, 실제 배차 시간표, 잔여 좌석 속성, 확인 대상 요약 주입)
    │   ├─ http.post(CLOVA HCX-003, temperature: 0.1, maxTokens: 220).timeout(6초)
    │   ├─ statusCode == 200 → jsonDecode() → AiParseResult 생성
    │   │   ├─ _resolveDialectRegion() (로컬 방언 사전/정규식 우선 판별 + 특징/애매 구분)
    │   │   └─ _sanitizeDialectPhrase() (표준어 허위 방언 문구 차단)
    │   └─ 실패/타임아웃 시 → _localDialectParser() 오프라인 백업 파싱
    ├─ if (!aiResult.isUnderstood) → 학습 제외, AvatarPose.reask로 재질문
    ├─ _recordDialectIfDetected(aiResult, utterance)
    │   └─ DialectProfileRepository.recordDialectObservation() → 세션 방언 누적
    │       └─ 차등 임계치(특징 사투리 2회 / 애매 사투리 3회) & 우세 비중 60% 이상 → lockedRegion 확정
    └─ _advanceStateWithAiResult(aiResult) → 다음 KioskStep으로 전이 및 notifyListeners()
```

### 1-3. 전체 11단계 상태 머신(`KioskStep`) 예매 흐름도
```text
idle (초기 대기)
  │ [화면 터치: startKioskSession() — 새 손님 방언 프로필 초기화]
  ▼
askDestination (목적지 질문) ──▶ extractedValue(조사·방언 어미 제거, 2자 이상) 추출
  ▼
confirmDestination (목적지 재확인)
  ├─ [부정] ──▶ askDestination 복귀
  ├─ [불명확(null)] ──▶ 재질문 (현재 단계 유지)
  └─ [긍정] ──▶ TagoBusRepository.getSchedulesForDate(천안, 목적지, 오늘) 호출
                  ├─ [오늘 남은 배차 있음] ──▶ askTime
                  └─ [막차 종료/배차 없음] ──▶ askDate
                                                └─ 단순 날짜 선행 파싱 또는 CLOVA 요일 계산 후 오늘 이후 검증 → 배차 조회
                                                   (3회 연속 배차 없음 시 resetToIdle())
  ▼
askTime (출발 시각 선택) ──▶ 'FASTEST'/'FIRST'(첫차), 'LAST'/'LATEST'(막차), 'HH:mm' 정규식 검증 후 배차 매칭
  ▼
confirmTime (출발 시각 재확인) ──▶ [긍정] askSeat / [부정] askTime
  ▼
askSeat (좌석 선택) ──▶ availableSeats(['3', '4', '7', '8']) 포함 여부 검증 (번호·위치 속성 자유 발화 지원)
  ▼
confirmSeat (좌석·요금 재확인) ──▶ [긍정] paymentGuide / [부정] askSeat
  ▼
paymentGuide (하단 카드 투입구 손짓 안내: point_bottom.mp4)
  │ [하단 220px 터치 / 카드 박스 터치 / 음성 발화 → insertCardAndPay()]
  ▼
paymentProcessing (5초 카운트다운: _paymentCountdown, Future.delayed 1초 반복)
  ▼
completed (발권 완료 및 카드 회수 안내: complete.mp4, Future.delayed 3초 유지)
  │ [3초 경과 → resetToIdle() — 다음 손님을 위해 방언 특화 프로필 자동 초기화]
  ▼
idle (초기 대기 복귀)
```

---

## 2. 이론에 나온 이벤트가 우리 코드 어디에 쓰였나?

교재(2장 Callback, 3~4장 Interaction/State, 8장 Timer/Stream, 9장 STT 콜백)에서 다룬 이벤트 처리 방식이 마중 코드에서 정확히 어디에 어떻게 쓰였는지 정리했습니다.

### 2-1. 사용자 터치(제스처) 이벤트 (`GestureDetector`)
| 이벤트 속성 | 사용 파일 및 위치 | 연결된 콜백 코드 | 실행되는 동작 |
| :--- | :--- | :--- | :--- |
| **`onTap`** | `lib/views/kiosk_screen.dart` (초기 대기 화면 오버레이) | `onTap: () => vm.startKioskSession()` | `idle` 상태에서 화면 아무 곳이나 누르면 예매 세션을 시작하고 첫 인사 발화 |
| **`onLongPress`** | `lib/views/kiosk_screen.dart` (우측 상단 방언 상태 배지) | `onLongPress: () => vm.resetDialectProfile()` | 현재 세션의 방언 학습 프로필을 수동 초기화(`특징 2회 / 애매 3회` 대기 상태 복귀) |
| **`onTap`** | `lib/views/kiosk_screen.dart` (화면 하단 220px 결제 영역) | `onTap: () => vm.insertCardAndPay()` | `paymentGuide` 단계에서 실제 카드 투입 대신 하단 터치로 결제 진행 |
| **`onTap`** | `lib/views/widgets/step_overlay_card.dart` (결제 안내 카드) | `onTap: () => vm.insertCardAndPay()` | `paymentGuide` 단계에서 중앙 카드 안내 박스를 눌러도 결제 진행 |

### 2-2. 음성 인식(STT) 비동기 콜백 이벤트 (`speech_to_text` — 교재 9장)
| 이벤트(콜백) | 사용 파일 및 위치 | 등록 방식 및 처리 로직 |
| :--- | :--- | :--- |
| **`onResult`** | `lib/viewmodels/kiosk_view_model.dart` (`_listenOnce` 내부 `_speech.listen`) | 마이크가 음성을 인식할 때마다 호출됨. 최상단 가드(`_disposed \|\| _isSpeaking \|\| _isProcessing \|\| !_isListening`) 통과 시 `result.recognizedWords`와 `result.alternates`를 저장. `result.finalResult == true`이면 즉시 `submitUserUtterance()` 호출 |
| **`onStatus`** | `lib/viewmodels/kiosk_view_model.dart` (`_ensureSpeechInitialized` 내부 `_speech.initialize`) | STT 상태 변화(`listening`, `notListening`, `done`) 수신. `done` 수신 시 수집된 텍스트가 있으면 350ms 뒤 `submitUserUtterance()` 호출, 없으면 단일 `_retryListenTimer`로 재시작 |
| **`onError`** | `lib/viewmodels/kiosk_view_model.dart` (`_ensureSpeechInitialized` 내부 `_speech.initialize`) | STT 오류(`error_client`, `error_busy` 등) 수신. 클라이언트 오류가 2회 이상 누적되면 `_retryListenTimer?.cancel()`로 무한 재시도 폭주를 중단 |

### 2-3. 타이머 및 비동기 지연 제어 (`Timer`, `Future.delayed` — 교재 5장, 8장)
| 변수 / 호출 | 사용 파일 및 위치 | 동작 방식 및 콜백 |
| :--- | :--- | :--- |
| **`_silenceTimer`** (`Timer`) | `lib/viewmodels/kiosk_view_model.dart` (`_startListeningWithEightSecTimeout`, `_listenOnce`) | 8초 무응답 시 `_handleSilenceTimeout()` 실행. 사용자가 말을 시작하면 기존 타이머를 취소하고 3초 유예 타이머로 재설정해 말이 끊기지 않게 보호 |
| **`_retryListenTimer`** (`Timer`) | `lib/viewmodels/kiosk_view_model.dart` (`_ensureSpeechInitialized`의 `onStatus`) | STT가 조기 종료(`done`)되었을 때 중복 타이머가 쌓이지 않도록 이전 타이머를 `cancel()`한 뒤 350ms 후 단일 재수음 예약 |
| **`Future.delayed(1초)` 반복** | `lib/viewmodels/kiosk_view_model.dart` (`insertCardAndPay`) | `for (int i = 5; i > 0; i--)` 루프에서 1초마다 `_paymentCountdown`을 감소시키고 `notifyListeners()` 호출 후 `completed` 전이 |
| **`Future.delayed(3초)`** | `lib/viewmodels/kiosk_view_model.dart` (`insertCardAndPay`) | 예매 완료(`completed`) 화면을 3초간 유지한 뒤 자동으로 `resetToIdle()`을 호출해 초기 대기 화면 복귀 및 방언 프로필 초기화 |

### 2-4. 위젯·객체 생명주기(Lifecycle) 이벤트 (교재 4장, 7장, 8장, 9장)
| 생명주기 메서드 | 사용 파일 및 클래스 | 역할 및 내부 처리 |
| :--- | :--- | :--- |
| **`initState()`** | `lib/views/widgets/avatar_video_player.dart` (`_AvatarVideoPlayerState`) | 위젯 최초 생성 시 초기 `widget.pose`에 해당하는 MP4 영상을 로드(`_switchVideo`) |
| **`didUpdateWidget()`** | `lib/views/widgets/avatar_video_player.dart` (`_AvatarVideoPlayerState`) | 부모(`KioskScreen`)가 새 `pose`를 내려줄 때 `oldWidget.pose != widget.pose`를 비교해 달라졌을 때만 `_switchVideo()` 실행 |
| **`dispose()`** | `lib/views/widgets/avatar_video_player.dart` (`_AvatarVideoPlayerState`) | 위젯 제거 시 현재 `VideoPlayerController`를 `dispose()`해 메모리 누수 방지 |
| **`dispose()`** | `lib/viewmodels/kiosk_view_model.dart` (`KioskViewModel`) | `_disposed = true` 설정(비동기 콜백의 `notifyListeners()` 차단), 모든 `Timer.cancel()`, `_speech.cancel()`, `_tts.stop()` 정리 |

---

## 3. 우리 코드에서 사용된 교재 이론 내용 (장별 매핑)

시험에서 **"교재에서 배운 OO 개념이 우리 팀 코드에 어떻게 적용되어 있는가?"**라고 물었을 때 바로 답할 수 있도록 정리했습니다.

### ① Dart 기초 문법 및 모델링 (교재 2장)
* **library 단위 `_private`:** `kiosk_view_model.dart`의 `_step`, `_isSpeaking`, `_speakAndListen()` 등은 밑줄(`_`)로 캡슐화하고, 외부 View에서는 `KioskStep get step => _step;` 같은 **getter**로만 읽기 전용 접근을 허용함.
* **`final` vs `const`:** 불변 데이터 모델(`BusSchedule`, `AiParseResult`, `SpeechCandidate`)과 위젯 필드는 `final`로 선언하고, 바뀌지 않는 UI(`const SizedBox`, `const Icon`)와 컴파일 타임 상수(`DialectProfile.distinctiveThreshold = 2`, `ambiguousThreshold = 3`, `minDominanceRatio = 0.6`)에는 `const` / `static const`를 사용함.
* **Named Parameter + `required`:** `BusSchedule({required this.depDateTime, ...})`, `analyzeSpeech({required KioskStep currentStep, required String userSpeech, ...})`처럼 매개변수 이름을 명시해 가독성과 안전성을 확보함.
* **Callback과 익명 함수 (`() => ...`):** `GestureDetector`의 `onTap`은 `void Function()` 타입을 요구하므로, 인자가 필요하거나 메서드 호출을 지연시키기 위해 `onTap: () => vm.startKioskSession()` 형태로 익명 함수를 전달함.

### ② Flutter UI 구성과 레이아웃 (교재 3장)
* **`Stack` + `Positioned` + `Align`:** `KioskScreen`에서 전체 화면 배경 영상(`AvatarVideoPlayer`) 위에 정보 카드(`StepOverlayCard`), 우측 상단 방언 배지(`Positioned`), 하단 결제 터치 영역(`Positioned(bottom: 0, height: 220)`)을 겹쳐 배치함.
* **얼굴 비가림 배치 & 반응형 스케일링 (`LayoutBuilder`):** `StepOverlayCard`에서 `Align(alignment: const Alignment(0.0, 0.28))`으로 매표원 얼굴을 가리지 않고 가슴 위치에 카드를 고정했으며, `LayoutBuilder`의 `constraints.maxWidth`를 기준으로 스케일(`0.85~1.4`)을 계산함.
* **`Wrap`과 `Chip`:** `askTime` 단계에서 여러 개의 출발 시각 버튼을 가로로 나열하되, 화면 폭이 부족하면 자동으로 다음 줄로 넘어가도록 `Wrap` 위젯을 사용함.
* **`ClipRRect` / `BoxDecoration`:** 안내 카드의 둥근 모서리와 반투명 배경(`Colors.black.withOpacity(...)`)으로 영상 위 텍스트의 가독성을 확보함.

### ③ 선언형 UI와 상태 관리 (교재 4장, 7장)
* **선언형 UI ($UI = f(state)$):** `Navigator.push()`로 화면을 옮기지 않고, `KioskScreen` 단일 화면에서 `vm.step`과 `vm.pose` 값에 따라 `build()`가 현재 상태에 맞는 오버레이 위젯을 선언적으로 반환함.
* **Provider 기반 MVVM 아키텍처 (교재 7장 핵심):**
  * **View (`KioskScreen`, `StepOverlayCard`, `AvatarVideoPlayer`):** 상태 표시와 터치 이벤트 전달만 담당.
  * **ViewModel (`KioskViewModel extends ChangeNotifier`):** 11단계 상태 머신, 음성 제어, 타이머 및 세션 방언 생명주기 관리. 상태 변경 후 `notifyListeners()` 호출.
  * **Repository (`TagoBusRepository`, `DialectProfileRepository`):** 데이터 중계, 출발 시각 정렬, 세션 방언 프로필 저장·초기화 담당.
  * **Service (`ClovaAiService`, `TagoBusService`):** 외부 HTTP API 호출과 원시 JSON 파싱 담당.
* **`ChangeNotifierProvider` + `context.watch`:** `lib/main.dart` 최상단에 `ChangeNotifierProvider`로 `KioskViewModel`을 제공하고, `KioskScreen.build()`에서 `context.watch<KioskViewModel>()`로 변경 알림을 구독해 화면을 자동 갱신함.
* **`_disposed` 방어 (교재 5장 `mounted` / 7·8장 `_disposed`):** 비동기 작업(`await`) 완료 후 이미 해제된 ViewModel에서 `notifyListeners()`가 호출되는 오류를 막기 위해 `if (_disposed) return;` 가드를 적용함.

### ④ 비동기 프로그래밍, HTTP, JSON 처리 (교재 5장, 6장)
* **`Future` / `async` / `await`:** 네트워크 요청(`http.get`, `http.post`), TTS 발화 대기(`await _tts.speak()`), 영상 초기화(`await controller.initialize()`), 로컬 저장소 읽기/쓰기(`shared_preferences`) 등 모든 비동기 작업에 적용함.
* **HTTP 통신과 `statusCode` / `.timeout()` / `try-catch-finally`:**
  * `ClovaAiService`는 `http.post()`로 `jsonEncode()`한 본문을 보내고 `.timeout(const Duration(seconds: 6))`를 적용함.
  * `response.statusCode == 200` 확인 후 `jsonDecode(utf8.decode(response.bodyBytes))`로 한글 깨짐 없이 파싱하며, `catch` 블록에서 `_localDialectParser()`로 오프라인 백업 처리하고 `finally`에서 `_isProcessing = false` 상태를 해제함.
* **API 키 보안 (`String.fromEnvironment`):** 교재 5장 방식대로 코드에 키를 하드코딩하지 않고 `--dart-define-from-file=api_keys.json`으로 실행 시 주입받음.

### ⑤ 모바일 장치 연결 및 플러그인 (교재 9장)
* **플러그인(Platform Channel) 활용:** 안드로이드 네이티브 마이크(`speech_to_text`), 음성 합성(`flutter_tts`), 비디오 디코더(`video_player`), 로컬 저장소(`shared_preferences`)를 플러그인으로 연결함.
* **STT 콜백 구조 (`initialize` → `listen` → `onResult` / `onStatus` / `onError` → `cancel`):** 교재 9장의 STT 구조에 더해, TTS 안내 음성이 마이크에 다시 들어가는 자가 수음을 막기 위해 `_isSpeaking` 플래그와 450ms 대기 로직을 추가해 현장 안정성을 높임.

### ⑥ 생성형 AI 활용 기법 (교재 5장, 11장)
* **구조화된 출력 (JSON 강제):** 교재 11장의 스키마 개념과 동일하게, CLOVA Studio에 `{"understood", "affirmative", "value", "region", "regionConfidence", "dialectPhrase", "normalized"}` 7개 필드의 한 줄 JSON만 반환하도록 프롬프트와 `temperature: 0.1`로 제어해 앱 코드가 `if`문으로 즉시 분기할 수 있게 함.
* **근거를 포함한 프롬프트 (Grounding — 교재 11장 핵심):** `_buildStepGroundingContext()`를 통해 오늘 날짜·요일, 실제 조회된 배차 시간표(`availableTimes`), 잔여 좌석의 위치 속성(`3: 앞·창가`, `4: 앞·통로`, `7: 뒤·창가`, `8: 뒤·통로`), 현재 확인 중인 예매 요약(`currentTargetSummary`), 그리고 이번 손님의 방언 특화 규칙(`lockedRegion` 및 수집 발화)을 프롬프트에 동적으로 주입함. 덕분에 *"제일 마지막 차"*, *"멀미해서 앞쪽 창가"*, *"이번 주 일요일"* 같은 랜덤 자연어 발화도 정확히 해석함.
* **3자 중개 구조 (`TAGO API ↔ Flutter 앱 ↔ CLOVA AI`):** 교재 11장의 Function Calling처럼 앱이 중앙에서 외부 API와 AI를 중개하되, 조회 결과를 다시 AI에 보내 문장을 만드는 2회 왕복을 생략하고 **AI는 파라미터 추출(1회 호출)만, 배차 조회·검증·TTS 안내 문장 조합은 앱 상태 머신이 직접 수행**하여 응답 지연·토큰 비용·오발권 위험을 줄임.