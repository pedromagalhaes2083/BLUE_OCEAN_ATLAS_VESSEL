import 'package:permission_handler/permission_handler.dart';
import 'package:workmanager/workmanager.dart';
import 'package:atlas_vessel/core/background/location_worker.dart';
import 'package:atlas_vessel/core/services/posicao_storage_service.dart';

/// Intervalo mínimo confiável para tarefas periódicas do WorkManager no
/// Android — valores menores são silenciosamente ajustados pra esse piso.
const int intervaloMinimoMinutos = 15;

/// Gerencia o rastreamento automático de posição em background via
/// WorkManager. O estado (ativo/inativo, intervalo) fica persistido no
/// Hive para sobreviver a reinícios do app.
class LocationTrackingService {
  static final LocationTrackingService _instance =
      LocationTrackingService._internal();
  factory LocationTrackingService() => _instance;
  LocationTrackingService._internal();

  bool _initialized = false;
  final RastreamentoConfigService _config = RastreamentoConfigService();

  bool get isTracking => _config.ativo;
  int get intervaloMinutos => _config.intervaloMinutos;

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      await Workmanager().initialize(callbackDispatcher);
    } catch (_) {
      // WorkManager só tem implementação Android/iOS — em outras
      // plataformas (desktop/web) o app segue funcionando sem
      // rastreamento automático em segundo plano.
    }
    _initialized = true;
  }

  /// Inicia o rastreamento periódico: a cada [intervaloMinutos], captura a
  /// posição atual e grava no Hive.
  Future<void> iniciarRastreamento({required int intervaloMinutos}) async {
    await initialize();
    await _garantirPermissaoBackground();
    final intervalo = intervaloMinutos < intervaloMinimoMinutos
        ? intervaloMinimoMinutos
        : intervaloMinutos;

    try {
      await Workmanager().registerPeriodicTask(
        rastreamentoLocalizacaoTaskName,
        rastreamentoLocalizacaoTaskName,
        frequency: Duration(minutes: intervalo),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
        constraints: Constraints(networkType: NetworkType.notRequired),
      );
    } catch (_) {
      // Plataforma sem suporte a WorkManager — não marca como ativo.
      return;
    }

    await _config.salvar(ativo: true, intervaloMinutos: intervalo);
  }

  Future<void> pararRastreamento() async {
    try {
      await Workmanager().cancelByUniqueName(rastreamentoLocalizacaoTaskName);
    } catch (_) {}
    await _config.salvar(
        ativo: false, intervaloMinutos: _config.intervaloMinutos);
  }

  /// O worker roda com o app minimizado/fechado, então precisa da permissão
  /// "permitir sempre" (ACCESS_BACKGROUND_LOCATION) — não só "durante o uso".
  /// O Android só concede a de segundo plano depois da de primeiro plano já
  /// estar ativa, daí a ordem das duas chamadas abaixo.
  Future<void> _garantirPermissaoBackground() async {
    try {
      final foreground = await Permission.locationWhenInUse.request();
      if (foreground.isGranted) {
        await Permission.locationAlways.request();
      }
    } catch (_) {
      // Plataforma sem suporte (ex: desktop) — segue sem rastreamento em
      // segundo plano confiável, mas o resto do app continua funcionando.
    }
  }
}
