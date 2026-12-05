# 2026 모바일프로그래밍 기말고사 오픈북 대비 종합 정리 (마중 기준)

> **활용 안내:** 오픈북 시험장에서 Ctrl+F로 키워드를 검색해 바로 서술형 답안으로 옮겨 적을 수 있도록 **정답 기준 문장 + 최종 제출 마중 소스 파일·함수·변수명** 중심으로 정리했습니다.

## PART 1. 마지막 교재 핵심 정리 (10장 · 11장)

### 10장. Firebase 클라우드 저장소와 실시간 공유

* **Firebase(BaaS) 3대 제품 역할 분리**
  * **Authentication:** 로그인 및 고유 식별자(**UID**) 발급 (익명 로그인: `signInAnonymously()`, 현재 사용자: `currentUser`).
  * **Cloud Firestore:** 가벼운 텍스트/메타데이터를 **컬렉션 → 문서 → 필드** 구조로 저장·조회·실시간 동기화.
  * **Cloud Storage:** 사진·영상 같은 대용량 파일을 **버킷 → 경로 → 파일** 구조로 저장 (`ref().putFile()` → `getDownloadURL()`).
  * **분리 이유:** DB는 작은 글자 검색·정렬에 최적화되어 있고, Storage는 큰 파일을 저렴하게 보관하기 위함. 목록은 Firestore에서 가볍게 받고, 이미지는 화면에 보일 때 `Image.network(url)`로 내려받음.
* **쓰기 4종과 특수 값 (`FieldValue`)**
  * `collection().add(map)`: 문서 ID 자동 생성 / `doc(id).set(map)`: 지정 ID로 전체 쓰기(덮어쓰기) / `doc(id).update(map)`: 일부 필드만 수정 / `doc(id).delete()`: 문서 삭제(Storage 파일은 별도 삭제 필요).
  * `FieldValue.serverTimestamp()`(서버 시각 기록), `FieldValue.arrayUnion([uid])`(중복 없는 배열 추가, 좋아요 구현).
* **Future(`get()`) vs Stream(`snapshots()`)**
  * `get()`: 현재 값을 **한 번**만 읽음. 문서가 없어도 `null`이 아니라 `DocumentSnapshot`이 오며 `doc.exists`로 존재 여부 확인.
  * `snapshots()`: 데이터 변경 시마다 `QuerySnapshot`을 계속 전달하는 **Stream**. `.listen((snap) => setState(...))`로 실시간 목록 갱신.
* **보안 규칙(인증 vs 인가)과 복합 색인**
  * **인증(Authentication):** 누구인가 (`request.auth.uid`). **인가(Authorization):** 무엇을 할 수 있는가(서버 보안 규칙이 검사, 앱 코드 변조로 우회 불가).
  * **복합 색인(Composite Index):** `.where('regionId', isEqualTo: ...)`와 `.orderBy('capturedAt', descending: true)`처럼 조건과 정렬을 함께 쓰면 복합 색인이 필요하며, 없으면 `FAILED_PRECONDITION` 오류 발생.

### 11장. 생성형 AI의 다양한 활용법

* **AI가 아는 것 vs 모르는 것 → 앱의 3가지 역할**
  * AI는 실시간 데이터(현재 기온, DB 목록)를 모르므로 모르면 지어낼 수 있음(환각).
  * 앱이 앞뒤에서 해줄 일: **① 근거 넣기(프롬프트에 조회값 주입)**, **② 모양 정하기(JSON 구조화 출력)**, **③ 함수 연결(Function Calling)**.
* **API 키 직접 호출 vs Firebase AI Logic**
  * **직접 호출 (`--dart-define` + `http.post`):** APK에 키가 포함될 수 있어 실험·로컬·서버용에 적합. (※ **마중 앱은 이 방식 사용**)
  * **Firebase AI Logic (`firebase_ai`):** API 키를 Firebase 서버가 보관하고, **App Check**(Play Integrity 등)로 진짜 우리 앱의 요청만 허용해 배포용 앱에 안전함.
