import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../../core/services/street_map_cache_service.dart';
import '../../../core/utils/empty_tile.dart';

/// TileProvider do mapa de ruas — serve do [StreetMapCacheService] (disco
/// primeiro, rede como fallback), então funciona offline para qualquer
/// área já visitada ou baixada via "Baixar região".
class StreetMapTileProvider extends TileProvider {
  final StreetMapCacheService service;
  StreetMapTileProvider(this.service);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return _StreetMapImageProvider(
      service: service,
      z: coordinates.z,
      x: coordinates.x,
      y: coordinates.y,
    );
  }
}

class _StreetMapImageProvider extends ImageProvider<_StreetMapImageProvider> {
  final StreetMapCacheService service;
  final int z, x, y;

  const _StreetMapImageProvider({
    required this.service,
    required this.z,
    required this.x,
    required this.y,
  });

  @override
  Future<_StreetMapImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _StreetMapImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadCodec(decode),
      scale: 1.0,
    );
  }

  Future<ui.Codec> _loadCodec(ImageDecoderCallback decode) async {
    try {
      final bytes = await service.obterTile(z, x, y);
      if (bytes != null && bytes.isNotEmpty) {
        final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
        return decode(buffer);
      }
    } catch (_) {}
    // Sem sinal e sem cache pra esse tile → pixel transparente.
    final empty = await EmptyTile.bytes();
    return decode(await ui.ImmutableBuffer.fromUint8List(empty));
  }

  @override
  bool operator ==(Object other) =>
      other is _StreetMapImageProvider &&
      service == other.service &&
      z == other.z &&
      x == other.x &&
      y == other.y;

  @override
  int get hashCode => Object.hash(service, z, x, y);
}
