import 'package:flutter/material.dart';
import 'package:atlas_vessel/core/services/location_tracking_service.dart';
import 'package:atlas_vessel/features/historico/presentation/historico_screen.dart';
import 'package:atlas_vessel/features/mapa/domain/models/posicao_marcada.dart';
import 'package:atlas_vessel/features/mapa/geo_photo_overlay_screen.dart';
import 'package:atlas_vessel/features/mapa/presentation/mapa_widget.dart';

/// Tela única do app: mapa offline em tela cheia, com controle simples de
/// ligar/desligar o rastreamento automático de posição.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final LocationTrackingService _tracking = LocationTrackingService();
  final GlobalKey<MapaWidgetState> _mapaKey = GlobalKey<MapaWidgetState>();

  @override
  void initState() {
    super.initState();
    // Rastreamento automático começa junto com o app.
    if (!_tracking.isTracking) {
      _tracking.iniciarRastreamento(intervaloMinutos: intervaloMinimoMinutos);
    }
  }

  Future<void> _alternarRastreamento() async {
    if (_tracking.isTracking) {
      await _tracking.pararRastreamento();
    } else {
      await _tracking.iniciarRastreamento(
          intervaloMinutos: intervaloMinimoMinutos);
    }
    setState(() {});
  }

  Future<void> _abrirHistorico() async {
    final selecionada = await Navigator.push<PosicaoMarcada>(
      context,
      MaterialPageRoute(builder: (_) => const HistoricoScreen()),
    );
    final mapa = _mapaKey.currentState;
    if (mapa == null) return;
    mapa.recarregarPosicoes();
    if (selecionada != null) mapa.irParaPosicao(selecionada);
  }

  void _abrirSobreporFoto() {
    final mapa = _mapaKey.currentState;
    if (mapa == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GeoPhotoOverlayScreen(
          mbtilesLayer: mapa.mbtilesLayer,
          initialCenter: mapa.centerAtual,
          initialZoom: mapa.zoomAtual,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Atlas Vessel'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.add_photo_alternate_outlined),
            tooltip: 'Sobrepor foto na carta',
            onPressed: _abrirSobreporFoto,
          ),
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Histórico de posições',
            onPressed: _abrirHistorico,
          ),
          IconButton(
            icon: Icon(
              _tracking.isTracking ? Icons.location_on : Icons.location_off,
              color: _tracking.isTracking ? Colors.greenAccent : null,
            ),
            tooltip: _tracking.isTracking
                ? 'Desativar rastreamento automático'
                : 'Ativar rastreamento automático',
            onPressed: _alternarRastreamento,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(8.0),
        child: MapaWidget(key: _mapaKey),
      ),
    );
  }
}