* **AI 답도 상태 정보다:** 근거(예: 선택 지역·날씨)가 바뀌면 기존 AI 답변(`brief`)을 반드시 초기화해야 화면 숫자와 AI 문장의 불일치를 막을 수 있음.
* **멀티모달 입력:** 사진/음성 파일을 `readAsBytes()`로 읽어 `InlineDataPart('image/jpeg', bytes)`로 전달. 내부적으로는 패키지가 바이트를 **base64 문자열**로 변환해 JSON 본문에 담아 HTTPS POST 전송.
* **구조화된 출력 (`GenerationConfig` + `responseSchema`):** `responseMimeType: 'application/json'`과 `Schema.object` / `Schema.enumString`을 지정하면 앱 코드가 `if`문으로 바로 분기 가능한 고정 JSON만 반환됨.
* **함수 호출 (Function Calling) 6단계 흐름:**
  1. 앱 → AI: 질문 + 함수 설명서(`FunctionDeclaration`, `tools`) 전송
  2. AI → 앱: 글 답 없이 함수 호출 요청(`response.functionCalls`: `call.name`, `call.args`, `call.id`)
  3. 앱 → 외부 API/DB: 앱이 직접 `_runTool(call)` 실행 (값·횟수 검증, `maxToolRounds`로 무한 루프 방지)
  4. 외부 API/DB → 앱: 조회 결과 반환
  5. 앱 → AI: `Content.functionResponses([FunctionResponse(...)])`로 결과 전달
  6. AI → 앱: 최종 자연어 답글(`response.text`) 생성

## PART 2. 우리 프로젝트(마중) 실기·서술형 핵심 정답지

### 2-1. 코드의 어떤 부분이 무슨 이벤트인가? (이벤트 매핑표)

| 사용자/시스템 이벤트 | 발생 위치 (파일·위젯) | 연결된 콜백 / 실행 메서드 | 결과 및 상태 변화 |
| ----- | ----- | ----- | ----- |
| **초기 대기 화면 터치** | `kiosk_screen.dart` (`GestureDetector`) | `onTap: () => vm.startKioskSession()` | 예매 변수·카운터 및 새 손님 방언 프로필 초기화 → `askDestination` 전이 → 인사 영상·TTS 후 마이크 시작 |
| **우측 상단 방언 배지 길게 누르기** | `kiosk_screen.dart` (`GestureDetector`) | `onLongPress: () => vm.resetDialectProfile()` | `DialectProfileRepository.resetProfile()` 호출 → 현재 세션 방언 학습 수동 초기화 |
| **결제 안내 하단 220px 터치** | `kiosk_screen.dart` (`Positioned` + `GestureDetector`) | `onTap: () => vm.insertCardAndPay()` | `paymentGuide` → `paymentProcessing` 전이, 5초 카운트다운 후 `completed` → 3초 뒤 `resetToIdle()`(방언 자동 초기화 포함) |
| **결제 안내 카드 박스 터치** | `step_overlay_card.dart` (`GestureDetector`) | `onTap: () => vm.insertCardAndPay()` | 위와 동일하게 결제 진행 트리거 |
| **마이크 음성 인식 결과 도착** | `kiosk_view_model.dart` (`_speech.listen`) | `onResult: (result)` | `_disposed || _isSpeaking || _isProcessing || !_isListening` 가드 통과 시 `_lastRecognizedWords`, `_lastCandidates` 갱신 → `finalResult`면 즉시 `submitUserUtterance()` 호출 |
| **STT 상태 변경 (`done` 등)** | `kiosk_view_model.dart` (`_speech.initialize`) | `onStatus: (status)` | `done` 시 `_lastRecognizedWords`가 있으면 350ms 뒤 `submitUserUtterance()`, 없으면 단일 `_retryListenTimer`로 재시작 |
| **STT 오류 발생** | `kiosk_view_model.dart` (`_speech.initialize`) | `onError: (error)` | `error_client`/`error_busy` 2회 누적 시 `_retryListenTimer?.cancel()`로 무한 재시도 폭주 중단 |
| **8초 무응답 / 3초 유예 만료** | `kiosk_view_model.dart` (`_silenceTimer`) | `_handleSilenceTimeout()` | 발화 텍스트 있으면 분석 진행, 없으면 `_retryCount++` 후 재질문(3회 누적 시 `resetToIdle()`) |
| **아바타 포즈(`pose`) 변경** | `avatar_video_player.dart` (`StatefulWidget`) | `didUpdateWidget()` → `_switchVideo()` | 새 `VideoPlayerController`를 `initialize()` 완료 후 교체하고 이전 컨트롤러 `dispose()` |

