import 'package:hive_flutter/hive_flutter.dart';
import 'package:atlas_vessel/core/services/posicao_storage_service.dart';

/// Controla a ativação única do produto: a senha só precisa ser digitada
/// corretamente uma vez, depois o estado fica salvo no Hive e a tela de
/// ativação nunca mais aparece nesse aparelho.
class AtivacaoService {
  static const senhaCorreta = 'SuperSecret123!';
  static const _chaveAtivado = 'produto_ativado';

  Box get _box => Hive.box(HiveBoxes.config);

  bool get ativado => _box.get(_chaveAtivado, defaultValue: false) as bool;

  /// Retorna true e persiste a ativação se a senha estiver correta.
  Future<bool> ativar(String senha) async {
    if (senha != senhaCorreta) return false;
    await _box.put(_chaveAtivado, true);
    return true;
  }
}
