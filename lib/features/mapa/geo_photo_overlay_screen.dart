import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import 'package:gal/gal.dart';

import 'geo_png_helper.dart';

/// Tela do Atlas Vessel para:
/// 1) selecionar uma foto da galeria do aparelho,
/// 2) sobrepô-la sobre a carta náutica (mbtiles), ajustando posição/tamanho
///    arrastando na tela OU digitando diretamente a latitude/longitude dos
///    cantos sudoeste (SW) e nordeste (NE) — as duas formas ficam
///    sincronizadas, para permitir o ajuste fino que georreferencia a foto
///    com precisão sobre a carta,
/// 3) salvar o resultado como um PNG com os bounds geográficos
///    embutidos no próprio arquivo (metadado "geo_bounds"), numa pasta
///    específica do app na galeria do aparelho,
/// 4) compartilhar esse PNG (inclusive via WhatsApp) pela folha de
///    compartilhamento nativa.
///
/// IMPORTANTE — como integrar no seu projeto:
/// - Substitua `widget.mbtilesLayer` pela TileLayer que seu app já usa
///   para ler o arquivo .mbtiles (o mesmo widget que você já tem hoje
///   dentro do FlutterMap principal do Atlas Vessel).
/// - Na versão do flutter_map usada neste projeto (7.0.2), `pointToLatLng`
///   fica em `MapCamera`, não em `MapController` — por isso o acesso é via
///   `_mapController.camera.pointToLatLng(...)`.
///
/// Uso:
/// ```dart
/// Navigator.of(context).push(MaterialPageRoute(
///   builder: (_) => GeoPhotoOverlayScreen(
///     mbtilesLayer: minhaTileLayerDoMbtiles, // TileLayer já existente
///     initialCenter: LatLng(-2.9500, -40.8500),
///     initialZoom: 12,
///   ),
/// ));
/// ```
class GeoPhotoOverlayScreen extends StatefulWidget {
  const GeoPhotoOverlayScreen({
    super.key,
    required this.mbtilesLayer,
    required this.initialCenter,
    required this.initialZoom,
    this.albumName = 'Atlas Vessel',
  });

  /// Camada TileLayer já configurada para ler o arquivo .mbtiles do app.
  final TileLayer mbtilesLayer;
  final LatLng initialCenter;
  final double initialZoom;

  /// Nome do álbum/pasta onde o PNG final será salvo na galeria do
  /// aparelho.
  final String albumName;

  @override
  State<GeoPhotoOverlayScreen> createState() => _GeoPhotoOverlayScreenState();
}

class _GeoPhotoOverlayScreenState extends State<GeoPhotoOverlayScreen> {
  final MapController _mapController = MapController();

  File? _pickedImage;
  Uint8List? _pickedImageBytes;

  // Retângulo do overlay em coordenadas de tela (pixels), relativo ao
  // Stack que contém o FlutterMap.
  Offset _topLeft = const Offset(60, 160);
  double _overlayWidth = 250;
  double _overlayHeight = 250;

  double _opacity = 0.75;
  bool _busy = false;
  String? _savedFilePath;

  // Campos de latitude/longitude dos cantos SW e NE, editáveis pelo
  // usuário para georreferenciar a foto com precisão — ficam sincronizados
  // com o retângulo arrastável: arrastar/redimensionar atualiza os campos,
  // e editar os campos reposiciona o retângulo sobre o mapa.
  final _swLatCtrl = TextEditingController();
  final _swLngCtrl = TextEditingController();
  final _neLatCtrl = TextEditingController();
  final _neLngCtrl = TextEditingController();

  static const double _minOverlaySize = 60;