### 2-2. 어떻게 AI를 따오는가? (CLOVA Studio 호출·파싱·연결 파이프라인)

1. **API 키 보안 주입 (`lib/services/clova_ai_service.dart`):**
   * 코드에 키를 직접 쓰지 않고 `const String.fromEnvironment('CLOVA_API_KEY')`로 실행 시 `--dart-define-from-file=api_keys.json`에서 주입받음.
2. **입력 전처리 — STT 다중 후보군, 문맥별 음운 보정 및 근거 주입:**
   * 안드로이드 STT가 사투리를 표준어로 오인식하는 문제(`기여→기어/기아`, `주이소→주유소`, `맞심더→마십니다`, `맞슈→마슈/맛슈`)를 막기 위해 `result.alternates` 전체 후보(`List<SpeechCandidate>`)를 수집함.
   * `_collectUniqueCandidateTexts()`로 최대 5개 후보를 추리고, `_buildCorrectionHints()`가 재확인 단계(`_confirmStepCorrections`, 단독 `"마슈"` 부정어 가드 `_hasNegationBeforeMasu` 포함)와 일반 단계(`_generalStepCorrections`)로 나누어 방언 원형 복원 힌트를 생성함.
   * `askDate` 단계는 단순 날짜(`"내일"`, `"모레"`, `"글피"`, `"12월 7일"`)는 `_parseDateExpression()`으로 선행 변환하되, 복합·요일 표현(`_isComplexDateExpression`: `"이번 주 일요일"`, `"내일 말고 모레"`)은 CLOVA AI에 위임함.
   * `_buildStepGroundingContext()`로 오늘 날짜·요일, 실제 조회된 배차 시간표(`availableTimes`), 잔여 좌석 위치 속성(`3: 앞·창가`, `4: 앞·통로`, `7: 뒤·창가`, `8: 뒤·통로`), 확인 대상 요약(`currentTargetSummary`)을 시스템 프롬프트에 동적으로 주입함.
3. **HTTP POST 요청 (`analyzeSpeech()`):**
   * 엔드포인트: Naver CLOVA Studio `HCX-003` Chat-Completions API.
   * `http.post()`로 헤더(`Authorization: Bearer $apiKey`, `Content-Type: application/json`)와 `jsonEncode()`한 본문(`messages`: `_buildSystemPrompt()` + `_buildUserPayload()`, `temperature: 0.1`, `maxTokens: 220`)을 전송하고 `.timeout(const Duration(seconds: 6))` 적용.
4. **JSON 파싱 및 결과 모델화 (`AiParseResult`):**
   * `response.statusCode == 200` 확인 후 `jsonDecode(utf8.decode(response.bodyBytes))`로 응답 텍스트 추출 → JSON 블록 파싱해 7개 필드(`understood`, `affirmative`, `value`, `region`, `regionConfidence`, `dialectPhrase`, `normalized`)를 `AiParseResult` 객체로 변환.
   * 목적지 단계는 `_stripKoreanParticles()`로 조사·방언 어미(`으로유`, `갈게유`, `주이소` 등)를 제거함.
