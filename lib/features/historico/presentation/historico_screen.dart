import 'package:flutter/material.dart';
import 'package:atlas_vessel/core/services/posicao_storage_service.dart';
import 'package:atlas_vessel/features/mapa/domain/models/posicao_marcada.dart';

/// Lista todas as posições salvas (automáticas e manuais), mais recente
/// primeiro. Tocar num item devolve a posição pro chamador (usado pelo
/// [DashboardScreen] para centralizar o mapa nela).
class HistoricoScreen extends StatefulWidget {
  const HistoricoScreen({super.key});

  @override
  State<HistoricoScreen> createState() => _HistoricoScreenState();
}

class _HistoricoScreenState extends State<HistoricoScreen> {
  final PosicaoStorageService _storage = PosicaoStorageService();
  late List<PosicaoMarcada> _posicoes;

  @override
  void initState() {
    super.initState();
    _posicoes = _storage.listarTodas();
  }

  Future<void> _remover(PosicaoMarcada p) async {
    await _storage.remover(p.id);
    if (!mounted) return;
    setState(() => _posicoes = _storage.listarTodas());
  }

  Future<void> _confirmarRemocao(PosicaoMarcada p) async {
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Remover posição?'),
        content: Text(
            'Remover a posição de ${_formatDataHora(p.dataHora)}? Essa ação não pode ser desfeita.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remover', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmou == true) await _remover(p);
  }

  static String _formatCoord(double lat, double lon) {
    String dms(double v, bool isLat) {
      final dir = isLat ? (v >= 0 ? 'N' : 'S') : (v >= 0 ? 'E' : 'W');
      final abs = v.abs();
      final deg = abs.floor();
      final min = (abs - deg) * 60;
      return '$deg°${min.toStringAsFixed(1)}\'$dir';
    }

    return '${dms(lat, true)}, ${dms(lon, false)}';
  }

  static String _formatDataHora(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$d/$mo/${dt.year}  $h:$mi';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Histórico de posições'),
        centerTitle: true,
      ),
      body: _posicoes.isEmpty ? _buildVazio() : _buildLista(),
    );
  }

  Widget _buildVazio() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.location_off, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'Nenhuma posição salva ainda.',
              style: TextStyle(color: Colors.grey[600], fontSize: 15),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Use "Marcar agora" no mapa ou ative o rastreamento automático.',
              style: TextStyle(color: Colors.grey[500], fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLista() {
    return ListView.separated(
      itemCount: _posicoes.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final p = _posicoes[index];
        return Dismissible(
          key: ValueKey(p.id),
          direction: DismissDirection.endToStart,
          background: Container(
            color: Colors.red,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          confirmDismiss: (_) async {
            await _confirmarRemocao(p);
            // A lista já foi atualizada por _remover; nunca deixamos o
            // Dismissible remover o item sozinho pra manter uma única fonte
            // de verdade (o Hive) e evitar dessincronia se o usuário cancelar.
            return false;
          },
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: (p.automatica ? Colors.red : Colors.green)
                  .withValues(alpha: 0.15),
              child: Icon(
                Icons.push_pin,
                color: p.automatica ? Colors.red : Colors.green,
                size: 20,
              ),
            ),
            title: Text(_formatCoord(p.latitude, p.longitude)),
            subtitle: Text(
              '${_formatDataHora(p.dataHora)} · ${p.automatica ? "Automática" : "Manual"}',
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Remover',
              onPressed: () => _confirmarRemocao(p),
            ),
            onTap: () => Navigator.pop(context, p),
          ),
        );
      },
    );
  }
}
