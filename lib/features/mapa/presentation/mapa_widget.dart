import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../../../../core/services/location_tracking_service.dart';
import '../../../../../../core/services/mbtiles_service.dart';
import '../../../../../../core/services/posicao_storage_service.dart';
import '../../../../../../core/services/street_map_cache_service.dart';
import 'package:atlas_vessel/features/mapa/domain/models/posicao_marcada.dart';
import 'package:atlas_vessel/features/mapa/widgets/download_regiao_dialog.dart';
import 'package:atlas_vessel/features/mapa/widgets/mbtiles_tile_provider.dart';
import 'package:atlas_vessel/features/mapa/widgets/street_map_tile_provider.dart';

const _bundledAsset = 'assets/cartas/OUTPUT_FILE.mbtiles';

/// As duas camadas de mapa disponíveis: a carta náutica offline (bundled) e
/// o mapa de ruas (OpenStreetMap, com cache próprio pra uso offline depois
/// de baixado — ver [StreetMapCacheService]).
enum CamadaMapa { carta, ruas }

/// Mapa offline (MBTiles) com posição GPS ao vivo e marcação de posições
/// — automática (rastreamento em background) e manual (botão na tela).
///
/// Versão lite: sem GeoTIFF, sem file picker, sem pontos de rota/
/// recomendação. Autocontido — pode ser embutido em qualquer tela.
class MapaWidget extends StatefulWidget {
  const MapaWidget({super.key});

  @override
  State<MapaWidget> createState() => MapaWidgetState();
}

class MapaWidgetState extends State<MapaWidget> {
  final MbtilesService _mbtiles = MbtilesService();
  final StreetMapCacheService _streetCache = StreetMapCacheService();
  final MapController _mapController = MapController();
  final PosicaoStorageService _storage = PosicaoStorageService();
  final LocationTrackingService _tracking = LocationTrackingService();

  CamadaMapa _camada = CamadaMapa.carta;

  bool _loading = false;
  String? _error;

  double _minZoom = 0;
  double _maxZoom = 18;
  LatLngBounds? _chartBounds;
  LatLng _center = const LatLng(-15.0, -50.0);
  double _zoom = 4;

  LatLng? _gpsPosition;
  List<PosicaoMarcada> _posicoes = [];
  bool _marcando = false;

  /// true enquanto o usuário está escolhendo onde marcar uma posição —
  /// pode tocar em qualquer ponto do mapa para mover o pino de pré-visualização
  /// antes de confirmar.
  bool _modoMarcacao = false;
  LatLng? _previewPosicao;

  /// Mostra/esconde a linha do trajeto percorrido (estilo Waze/Google Maps).
  bool _mostrarTrajeto = true;

  /// Posições do rastreamento automático, em ordem cronológica (mais antiga
  /// primeiro) — é o que forma o trajeto percorrido. Pontos marcados
  /// manualmente ficam de fora: são referências pontuais, não o caminho.
  List<LatLng> get _trajeto => _posicoes
      .where((p) => p.automatica)
      .toList()
      .reversed
      .map((p) => LatLng(p.latitude, p.longitude))
      .toList();

  @override
  void initState() {
    super.initState();
    _loadGpsPosition();
    _loadBundledChart();
    _carregarPosicoes();
  }

  @override
  void dispose() {
    _mbtiles.close();
    super.dispose();
  }

  // ── Carta bundled ──────────────────────────────────────────────────────