5. **1인 세션 방언 판별·차등 특화 및 오프라인 백업:**
   * `_detectRegionLocally()`(특징 어휘 + `_chungcheongEndingRegex` + `_chungcheongNounYuRegex` + 애매 경계 어휘) 결과를 우선 채택(`_resolveDialectRegion`)하고 `_sanitizeDialectPhrase()`로 허위 방언 문구를 차단함.
   * 정상 이해(`isUnderstood == true`)된 발화만 `DialectProfileRepository.recordDialectObservation()`으로 누적하며, **특징 사투리 `2`회 (`distinctiveThreshold`) / 애매 사투리 `3`회 (`ambiguousThreshold`)** & 우세 비중 `60%` 이상 충족 시 해당 손님 세션의 `lockedRegion`이 확정되어 남은 예매 턴 동안 프롬프트·음운 보정·로컬 파서에 자동 반영됨.
   * 예매 완료 또는 세션 종료 시 `resetToIdle()`이 방언 프로필을 자동 초기화함.
   * 네트워크 오류·타임아웃(6초) 시 즉시 `_localDialectParser()`가 특화 권역 어휘를 우선해 오프라인 대체 파싱 수행.

### 2-3. 프로그램 전체 실행 흐름

1. **앱 시작 및 의존성 주입 (`lib/main.dart`):**
   * `main()` → `runApp(const MajungKioskApp())`.
   * `ChangeNotifierProvider`가 `TagoBusService` → `TagoBusRepository`, `ClovaAiService`, `DialectProfileRepository`를 조립해 `KioskViewModel` 생성·주입.
   * `KioskViewModel` 생성자에서 `_initTts()`(`ko-KR`, 속도 `0.48`)와 `_initFreshDialectSession()`(새 손님 대기 상태 초기화) 실행.
2. **화면 렌더링 (`KioskScreen`):**
   * `context.watch<KioskViewModel>()`로 상태 구독. `Navigator.push` 없이 단일 `Stack` 위에서 `AvatarVideoPlayer(pose: vm.pose)`와 `StepOverlayCard(vm: vm)`를 조건부 표시.
3. **1턴 음성 대화 사이클 (`KioskViewModel`):**
   * `startKioskSession()` → `_speakAndListen(message, pose)` (TTS 발화 중 `_isSpeaking=true`, `_speech.cancel()`, 종료 후 450ms 대기) → `_startListeningWithEightSecTimeout()` → `_listenOnce()` (8초 무응답 / 3초 유예 타이머) → `submitUserUtterance()` → `aiService.analyzeSpeech()`(실제 시간표·좌석·기준일 근거 주입) → `_recordDialectIfDetected()` → `_advanceStateWithAiResult()` → `notifyListeners()`.
4. **11단계 상태 머신 (`KioskStep`) 전이 흐름:**
   * `idle` → `askDestination` → `confirmDestination` → (TAGO 당일 잔여 배차 조회 / 막차 종료 시 `askDate`) → `askTime`(`FASTEST`/`LAST`/`HH:mm` 검증) → `confirmTime` → `askSeat`(번호·위치 속성 매핑) → `confirmSeat` → `paymentGuide` → `paymentProcessing`(5초 카운트다운) → `completed`(3초 완료 안내) → `resetToIdle()`(`idle` 복귀 및 방언 프로필 자동 초기화).

### 2-4. "코드를 직접 개입해 만들었는지" 검증하는 핵심 질문 & 모범 답안

교수님이 단순 AI 복붙 여부를 판별하기 위해 "왜 이렇게 구현했는가? / 이 코드가 빠지면 무슨 문제가 생기는가?"를 물을 가능성이 높습니다.

* **Q1. 왜 `Navigator.push` 화면 이동 대신 단일 `Stack` 구조를 썼나요?**
  * **답안:** 고령층은 화면이 계속 전환되면 현재 위치를 잃고 혼란을 느낍니다. `KioskScreen` 단일 `Stack`에서 `KioskStep`과 `AvatarPose` 상태만 바꾸어 배경 영상과 중앙 카드(`StepOverlayCard`)를 교체하면 전환 이질감이 없고, 어느 단계에서든 `resetToIdle()` 한 번으로 안전하게 초기화할 수 있습니다.
