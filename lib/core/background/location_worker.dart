import 'package:workmanager/workmanager.dart';
import 'package:atlas_vessel/core/services/posicao_reporter_service.dart';
import 'package:atlas_vessel/core/services/posicao_storage_service.dart';

/// Nome da tarefa periódica única de rastreamento. Compartilhado entre o
/// registro ([LocationTrackingService]) e o dispatcher abaixo.
const String rastreamentoLocalizacaoTaskName =
    'rastreamentoLocalizacaoPeriodic';

@pragma('vm:entry-point') // Obrigatório para o WorkManager rodar em background
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      // Roda numa isolate nova, sem passar por main() — o Hive precisa
      // ser inicializado aqui também, senão quebra com
      // "You need to initialize Hive".
      await abrirBoxesHive();
      await PosicaoReporterService.registrar(automatica: true);
      return true;
    } catch (e) {
      // ignore: avoid_print
      print('❌ Erro no rastreamento de localização: $e');
      return false;
    }
  });
}