  @override
  void dispose() {
    _swLatCtrl.dispose();
    _swLngCtrl.dispose();
    _neLatCtrl.dispose();
    _neLngCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImageFromGallery() async {
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 100,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    setState(() {
      _pickedImage = File(file.path);
      _pickedImageBytes = bytes;
      _savedFilePath = null;
      // Reseta a posição do overlay ao trocar de foto.
      _topLeft = const Offset(60, 160);
      _overlayWidth = 250;
      _overlayHeight = 250;
    });
    _updateFieldsFromRect();
  }

  void _removeImage() {
    setState(() {
      _pickedImage = null;
      _pickedImageBytes = null;
      _savedFilePath = null;
    });
  }

  GeoBounds _boundsFromRect() {
    final topLeftPoint = math.Point<num>(_topLeft.dx, _topLeft.dy);
    final bottomRightPoint = math.Point<num>(
      _topLeft.dx + _overlayWidth,
      _topLeft.dy + _overlayHeight,
    );

    // Converte pontos de tela (relativos ao FlutterMap) para coordenadas
    // geográficas, considerando o zoom/centro atuais do mapa.
    final LatLng cornerA = _mapController.camera.pointToLatLng(topLeftPoint);
    final LatLng cornerB = _mapController.camera.pointToLatLng(bottomRightPoint);

    return GeoBounds(
      swLat: math.min(cornerA.latitude, cornerB.latitude),
      swLng: math.min(cornerA.longitude, cornerB.longitude),
      neLat: math.max(cornerA.latitude, cornerB.latitude),
      neLng: math.max(cornerA.longitude, cornerB.longitude),
    );
  }

  /// Preenche os campos de SW/NE a partir da posição atual do retângulo
  /// arrastável — chamado após escolher a foto ou arrastar/redimensionar.
  void _updateFieldsFromRect() {
    if (_pickedImage == null) return;
    final bounds = _boundsFromRect();
    _swLatCtrl.text = bounds.swLat.toStringAsFixed(6);
    _swLngCtrl.text = bounds.swLng.toStringAsFixed(6);
    _neLatCtrl.text = bounds.neLat.toStringAsFixed(6);
    _neLngCtrl.text = bounds.neLng.toStringAsFixed(6);
  }

  /// Lê os bounds atualmente digitados nos campos SW/NE, normalizando a
  /// ordem (menor valor sempre no SW) caso o usuário troque os cantos.
  /// Retorna `null` enquanto algum campo estiver vazio ou inválido.
  GeoBounds? _boundsFromFields() {
    final swLat = double.tryParse(_swLatCtrl.text.trim());
    final swLng = double.tryParse(_swLngCtrl.text.trim());
    final neLat = double.tryParse(_neLatCtrl.text.trim());
    final neLng = double.tryParse(_neLngCtrl.text.trim());
    if (swLat == null || swLng == null || neLat == null || neLng == null) {
      return null;
    }
    return GeoBounds(
      swLat: math.min(swLat, neLat),
      swLng: math.min(swLng, neLng),
      neLat: math.max(swLat, neLat),
      neLng: math.max(swLng, neLng),
    );
  }

  /// Reposiciona o retângulo arrastável sobre o mapa a partir dos bounds
  /// digitados pelo usuário nos campos SW/NE.
  void _updateRectFromFields() {
    final bounds = _boundsFromFields();
    if (bounds == null) return;

    final topLeftScreen = _mapController.camera
        .latLngToScreenPoint(LatLng(bounds.neLat, bounds.swLng));
    final bottomRightScreen = _mapController.camera
        .latLngToScreenPoint(LatLng(bounds.swLat, bounds.neLng));

    final width = (bottomRightScreen.x - topLeftScreen.x)
        .abs()
        .clamp(_minOverlaySize, 4000)
        .toDouble();
    final height = (bottomRightScreen.y - topLeftScreen.y)
        .abs()
        .clamp(_minOverlaySize, 4000)
        .toDouble();

    setState(() {
      _topLeft = Offset(topLeftScreen.x, topLeftScreen.y);
      _overlayWidth = width;
      _overlayHeight = height;
    });
  }

  Future<void> _saveGeoPng() async {
    if (_pickedImageBytes == null) return;

    final bounds = _boundsFromFields();
    if (bounds == null) {
      _showError('Preencha as coordenadas dos cantos SW e NE antes de salvar.');
      return;
    }

    setState(() => _busy = true);
    try {
      final pngBytes = GeoPngHelper.writeBoundsToBytes(
        sourceBytes: _pickedImageBytes!,
        bounds: bounds,
      );

      final fileName = 'carta_${DateTime.now().millisecondsSinceEpoch}.png';

      // 1) Salva na galeria do aparelho, em álbum próprio do app.
      //    O pacote `gal` cuida das permissões de galeria em Android e iOS.
      await Gal.putImageBytes(
        pngBytes,
        album: widget.albumName,
        name: fileName,
      );

      // 2) Mantém também uma cópia na pasta de documentos do app: é esse
      //    caminho de arquivo real que usamos depois para compartilhar
      //    (Share.shareXFiles precisa de um File, não apenas dos bytes).
      final docsDir = await getApplicationDocumentsDirectory();
      final atlasDir = Directory(p.join(docsDir.path, 'AtlasVesselCharts'));
      if (!await atlasDir.exists()) {
        await atlasDir.create(recursive: true);
      }
      final outFile = File(p.join(atlasDir.path, fileName));
      await outFile.writeAsBytes(pngBytes);

      setState(() => _savedFilePath = outFile.path);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PNG salvo em "${widget.albumName}".')),
        );
      }
    } on GeoPngMetadataException catch (e) {
      _showError(e.message);
    } catch (e) {
      _showError('Erro ao salvar o PNG: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareViaWhatsApp() async {
    if (_savedFilePath == null) {
      _showError('Salve o PNG antes de compartilhar.');
      return;
    }
    // Abre a folha de compartilhamento nativa (Android/iOS) e o usuário
    // escolhe o WhatsApp na lista de apps. Essa é a forma robusta e
    // suportada nas duas plataformas — o WhatsApp não expõe uma URL
    // scheme pública para anexar arquivos diretamente, apenas texto,
    // então "forçar" a abertura direta com o arquivo já anexado não é
    // confiável de forma multiplataforma.
    await Share.shareXFiles(
      [XFile(_savedFilePath!)],
      text: 'Carta náutica georreferenciada - Atlas Vessel',
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _onDragOverlayBody(DragUpdateDetails details) {
    setState(() => _topLeft += details.delta);
    _updateFieldsFromRect();
  }

  void _onDragResizeHandle(DragUpdateDetails details) {
    setState(() {
      _overlayWidth =
          (_overlayWidth + details.delta.dx).clamp(_minOverlaySize, 4000);
      _overlayHeight =
          (_overlayHeight + details.delta.dy).clamp(_minOverlaySize, 4000);
    });
    _updateFieldsFromRect();
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sobrepor foto na carta náutica'),
        actions: [
          if (_pickedImage != null)
            IconButton(
              tooltip: 'Remover foto',
              icon: const Icon(Icons.close),
              onPressed: _busy ? null : _removeImage,
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: widget.initialCenter,
                    initialZoom: widget.initialZoom,
                  ),
                  children: [
                    widget.mbtilesLayer,
                  ],
                ),
                if (_pickedImage != null) ...[
                  Positioned(
                    left: _topLeft.dx,
                    top: _topLeft.dy,
                    width: _overlayWidth,
                    height: _overlayHeight,
                    child: GestureDetector(
                      onPanUpdate: _onDragOverlayBody,
                      child: Opacity(
                        opacity: _opacity,
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: Colors.yellowAccent,
                              width: 2,
                            ),
                          ),
                          child: Image.file(_pickedImage!, fit: BoxFit.fill),
                        ),
                      ),
                    ),
                  ),
                  // Alça de redimensionamento (canto inferior direito).
                  Positioned(
                    left: _topLeft.dx + _overlayWidth - 14,
                    top: _topLeft.dy + _overlayHeight - 14,
                    child: GestureDetector(
                      onPanUpdate: _onDragResizeHandle,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.yellowAccent,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.black, width: 1),
                        ),
                        child: const Icon(Icons.open_in_full, size: 16),
                      ),
                    ),
                  ),
                ],
                if (_busy)
                  const Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black38,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_pickedImage == null)
                    ElevatedButton.icon(
                      onPressed: _pickImageFromGallery,
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Selecionar foto da galeria'),
                    )
                  else ...[
                    Row(
                      children: [
                        const Icon(Icons.opacity, size: 20),
                        Expanded(
                          child: Slider(
                            value: _opacity,
                            min: 0.1,
                            max: 1,
                            onChanged: (v) => setState(() => _opacity = v),
                          ),
                        ),
                      ],
                    ),
                    const Text(
                      'Arraste a foto para um posicionamento aproximado ou '
                      'digite abaixo as coordenadas exatas dos cantos '
                      'sudoeste (SW) e nordeste (NE) para georreferenciar '
                      'com precisão.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    _buildCornerFieldsRow(
                      label: 'Canto SW (sudoeste)',
                      latCtrl: _swLatCtrl,
                      lngCtrl: _swLngCtrl,
                    ),
                    const SizedBox(height: 8),
                    _buildCornerFieldsRow(
                      label: 'Canto NE (nordeste)',
                      latCtrl: _neLatCtrl,
                      lngCtrl: _neLngCtrl,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _busy ? null : _saveGeoPng,
                            icon: const Icon(Icons.save_alt),
                            label: const Text('Salvar PNG'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: (_busy || _savedFilePath == null)
                                ? null
                                : _shareViaWhatsApp,
                            icon: const Icon(Icons.share),
                            label: const Text('Compartilhar'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCornerFieldsRow({
    required String label,
    required TextEditingController latCtrl,
    required TextEditingController lngCtrl,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: latCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(signed: true, decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Latitude',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => _updateRectFromFields(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: lngCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(signed: true, decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Longitude',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => _updateRectFromFields(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