* **Q2. 11장 교재의 근거 주입(Grounding)·Function Calling과 마중의 3자 구조(`TAGO ↔ Flutter ↔ CLOVA`)는 어떻게 연결되나요?**
  * **답안:** AI가 외부 API에 직접 붙지 않고 앱이 중앙에서 중개한다는 뼈대는 같으며, 마중도 `_buildStepGroundingContext()`로 실제 배차 시간표·좌석 속성·오늘 날짜를 프롬프트에 근거로 주입해 *"제일 마지막 차"*, *"멀미해서 앞쪽 창가"* 같은 자유 발화를 해석합니다. 다만 Function Calling(AI 2회 왕복)과 달리 AI는 JSON 파라미터 추출(**1회 호출**)만 담당하고 배차 조회·검증·안내 문장 조합은 앱의 11단계 상태 머신이 직접 수행해 **응답 지연·토큰 비용·오발권 위험을 최소화**했습니다.
* **Q3. TTS와 STT를 함께 쓸 때 어떤 문제가 생겼고 코드로 어떻게 해결했나요?**
  * **답안:** 안드로이드 기기에서 TTS가 끝나자마자 마이크를 켜면 오디오 포커스 충돌로 STT가 즉시 꺼지거나(`error_client` 폭주), 기계 본인의 안내 목소리를 다시 녹음하는 **자가 수음** 문제가 발생했습니다. 이를 막기 위해 `_speakAndListen()` 진입 시 `_speech.cancel()`과 `_isSpeaking = true` 가드를 걸고, `onResult` 최상단에서 `_disposed || _isSpeaking || _isProcessing || !_isListening`이면 무시하며, TTS 종료 후 **450ms 대기** 뒤 마이크를 열도록 수정했습니다.
* **Q4. `AvatarVideoPlayer`에서 영상을 바꿀 때 왜 바로 이전 컨트롤러를 `dispose()`하지 않나요?**
  * **답안:** 기존 컨트롤러를 먼저 해제하면 새 영상이 초기화되는 동안 화면이 검게 깜빡입니다. `didUpdateWidget()` → `_switchVideo()`에서 새 `VideoPlayerController`의 `initialize()`가 완료되고 `setState()`로 교체된 뒤에 이전 컨트롤러를 `dispose()`하여 깜빡임을 제거했습니다.
* **Q5. TAGO 시외버스 API의 제약을 코드에서 어떻게 해결했나요?**
  * **답안:** TAGO API는 당일 배차만 조회되고 `'규암'` 같은 간이정류소가 누락되는 제약이 있습니다. `TagoBusService`에서 ① API 요청은 항상 오늘 날짜(`todayYmd`)로 보내 정규 시간표를 받은 뒤 요청 날짜로 치환했고, ② `_terminalAliases`(`규암→부여` 등) 매핑표와 ③ 누락 노선 백업 시간표(`_getRealFallbackTimetable`)를 두어 시연과 실사용이 끊기지 않게 했습니다.
* **Q6. 실제 테스트 중 방언 인식에서 어떤 문제를 발견하고 수정했나요?**
  * **답안:** ① 안드로이드 기본 STT가 충청 사투리 `"맞슈"`를 `"마슈"`로 오인식하자 CLOVA가 부정 표현(`"하지 마슈" = 취소`)으로 오판해 좌석 선택으로 되돌아가는 문제가 있었습니다. 이에 `_hasNegationBeforeMasu()` 가드를 두어 부정어 없는 단독 `"마슈"`만 `"맞슈"`로 보정하도록 해결했습니다. ② 또한 한 사람 예매가 끝난 뒤 다음 손님에게 이전 방언이 남지 않도록 `resetToIdle()`에서 자동 초기화하고, 특징 사투리는 2회·애매 사투리는 3회로 차등 임계치를 적용했습니다.
* **Q7. `KioskViewModel`에 `_disposed` 플래그를 둔 이유는 무엇인가요?**
  * **답안:** 네트워크 요청(`analyzeSpeech`, TAGO 조회)이나 타이머 콜백이 실행되는 도중 화면/ViewModel이 `dispose()`된 뒤 `notifyListeners()`가 호출되면 런타임 오류가 발생합니다. `dispose()`에서 `_disposed = true`로 설정하고 모든 비동기 완료 지점과 `notifyListeners()` 전에 `if (_disposed) return;`으로 차단합니다. (교재 5장·7장·8장의 `mounted`/`_disposed` 원칙과 동일)

