import 'dart:typed_data';
import 'dart:ui' as ui;

/// Pixel transparente 1x1 — usado como placeholder quando um tile não está
/// disponível (offline sem cache, tile ausente na carta, etc). Gerado uma
/// única vez e reaproveitado por qualquer tile provider do app.
class EmptyTile {
  static Uint8List? _bytes;

  static Future<Uint8List> bytes() async {
    if (_bytes != null) return _bytes!;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, 1, 1),
      ui.Paint()..color = const ui.Color(0x00000000),
    );
    final image = await recorder.endRecording().toImage(1, 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    _bytes = data!.buffer.asUint8List();
    return _bytes!;
  }
}
