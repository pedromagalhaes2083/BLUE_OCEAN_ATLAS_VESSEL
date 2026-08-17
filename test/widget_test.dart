import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:atlas_vessel/core/services/posicao_storage_service.dart';
import 'package:atlas_vessel/features/dashboard/presentation/dashboard_screen.dart';

void main() {
  // Hive.initFlutter() depende de path_provider (platform channel), que não
  // existe em testes de widget puros — inicializamos com um diretório
  // temporário via Hive.init() em vez disso.
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('atlas_vessel_test');
    Hive.init(dir.path);
    if (!Hive.isBoxOpen(HiveBoxes.posicoes)) {
      await Hive.openBox(HiveBoxes.posicoes);
    }
    if (!Hive.isBoxOpen(HiveBoxes.config)) {
      await Hive.openBox(HiveBoxes.config);
    }
  });

  testWidgets('DashboardScreen exibe a app bar e os controles principais',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: DashboardScreen()));
    await tester.pump();

    expect(find.text('Atlas Vessel'), findsOneWidget);
    expect(find.byIcon(Icons.history), findsOneWidget);
    expect(find.text('Marcar posição'), findsOneWidget);
  });
}