## PART 3. 교재 전 범위(1~11장) 정답 키워드 & 마중 코드 기준 매핑표

| 장 | 교재 핵심 정답 키워드 | 마중(Ma-Joong) 실제 코드 기준 적용 및 비교 |
| :---: | :--- | :--- |
| **1장** | • **Hot Reload** (State 유지, `build()`만 재실행) vs **Hot Restart** (State 초기화, `main()`부터 재시작)<br>• `pubspec.yaml`(의존성·assets 명세) vs `pubspec.lock`(설치된 정확 버전)<br>• 프로젝트 폴더 구조(`lib/`, `android/`, `assets/`) | • `pubspec.yaml`에 6개 패키지(`http`, `provider`, `video_player`, `speech_to_text`, `flutter_tts`, `shared_preferences`)와 `assets/videos/` 7종 MP4 등록.<br>• `lib/` 하위를 `models/`, `repositories/`, `services/`, `viewmodels/`, `views/`로 MVVM 계층 분리.<br>• `api_keys.json` 수정이나 `pubspec.yaml` 변경 시 Hot Reload가 아닌 **Stop → Run** 필요. |
| **2장** | • `_private`은 클래스가 아닌 **library(.dart 파일) 단위**<br>• `final`(런타임 1회 할당, 참조 객체 내부 변경 가능) vs `const`(컴파일 타임 상수, 객체 재사용)<br>• `onPressed: fn` (함수 전달) vs `onPressed: fn()` (즉시 호출 오류), 인자 필요 시 `() => fn(arg)`<br>• Model Class, Named Parameter, `get` getter, `=>` | • `lib/models/bus_schedule.dart`의 `BusSchedule` 모델: `final` 필드 + `const` 생성자 + `get formattedDepTime` getter.<br>• `lib/models/dialect_profile.dart`: `static const distinctiveThreshold = 2`, `ambiguousThreshold = 3`, `minDominanceRatio = 0.6` 컴파일 상수.<br>• `lib/views/kiosk_screen.dart`: `onTap: () => vm.startKioskSession()`, `onLongPress: () => vm.resetDialectProfile()` 익명 콜백 전달.<br>• `lib/services/clova_ai_service.dart` 내부의 `_CorrectionHint` 클래스는 같은 파일(library) 안에서만 접근 가능한 private 클래스. |
| **3장** | • **Constraints go down, Sizes go up, Parent sets position**<br>• `Stack` + `Positioned` / `Align` (겹치기)<br>• `Expanded`(남은 공간 채움) vs `Flexible` vs `Spacer`(빈 공간)<br>• `BoxFit.cover`(영역 채움·잘림 가능) vs `contain`(전체 표시)<br>• `BoxDecoration.borderRadius`(배경 모양) vs `ClipRRect`(자식 잘라내기) | • `kiosk_screen.dart`: 전체 화면을 `Stack(fit: StackFit.expand)`으로 구성해 배경 영상(`AvatarVideoPlayer`), 오버레이(`StepOverlayCard`), 우측 상단 배지(`Positioned`), 하단 220px 결제 터치 영역(`Positioned`)을 겹쳐 배치.<br>• `step_overlay_card.dart`: 얼굴을 가리지 않기 위해 `Align(alignment: const Alignment(0.0, 0.28))`로 가슴 위치 고정, `LayoutBuilder`로 화면 너비(`constraints.maxWidth`)를 읽어 `scale = (width / 390).clamp(0.85, 1.4)` 반응형 스케일링 적용.<br>• 시간대 목록은 `Wrap` + 칩(Chip) 스타일 `Container`로 자동 줄바꿈 처리. |
| **4장** | • 선언형 UI: $UI = f(state)$<br>• `StatefulWidget`은 불변, 변하는 값은 `State`가 보관<br>• 생명주기: `initState()` → `build()` → `didUpdateWidget()` → `dispose()`<br>• `Navigator.push<T>` / `pop(result)` 왕복 데이터 전달 | • `avatar_video_player.dart`: `AvatarVideoPlayer`가 `StatefulWidget`을 사용해 `_controller` 상태를 관리. `initState()`에서 초기 영상 로드, `didUpdateWidget()`에서 `oldWidget.pose != widget.pose` 감지 시 `_switchVideo()` 호출, `dispose()`에서 컨트롤러 해제.<br>• **화면 이동 비교:** 마중은 고령층 혼란 방지를 위해 `Navigator.push` 대신 `KioskScreen` 단일 화면에서 `KioskStep` 상태값에 따라 UI를 조건부 렌더링하는 선언형 구조 채택. |
| **5장** | • `Future<T>`, `async`, `await`(앱 전체 멈춤 아님, 현재 함수만 대기)<br>• `jsonDecode()`(String→Map/List) vs `jsonEncode()`(Map→String)<br>• `as Map<String, dynamic>`(타입 캐스팅) vs `import ... as http`(별칭)<br>• `mounted` 검사, `try/catch/finally`, `--dart-define` 보안 | • `clova_ai_service.dart`: `import 'package:http/http.dart' as http;` 사용. `analyzeSpeech()`에서 `jsonEncode(body)`로 `http.post()` 요청 후 `jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>`으로 파싱.<br>• `try/catch`로 통신 실패 시 `_localDialectParser()` 오프라인 백업 실행.<br>• API 키는 `String.fromEnvironment('CLOVA_API_KEY')`로 `--dart-define-from-file=api_keys.json`에서 주입. |
| **6장** | • HTTP `response.statusCode != 200` 검사 필수<br>• `factory Model.fromJson(Map)`으로 타입 안전한 모델 객체 변환<br>• `items.map(...).toList()`, `.timeout()`<br>• 부분 실패 격리 (`errorBuilder`) | • `tago_bus_service.dart`: `http.get().timeout(const Duration(seconds: 5))` 호출 후 `response.statusCode == 200` 검사, JSON 배열을 `BusSchedule` 객체 리스트(`List<BusSchedule>`)로 변환.<br>• `clova_ai_service.dart`: `AiParseResult` 모델로 JSON 응답을 구조화하고, `timeout(const Duration(seconds: 6))` 초과 시 백업 파서로 격리.<br>• `tago_bus_service.dart`의 `_getRealFallbackTimetable()`로 API 장애 시에도 예매 흐름 유지. |
| **7장** | • `ChangeNotifier` + `notifyListeners()`<br>• `ChangeNotifierProvider`(공통 상위 등록, 수명 관리)<br>• `context.watch<T>()`(구독·재빌드) vs `context.read<T>()`(구독 없이 접근) vs `Consumer<T>`<br>• MVVM(View–ViewModel–Repository–Service) 책임 분리, `abstract class` 계약 | • `main.dart`: `ChangeNotifierProvider`로 `KioskViewModel`을 앱 최상위에 등록하고 `TagoBusRepository`, `ClovaAiService`, `DialectProfileRepository`를 생성자 주입.<br>• `kiosk_view_model.dart`: `KioskViewModel extends ChangeNotifier`가 모든 상태를 소유하고 변경 시 `if (!_disposed) notifyListeners()` 호출.<br>• `kiosk_screen.dart`: `final vm = context.watch<KioskViewModel>();`로 상태를 구독해 화면 재빌드.<br>• `bus_repository.dart`: `TagoBusRepository`가 `TagoBusService` 결과를 출발 시각 오름차순 정렬해 ViewModel에 전달. |
| **8장** | • Polling(`Timer.periodic`) vs `Stream`(`async*`/`yield`)<br>• `listen`(`StreamSubscription.cancel()`), `await for`, `StreamBuilder`<br>• `WebSocketChannel`(`stream`, `sink.add`, `ready`, `sink.close`)<br>• 소유자 `dispose()`에서 타이머·구독·연결 정리 | • 마중은 WebSocket 대신 HTTP REST + `Timer`/`Future.delayed` 기반이지만 자원 정리 원칙은 동일.<br>• `kiosk_view_model.dart`: `_silenceTimer`(8초 무응답 / 3초 유예), `_retryListenTimer`(STT 재시작)를 필드로 보관하고 `_cancelAllTimers()` 및 `dispose()`에서 모두 `.cancel()` 처리. 결제 5초 카운트다운과 완료 후 3초 복귀는 `Future.delayed`로 제어.<br>• `dispose()`에서 `_disposed = true`, `_speech.cancel()`, `_tts.stop()`으로 비동기 콜백과 자원을 정리. |
| **9장** | • **Package**(Dart 코드 묶음) vs **Plugin**(OS 기능 연결, Platform Channel)<br>• `speech_to_text`: `initialize()` → `listen(onResult)` → `stop()`/`cancel()`, `onStatus`/`onError`, 늦은 콜백 차단<br>• `image_picker`(`XFile?`), `geolocator`(서비스·권한 분기) | • 마중은 `speech_to_text`(마이크 STT), `flutter_tts`(음성 합성), `video_player`(영상), `shared_preferences`(로컬 저장) **Plugin** 사용.<br>• `kiosk_view_model.dart`: `_ensureSpeechInitialized()`에서 `onStatus`, `onError` 등록, `_listenOnce()`에서 `ko_KR` `dictation` 모드로 수음.<br>• 교재 9장의 `acceptSpeech`/`sessionId` 늦은 콜백 차단 개념을 마중에서는 **`_disposed || _isSpeaking || _isProcessing || !_isListening` 가드 + `_speech.cancel()` + 450ms 대기**로 구현해 TTS 자가 수음을 원천 차단. |
| **10장** | • Firebase BaaS(Auth UID, Firestore 문서, Storage 파일)<br>• `get()`(1회 Future) vs `snapshots()`(실시간 Stream)<br>• 서버 보안 규칙(인증 vs 인가), 복합 색인(`FAILED_PRECONDITION`) | • 마중은 단말기 내부 저장소인 **`DialectProfileRepository`(`shared_preferences`)**를 사용해 1인 세션 방언 학습 프로필을 JSON 문자열로 관리(`loadProfile`, `recordDialectObservation`, `resetProfile`)하며, 예매 종료 시 자동 초기화함.<br>• **확장 비교:** 전국 터미널 간 방언 데이터를 실시간 공유하려면 `DialectProfileRepository`의 구현체만 Firestore(`collection('dialects').doc(terminalId)`)로 교체하면 ViewModel 수정 없이 확장 가능(7장 Repository 패턴의 장점). |
| **11장** | • Firebase AI Logic + App Check(키 보호) vs 직접 API 호출<br>• 근거 포함 프롬프트(근거 변경 시 AI 답 폐기)<br>• 멀티모달(`InlineDataPart`, base64)<br>• 구조화된 출력(`responseSchema`)<br>• Function Calling 6단계(`FunctionDeclaration`, `functionCalls`, `_runTool`, `FunctionResponse`) | • **호출 방식:** 마중은 `ClovaAiService`에서 `--dart-define-from-file`로 직접 `http.post()` 호출(배포 시 중계 서버나 Firebase AI Logic 전환 권장).<br>• **근거 주입(Grounding):** `_buildStepGroundingContext()`로 오늘 날짜·요일, 실제 배차 시간표(`availableTimes`), 좌석 위치 속성, 확인 대상 요약(`currentTargetSummary`)과 세션 방언 특화 규칙을 프롬프트에 동적으로 주입해 막차(`LAST`)·자유 발화를 해석.<br>• **구조화 출력:** `{"understood", "affirmative", "value", "region", ...}` 고정 JSON만 반환하도록 프롬프트 제어.<br>• **3자 중개 비교:** Function Calling(AI 2회 왕복) 대신 AI 1회 호출로 JSON만 받고 배차 조회·TTS 문장 조합은 앱이 직접 수행해 지연·비용·오발권 방지. |