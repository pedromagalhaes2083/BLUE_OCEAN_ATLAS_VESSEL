import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Bounds geográficos de um retângulo alinhado a lat/lng (sem rotação),
/// usados para georreferenciar uma imagem PNG sobre a carta náutica.
class GeoBounds {
  const GeoBounds({
    required this.swLat,
    required this.swLng,
    required this.neLat,
    required this.neLng,
  });

  final double swLat;
  final double swLng;
  final double neLat;
  final double neLng;

  /// Chave usada no chunk de metadado do PNG.
  static const String metadataKey = 'geo_bounds';

  String toMetadataValue() =>
      'sw_lat=$swLat;sw_lng=$swLng;ne_lat=$neLat;ne_lng=$neLng';

  factory GeoBounds.fromMetadataValue(String value) {
    final parts = <String, double>{};
    for (final pair in value.split(';')) {
      final kv = pair.split('=');
      if (kv.length != 2) continue;
      final parsed = double.tryParse(kv[1]);
      if (parsed != null) parts[kv[0]] = parsed;
    }
    if (!parts.containsKey('sw_lat') ||
        !parts.containsKey('sw_lng') ||
        !parts.containsKey('ne_lat') ||
        !parts.containsKey('ne_lng')) {
      throw FormatException('Metadado geo_bounds malformado: "$value"');
    }
    return GeoBounds(
      swLat: parts['sw_lat']!,
      swLng: parts['sw_lng']!,
      neLat: parts['ne_lat']!,
      neLng: parts['ne_lng']!,
    );
  }

  @override
  String toString() => toMetadataValue();
}

/// Exceção lançada quando um PNG não contém (ou contém de forma inválida)
/// o metadado de georreferenciamento esperado.
class GeoPngMetadataException implements Exception {
  GeoPngMetadataException(this.message);
  final String message;

  @override
  String toString() => 'GeoPngMetadataException: $message';
}

/// Utilitário para ler e gravar bounds geográficos dentro dos metadados
/// de texto (chunk tEXt) de um arquivo PNG.
class GeoPngHelper {
  GeoPngHelper._();

  /// Lê os bounds gravados no metadado [GeoBounds.metadataKey] de um PNG
  /// já salvo em disco.
  ///
  /// Lança [GeoPngMetadataException] se o arquivo não for um PNG válido
  /// ou não tiver o metadado.
  static GeoBounds readBounds(File pngFile) {
    final bytes = pngFile.readAsBytesSync();
    return readBoundsFromBytes(bytes, sourceLabel: pngFile.path);
  }

  static GeoBounds readBoundsFromBytes(Uint8List bytes, {String? sourceLabel}) {
    final decoded = img.decodePng(bytes);
    if (decoded == null) {
      throw GeoPngMetadataException(
          'Não foi possível decodificar "${sourceLabel ?? 'a imagem'}" como PNG.');
    }

    final text = decoded.textData;
    if (text == null || !text.containsKey(GeoBounds.metadataKey)) {
      throw GeoPngMetadataException(
          'O arquivo "${sourceLabel ?? 'selecionado'}" não possui dados de '
          'georreferenciamento.');
    }

    return GeoBounds.fromMetadataValue(text[GeoBounds.metadataKey]!);
  }

  /// Recebe bytes de QUALQUER imagem suportada (png/jpg/etc), grava os
  /// [bounds] como metadado de texto e retorna os bytes de um PNG novo.
  ///
  /// Os pixels da imagem original não são alterados — apenas o metadado
  /// é adicionado/sobrescrito.
  static Uint8List writeBoundsToBytes({
    required Uint8List sourceBytes,
    required GeoBounds bounds,
  }) {
    final decoded = img.decodeImage(sourceBytes);
    if (decoded == null) {
      throw GeoPngMetadataException(
          'Não foi possível decodificar a imagem selecionada.');
    }

    decoded.textData ??= <String, String>{};
    decoded.textData![GeoBounds.metadataKey] = bounds.toMetadataValue();

    return Uint8List.fromList(img.encodePng(decoded));
  }
}