  Future<void> _loadBundledChart() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _mbtiles.openFromAsset(_bundledAsset);
      final meta = await _mbtiles.getMetadata();
      _applyMetadata(meta);
      if (!mounted) return;
      setState(() => _loading = false);
      WidgetsBinding.instance.addPostFrameCallback((_) => _preencherComCarta());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Erro ao carregar carta: $e';
        _loading = false;
      });
    }
  }

  void _applyMetadata(Map<String, String> meta) {
    _chartBounds = null;
    final boundsRaw = meta['bounds'];
    if (boundsRaw != null) {
      final b = boundsRaw.split(',').map(double.parse).toList();
      if (b.length == 4) {
        // bounds no formato MBTiles: west,south,east,north
        _chartBounds = LatLngBounds(LatLng(b[1], b[0]), LatLng(b[3], b[2]));
      }
    }

    if (meta.containsKey('center')) {
      final parts = meta['center']!.split(',').map(double.parse).toList();
      if (parts.length >= 2) {
        _center = LatLng(parts[1], parts[0]);
        if (parts.length >= 3) _zoom = parts[2];
      }
    } else if (_chartBounds != null) {
      _center = _chartBounds!.simpleCenter;
    }

    _minZoom = double.tryParse(meta['minzoom'] ?? '') ?? 0;
    _maxZoom = double.tryParse(meta['maxzoom'] ?? '') ?? 18;
    _zoom = _zoom.clamp(_minZoom, _maxZoom);
  }

  /// Ajusta a câmera para a carta preencher a altura visível do mapa,
  /// centralizando no GPS quando disponível.
  void _preencherComCarta() {
    if (_chartBounds == null) {
      _mapController.move(_center, _zoom);
      return;
    }

    final bounds = _chartBounds!;
    final camera = _mapController.camera;
    final longitudeCentro = bounds.center.longitude;

    final pontoNorte =
        camera.project(LatLng(bounds.north, longitudeCentro), camera.zoom);
    final pontoSul =
        camera.project(LatLng(bounds.south, longitudeCentro), camera.zoom);
    final alturaCartaPx = (pontoSul.y - pontoNorte.y).abs();
    final alturaMapaPx = camera.nonRotatedSize.y;

    if (alturaCartaPx <= 0 || alturaMapaPx <= 0) {
      _mapController.move(_center, _zoom);
      return;
    }

    final escala = alturaMapaPx / alturaCartaPx;
    final zoomAjustado =
        (camera.getScaleZoom(escala) + 2).clamp(_minZoom, _maxZoom);

    _mapController.move(_gpsPosition ?? bounds.center, zoomAjustado);
    if (zoomAjustado > _minZoom) {
      setState(() => _minZoom = zoomAjustado);
    }
  }

  void _recentralizarNoGps(LatLng pos) {
    if (_loading) return;
    _mapController.move(pos, _mapController.camera.zoom);
  }

  // ── GPS ────────────────────────────────────────────────────────────────

  Future<void> _loadGpsPosition() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        final novo = await Geolocator.requestPermission();
        if (novo == LocationPermission.denied ||
            novo == LocationPermission.deniedForever) {
          return;
        }
      } else if (permission == LocationPermission.deniedForever) {
        return;
      }

      final last = await Geolocator.getLastKnownPosition();
      if (last != null && mounted) {
        final pos = LatLng(last.latitude, last.longitude);
        setState(() => _gpsPosition = pos);
        _recentralizarNoGps(pos);
      }

      final fresh = await Geolocator.getCurrentPosition(
        locationSettings:
            const LocationSettings(accuracy: LocationAccuracy.high),
      ).timeout(const Duration(seconds: 30));
      if (mounted) {
        final pos = LatLng(fresh.latitude, fresh.longitude);
        setState(() => _gpsPosition = pos);
        _recentralizarNoGps(pos);
      }
    } catch (_) {
      // Sem permissão/GPS indisponível — mapa segue funcionando sem marcador.
    }
  }

  void _centerOnGps() {
    if (_gpsPosition != null) {
      _mapController.move(_gpsPosition!, _mapController.camera.zoom);
    }
  }

  // ── Posições marcadas (Hive) ─────────────────────────────────────────────

  void _carregarPosicoes() {
    setState(() => _posicoes = _storage.listarTodas());
  }

  /// Recarrega os marcadores a partir do Hive — usado ao voltar da tela de
  /// histórico, já que a remoção de posições acontece por lá.
  void recarregarPosicoes() => _carregarPosicoes();

  /// Camada da carta náutica (mbtiles) já configurada, reaproveitando a
  /// mesma instância de [MbtilesService] usada pelo mapa principal — para
  /// telas que precisam exibir a carta sem duplicar a lógica de leitura do
  /// mbtiles (ex.: [GeoPhotoOverlayScreen]).
  TileLayer get mbtilesLayer => TileLayer(tileProvider: MbtilesTileProvider(_mbtiles));

  /// Centro e zoom atuais do mapa principal, para telas que abrem a partir
  /// dele e devem começar na mesma área visível.
  LatLng get centerAtual => _mapController.camera.center;
  double get zoomAtual => _mapController.camera.zoom;

  /// Centraliza o mapa numa posição escolhida na tela de histórico e mostra
  /// os detalhes dela.
  void irParaPosicao(PosicaoMarcada p) {
    final pos = LatLng(p.latitude, p.longitude);
    _mapController.move(pos, _mapController.camera.zoom);
    _mostrarInfoPosicao(p);
  }

  /// Entra no modo de marcação: mostra um pino de pré-visualização (a
  /// partir da posição GPS atual, se houver) que o usuário pode arrastar
  /// tocando em outro ponto do mapa antes de confirmar — assim dá pra
  /// checar exatamente onde a posição vai ser marcada, em vez de gravar a
  /// posição atual às cegas.
  void _iniciarMarcacao() {
    setState(() {
      _modoMarcacao = true;
      _previewPosicao = _gpsPosition ?? _mapController.camera.center;
    });
  }

  void _cancelarMarcacao() {
    setState(() {
      _modoMarcacao = false;
      _previewPosicao = null;
    });
  }

  void _aoTocarNoMapa(LatLng ponto) {
    if (!_modoMarcacao) return;
    setState(() => _previewPosicao = ponto);
  }

  Future<void> _confirmarMarcacao() async {
    final ponto = _previewPosicao;
    if (ponto == null) return;
    setState(() => _marcando = true);
    try {
      final agora = DateTime.now();
      final novaPosicao = PosicaoMarcada(
        id: agora.microsecondsSinceEpoch.toString(),
        latitude: ponto.latitude,
        longitude: ponto.longitude,
        dataHora: agora,
        automatica: false,
      );
      await _storage.salvar(novaPosicao);

      if (!mounted) return;
      setState(() {
        _posicoes = _storage.listarTodas();
        _modoMarcacao = false;
        _previewPosicao = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                'Posição marcada: ${_formatCoord(ponto.latitude, ponto.longitude)}')),
      );
    } finally {
      if (mounted) setState(() => _marcando = false);
    }
  }

  Future<void> _removerPosicao(PosicaoMarcada p) async {
    await _storage.remover(p.id);
    if (!mounted) return;
    setState(() => _posicoes = _storage.listarTodas());
  }

  void _mostrarInfoPosicao(PosicaoMarcada p) {
    double? distanciaNm;
    final gps = _gpsPosition;
    if (gps != null) {
      final distanciaM = Geolocator.distanceBetween(
        gps.latitude,
        gps.longitude,
        p.latitude,
        p.longitude,
      );
      distanciaNm = distanciaM / 1852.0; // metros → milhas náuticas
    }

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.push_pin,
                color: p.automatica ? Colors.red : Colors.green),
            const SizedBox(width: 8),
            Text(p.automatica ? 'Posição automática' : 'Posição marcada'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _linhaInfo(Icons.explore_outlined, 'Coordenadas',
                _formatCoord(p.latitude, p.longitude)),
            const SizedBox(height: 10),
            _linhaInfo(
                Icons.event_outlined, 'Data/hora', _formatDataHora(p.dataHora)),
            if (distanciaNm != null) ...[
              const SizedBox(height: 10),
              _linhaInfo(Icons.social_distance_outlined, 'Distância',
                  '${distanciaNm.toStringAsFixed(1)} mn'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _removerPosicao(p);
            },
            child: const Text('Remover', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Widget _linhaInfo(IconData icon, String label, String valor) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.grey[600]),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(color: Colors.grey[600], fontSize: 13)),
        const Spacer(),
        Text(valor,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
      ],
    );
  }

  static String _formatCoord(double lat, double lon) {
    String dms(double v, bool isLat) {
      final dir = isLat ? (v >= 0 ? 'N' : 'S') : (v >= 0 ? 'E' : 'W');
      final abs = v.abs();
      final deg = abs.floor();
      final min = ((abs - deg) * 60);
      return '$deg°${min.toStringAsFixed(1)}\'$dir';
    }

    return '${dms(lat, true)}, ${dms(lon, false)}';
  }

  static String _formatDataHora(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$d/$mo/${dt.year}  $h:$mi';
  }

  // ── Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        children: [
          Positioned.fill(child: _buildBody()),
          _buildTopBar(),
          if (_gpsPosition != null && !_modoMarcacao) _buildGpsButton(),
          if (_modoMarcacao) _buildConfirmarMarcacaoBar() else _buildMarcarButton(),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    final ativo = _tracking.isTracking;
    return Positioned(
      top: 8,
      left: 8,
      right: 8,
      child: Material(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Icon(
                ativo ? Icons.location_on : Icons.location_off,
                color: ativo ? Colors.greenAccent : Colors.white54,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  ativo
                      ? 'Rastreamento ativo (a cada ${_tracking.intervaloMinutos} min)'
                      : 'Rastreamento desativado',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
              if (_loading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                ),
              if (_trajeto.length >= 2)
                IconButton(
                  icon: Icon(
                    _mostrarTrajeto ? Icons.route : Icons.route_outlined,
                    color: _mostrarTrajeto ? Colors.blueAccent : Colors.white54,
                    size: 20,
                  ),
                  tooltip: _mostrarTrajeto
                      ? 'Esconder trajeto percorrido'
                      : 'Mostrar trajeto percorrido',
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      setState(() => _mostrarTrajeto = !_mostrarTrajeto),
                ),
              if (_camada == CamadaMapa.ruas)
                IconButton(
                  icon: const Icon(Icons.download,
                      color: Colors.white70, size: 20),
                  tooltip: 'Baixar região para uso offline',
                  visualDensity: VisualDensity.compact,
                  onPressed: _abrirDownloadRegiao,
                ),
              IconButton(
                icon: Icon(
                  _camada == CamadaMapa.carta ? Icons.map : Icons.explore,
                  color: Colors.white70,
                  size: 20,
                ),
                tooltip: _camada == CamadaMapa.carta
                    ? 'Ver mapa de ruas'
                    : 'Ver carta náutica',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() {
                  _camada = _camada == CamadaMapa.carta
                      ? CamadaMapa.ruas
                      : CamadaMapa.carta;
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _abrirDownloadRegiao() {
    final camera = _mapController.camera;
    showDialog(
      context: context,
      builder: (_) => DownloadRegiaoDialog(
        bounds: camera.visibleBounds,
        zoomAtual: camera.zoom.round(),
      ),
    );
  }

  Widget _buildGpsButton() {
    return Positioned(
      right: 12,
      bottom: 78,
      child: FloatingActionButton.small(
        heroTag: 'gps_btn',
        onPressed: _centerOnGps,
        child: const Icon(Icons.navigation),
      ),
    );
  }

  Widget _buildMarcarButton() {
    return Positioned(
      right: 12,
      bottom: 12,
      child: FloatingActionButton.extended(
        heroTag: 'marcar_btn',
        onPressed: _iniciarMarcacao,
        icon: const Icon(Icons.add_location_alt),
        label: const Text('Marcar posição'),
      ),
    );
  }

  /// Barra de confirmação exibida no modo de marcação — mostra as
  /// coordenadas do pino de pré-visualização e deixa confirmar ou cancelar.
  /// Tocar em outro ponto do mapa move o pino antes de confirmar.
  Widget _buildConfirmarMarcacaoBar() {
    final p = _previewPosicao;
    return Positioned(
      left: 12,
      right: 12,
      bottom: 12,
      child: Material(
        color: Colors.black.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p != null
                    ? _formatCoord(p.latitude, p.longitude)
                    : 'Toque no mapa para escolher o local',
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              const Text(
                'Toque em outro ponto do mapa para ajustar o local',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _marcando ? null : _cancelarMarcacao,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                      ),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed:
                          (_marcando || p == null) ? null : _confirmarMarcacao,
                      icon: _marcando
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.check),
                      label: const Text('Confirmar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && !_mbtiles.isOpen) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Carregando carta náutica...'),
          ],
        ),
      );
    }

    if (_error != null && !_mbtiles.isOpen) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(_error!,
                  style: const TextStyle(color: Colors.red),
                  textAlign: TextAlign.center),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _loadBundledChart,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
      );
    }

    return _buildFlutterMap();
  }

  Widget _buildFlutterMap() {
    final naCarta = _camada == CamadaMapa.carta;
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _center,
        initialZoom: _zoom,
        // A carta náutica tem limites próprios (definidos no .mbtiles); o
        // mapa de ruas cobre o mundo todo, sem essas restrições.
        minZoom: naCarta ? _minZoom : 1,
        maxZoom: naCarta ? _maxZoom : 19,
        backgroundColor: const Color(0xFF1B3A5C),
        cameraConstraint: naCarta && _chartBounds != null
            ? CameraConstraint.contain(bounds: _chartBounds!)
            : const CameraConstraint.unconstrained(),
        onTap: (_, ponto) => _aoTocarNoMapa(ponto),
      ),
      children: [
        if (naCarta)
          TileLayer(tileProvider: MbtilesTileProvider(_mbtiles))
        else
          TileLayer(tileProvider: StreetMapTileProvider(_streetCache)),

        // Trajeto percorrido (estilo Waze/Google Maps) — liga as posições do
        // rastreamento automático em ordem cronológica. Fica abaixo dos
        // marcadores para eles ficarem por cima da linha.
        if (_mostrarTrajeto && _trajeto.length >= 2)
          PolylineLayer(
            polylines: [
              Polyline(
                points: _trajeto,
                color: Colors.blueAccent.withValues(alpha: 0.75),
                strokeWidth: 3,
              ),
            ],
          ),

        // Posições marcadas — ícone diferente pra automática vs manual
        if (_posicoes.isNotEmpty)
          MarkerLayer(
            markers: _posicoes
                .map((p) => Marker(
                      point: LatLng(p.latitude, p.longitude),
                      width: 30,
                      height: 30,
                      alignment: Alignment.topCenter,
                      child: GestureDetector(
                        onTap: () => _mostrarInfoPosicao(p),
                        child: Icon(
                          Icons.push_pin,
                          color: p.automatica ? Colors.red : Colors.green,
                          size: 26,
                        ),
                      ),
                    ))
                .toList(),
          ),

        // Posição GPS ao vivo
        if (_gpsPosition != null)
          MarkerLayer(
            markers: [
              Marker(
                point: _gpsPosition!,
                width: 40,
                height: 40,
                child:
                    const Icon(Icons.navigation, color: Colors.blue, size: 36),
              ),
            ],
          ),

        // Pino de pré-visualização do modo de marcação
        if (_modoMarcacao && _previewPosicao != null)
          MarkerLayer(
            markers: [
              Marker(
                point: _previewPosicao!,
                width: 36,
                height: 36,
                alignment: Alignment.topCenter,
                child: const Icon(Icons.location_on,
                    color: Colors.orangeAccent, size: 36),
              ),
            ],
          ),
      ],
    );
  }
}
