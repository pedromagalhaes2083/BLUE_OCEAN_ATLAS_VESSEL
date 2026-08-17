import 'package:hive_flutter/hive_flutter.dart';
import '../../features/mapa/domain/models/posicao_marcada.dart';

/// Nomes das boxes do Hive usadas pelo app.
class HiveBoxes {
  /// Cada entrada = uma posição marcada (automática ou manual).
  static const posicoes = 'posicoes_marcadas';

  /// Configuração simples do rastreamento (ativo/inativo, intervalo).
  static const config = 'config';
}

/// Abre as boxes do Hive necessárias. Chamado tanto no isolate principal
/// (main.dart) quanto no isolate de background do WorkManager, já que cada
/// um precisa inicializar o Hive de forma independente.
Future<void> abrirBoxesHive() async {
  await Hive.initFlutter();
  if (!Hive.isBoxOpen(HiveBoxes.posicoes)) {
    await Hive.openBox(HiveBoxes.posicoes);
  }
  if (!Hive.isBoxOpen(HiveBoxes.config)) {
    await Hive.openBox(HiveBoxes.config);
  }
}

/// CRUD de posições marcadas no Hive.
class PosicaoStorageService {
  Box get _box => Hive.box(HiveBoxes.posicoes);

  Future<void> salvar(PosicaoMarcada posicao) async {
    await _box.put(posicao.id, posicao.toMap());
  }

  Future<void> remover(String id) async {
    await _box.delete(id);
  }

  /// Todas as posições salvas, mais recente primeiro.
  List<PosicaoMarcada> listarTodas() {
    final posicoes = _box.values
        .map((v) => PosicaoMarcada.fromMap(v as Map))
        .toList();
    posicoes.sort((a, b) => b.dataHora.compareTo(a.dataHora));
    return posicoes;
  }

  Future<void> limparTudo() => _box.clear();
}

/// Configuração persistida do rastreamento — como o worker roda num
/// isolate separado, o estado "está rastreando?" precisa sobreviver ao
/// fechamento do app, então fica salvo no Hive em vez de só em memória.
class RastreamentoConfigService {
  Box get _box => Hive.box(HiveBoxes.config);

  static const _chaveAtivo = 'rastreamento_ativo';
  static const _chaveIntervalo = 'rastreamento_intervalo_minutos';

  bool get ativo => _box.get(_chaveAtivo, defaultValue: false) as bool;

  int get intervaloMinutos =>
      _box.get(_chaveIntervalo, defaultValue: 15) as int;

  Future<void> salvar({required bool ativo, required int intervaloMinutos}) async {
    await _box.put(_chaveAtivo, ativo);
    await _box.put(_chaveIntervalo, intervaloMinutos);
  }
}
