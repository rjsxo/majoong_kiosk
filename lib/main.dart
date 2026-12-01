import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'repositories/bus_repository.dart';
import 'repositories/dialect_profile_repository.dart';
import 'services/clova_ai_service.dart';
import 'services/tago_bus_service.dart';
import 'viewmodels/kiosk_view_model.dart';
import 'views/kiosk_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final busRepository = TagoBusRepository(service: TagoBusService());
  final clovaAiService = ClovaAiService();
  final dialectRepository = DialectProfileRepository();

  runApp(
    ChangeNotifierProvider<KioskViewModel>(
      create: (context) => KioskViewModel(
        busRepository: busRepository,
        aiService: clovaAiService,
        dialectRepository: dialectRepository,
      ),
      child: const MajungKioskApp(),
    ),
  );
}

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