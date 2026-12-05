// [역할] Flutter Material 위젯, Provider 상태관리 패키지, 앱의 Repository·Service·ViewModel·View 불러오기
// [이론] (2장: Flutter SDK / 외부 package / 로컬 library import), (7장: Provider 기본 사용 1단계 — provider import)
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'repositories/bus_repository.dart';
import 'repositories/dialect_profile_repository.dart';
import 'services/clova_ai_service.dart';
import 'services/tago_bus_service.dart';
import 'viewmodels/kiosk_view_model.dart';
import 'views/kiosk_screen.dart';

// ==================== [구간 시작: 앱 진입점 및 의존성 주입·Provider 등록 (main)] ====================
// [역할] ① 플러그인 바인딩 사전 초기화 ② Service/Repository 객체 조립 ③ 최상위에 ChangeNotifierProvider로 KioskViewModel을 등록해 앱 전체에 공유
// [이론] (2장: main() 앱 시작 함수, runApp() 루트 위젯 실행),
//       (7장: Provider 기본 사용 3단계 — ChangeNotifierProvider를 공통 상위에 두어 하위 위젯이 같은 KioskViewModel 공유 및 종료 시 dispose 자동 관리, MVVM 의존성 주입 DI),
//       (10장: WidgetsFlutterBinding.ensureInitialized() — runApp 전 플러그인 사용 준비)
void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // [역할] MVVM 데이터·통신 계층 객체 생성 (TagoBusService를 TagoBusRepository에 주입)
  final busRepository = TagoBusRepository(service: TagoBusService());
  final clovaAiService = ClovaAiService();
  final dialectRepository = DialectProfileRepository();

  runApp(
    ChangeNotifierProvider<KioskViewModel>(
      // [이론] (2장: 익명 화살표 함수 콜백), (7장: create — KioskViewModel 1회 생성 및 의존성 주입)
      create: (context) => KioskViewModel(
        busRepository: busRepository,
        aiService: clovaAiService,
        dialectRepository: dialectRepository,
      ),
      child: const MajungKioskApp(),
    ),
  );
}
// ==================== [구간 끝: main] ====================

// ==================== [구간 시작: 루트 앱 설정 위젯 (MajungKioskApp)] ====================
// [역할] 앱 제목, DEBUG 배너 숨김, Material 3 테마 색상, 시작 화면(KioskScreen)을 설정해 반환
// [이론] (2장: StatelessWidget, const 생성자 + super.key, @override build(BuildContext context), Named Parameters),
//       (3장: MaterialApp 설정 위젯, debugShowCheckedModeBanner: false),
//       (4장: 내부 가변 상태가 없는 고정 앱 설정은 StatelessWidget으로 구성)
class MajungKioskApp extends StatelessWidget {
  const MajungKioskApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '마중 AI 버스매표 키오스크',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF16A34A)),
        useMaterial3: true,
      ),
      home: const KioskScreen(),
    );
  }
}
// ==================== [구간 끝: MajungKioskApp] ====================