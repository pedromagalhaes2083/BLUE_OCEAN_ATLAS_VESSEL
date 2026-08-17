import 'package:flutter/material.dart';
import 'core/services/ativacao_service.dart';
import 'core/services/posicao_storage_service.dart';
import 'package:atlas_vessel/features/ativacao/presentation/ativacao_screen.dart';
import 'package:atlas_vessel/features/dashboard/presentation/dashboard_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Só Hive — sem SQLite de app (o SQLite do MbtilesService é interno ao
  // arquivo .mbtiles e não passa por aqui).
  await abrirBoxesHive();

  runApp(const AtlasBlueOceanLiteApp());
}

class AtlasBlueOceanLiteApp extends StatefulWidget {
  const AtlasBlueOceanLiteApp({super.key});

  @override
  State<AtlasBlueOceanLiteApp> createState() => _AtlasBlueOceanLiteAppState();
}

class _AtlasBlueOceanLiteAppState extends State<AtlasBlueOceanLiteApp> {
  final AtivacaoService _ativacao = AtivacaoService();

  void _aoAtivar() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Atlas Vessel',
      theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true),
      debugShowCheckedModeBanner: false,
      home: _ativacao.ativado
          ? const DashboardScreen()
          : AtivacaoScreen(onAtivado: _aoAtivar),
    );
  }
}
