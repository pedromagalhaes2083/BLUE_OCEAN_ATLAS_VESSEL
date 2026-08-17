import 'package:flutter/material.dart';
import 'package:atlas_vessel/core/services/ativacao_service.dart';

/// Tela de ativação do produto — exibida apenas uma vez, na primeira vez
/// que o app é usado no aparelho. Depois que a senha correta é
/// confirmada, [AtivacaoService] persiste isso no Hive e essa tela nunca
/// mais é mostrada.
class AtivacaoScreen extends StatefulWidget {
  final VoidCallback onAtivado;

  const AtivacaoScreen({super.key, required this.onAtivado});

  @override
  State<AtivacaoScreen> createState() => _AtivacaoScreenState();
}

class _AtivacaoScreenState extends State<AtivacaoScreen> {
  final AtivacaoService _ativacao = AtivacaoService();
  final TextEditingController _controller = TextEditingController();
  bool _obscure = true;
  bool _verificando = false;
  String? _erro;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    final senha = _controller.text;
    if (senha.isEmpty) {
      setState(() => _erro = 'Informe a senha de ativação.');
      return;
    }

    setState(() {
      _verificando = true;
      _erro = null;
    });

    final ok = await _ativacao.ativar(senha);
    if (!mounted) return;

    if (ok) {
      widget.onAtivado();
    } else {
      setState(() {
        _erro = 'Senha incorreta.';
        _verificando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1E33),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.lock_outline, color: Colors.white70, size: 56),
                  const SizedBox(height: 24),
                  const Text(
                    'Bem vindo, qual a senha de autenticação do produto',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _controller,
                    obscureText: _obscure,
                    autofocus: true,
                    style: const TextStyle(color: Colors.white),
                    onSubmitted: (_) => _confirmar(),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.08),
                      hintText: 'Senha de ativação',
                      hintStyle: const TextStyle(color: Colors.white38),
                      errorText: _erro,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscure ? Icons.visibility_off : Icons.visibility,
                          color: Colors.white54,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _verificando ? null : _confirmar,
                      child: _verificando
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Ativar'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
