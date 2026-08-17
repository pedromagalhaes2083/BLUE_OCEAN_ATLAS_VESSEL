import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../../../../features/mapa/domain/models/posicao_marcada.dart';
import 'package:atlas_vessel/core/services/posicao_storage_service.dart';

/// Captura a posição GPS atual e grava no Hive. Usado tanto pelo
/// rastreamento automático em background (via [LocationWorker]) quanto
/// pelo botão manual "Marcar agora" na tela do mapa.
///
/// Versão lite: sem sincronização com backend, sem nível de bateria — só
/// captura e persiste localmente.
class PosicaoReporterService {
  /// [posicaoConhecida] evita um novo fix de GPS quando quem chamou já
  /// obteve a posição atual segundos antes (ex: botão manual que já
  /// exibe a posição na tela).
  static Future<PosicaoMarcada?> registrar({
    Position? posicaoConhecida,
    required bool automatica,
  }) async {
    try {
      final posicao = posicaoConhecida ??
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
            ),
          ).timeout(const Duration(seconds: 20));

      final agora = DateTime.now();
      final novaPosicao = PosicaoMarcada(
        id: agora.microsecondsSinceEpoch.toString(),
        latitude: posicao.latitude,
        longitude: posicao.longitude,
        dataHora: agora,
        velocidade: posicao.speed,
        precisao: posicao.accuracy,
        altitude: posicao.altitude,
        automatica: automatica,
      );

      await PosicaoStorageService().salvar(novaPosicao);
      debugPrint('📍 Posição ${automatica ? "automática" : "manual"} salva: '
          '${posicao.latitude}, ${posicao.longitude}');
      return novaPosicao;
    } catch (e) {
      debugPrint('❌ Erro ao capturar/gravar posição: $e');
      return null;
    }
  }
}
