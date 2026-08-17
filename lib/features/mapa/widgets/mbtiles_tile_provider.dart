import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../../core/services/mbtiles_service.dart';
import '../../../core/utils/empty_tile.dart';

class MbtilesTileProvider extends TileProvider {
  final MbtilesService service;

  MbtilesTileProvider(this.service);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return _MbtilesImageProvider(
      service: service,
      z: coordinates.z,
      x: coordinates.x,
      y: coordinates.y,
    );
  }
}

class _MbtilesImageProvider extends ImageProvider<_MbtilesImageProvider> {
  final MbtilesService service;
  final int z, x, y;

  const _MbtilesImageProvider({
    required this.service,
    required this.z,
    required this.x,
    required this.y,
  });

  @override
  Future<_MbtilesImageProvider> obtainKey(ImageConfiguration config) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _MbtilesImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadCodec(decode),
      scale: 1.0,
    );
  }

  Future<ui.Codec> _loadCodec(ImageDecoderCallback decode) async {
    try {
      final bytes = await service.getTileBytes(z, x, y);
      if (bytes != null && bytes.isNotEmpty) {
        final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
        return decode(buffer);
      }
    } catch (_) {}

    // Tile ausente → retorna pixel transparente
    final empty = await EmptyTile.bytes();
    return decode(await ui.ImmutableBuffer.fromUint8List(empty));
  }

  @override
  bool operator ==(Object other) =>
      other is _MbtilesImageProvider &&
      service == other.service &&
      z == other.z &&
      x == other.x &&
      y == other.y;

  @override
  int get hashCode => Object.hash(service, z, x, y);
}
