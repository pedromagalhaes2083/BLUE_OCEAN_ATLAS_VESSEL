/// Uma posição do barco salva no Hive — seja capturada automaticamente
/// pelo rastreamento em background, seja marcada manualmente pelo usuário.
class PosicaoMarcada {
  /// Chave usada no Hive — timestamp em microssegundos, garante unicidade
  /// e ordenação natural por data.
  final String id;

  final double latitude;
  final double longitude;
  final DateTime dataHora;

  /// m/s — pode ser nulo se o GPS não informar.
  final double? velocidade;

  /// Precisão do fix em metros.
  final double? precisao;

  final double? altitude;

  /// true = capturada pelo rastreamento automático (background).
  /// false = marcada manualmente pelo usuário (botão "Marcar agora").
  final bool automatica;

  const PosicaoMarcada({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.dataHora,
    required this.automatica,
    this.velocidade,
    this.precisao,
    this.altitude,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'latitude': latitude,
      'longitude': longitude,
      'data_hora': dataHora.toUtc().toIso8601String(),
      'velocidade': velocidade,
      'precisao': precisao,
      'altitude': altitude,
      'automatica': automatica,
    };
  }

  factory PosicaoMarcada.fromMap(Map<dynamic, dynamic> map) {
    return PosicaoMarcada(
      id: map['id'] as String,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      dataHora: DateTime.parse(map['data_hora'] as String).toLocal(),
      velocidade: (map['velocidade'] as num?)?.toDouble(),
      precisao: (map['precisao'] as num?)?.toDouble(),
      altitude: (map['altitude'] as num?)?.toDouble(),
      automatica: map['automatica'] as bool? ?? false,
    );
  }
}
