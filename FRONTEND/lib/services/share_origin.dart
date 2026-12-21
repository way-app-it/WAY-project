import 'package:flutter/widgets.dart';

/// Rettangolo (coordinate globali) da cui far partire il foglio di
/// condivisione. Su iPad il foglio e' un popover e senza un'origine valida
/// share_plus fa crashare l'app; su iPhone e Android viene ignorato.
/// Passare il context del pulsante che apre la condivisione.
Rect shareOrigin(BuildContext context) {
  final box = context.findRenderObject();
  if (box is RenderBox && box.hasSize && !box.size.isEmpty) {
    return box.localToGlobal(Offset.zero) & box.size;
  }
  // Ripiego: un punto al centro dello schermo (mai un rettangolo nullo).
  final size = MediaQuery.maybeSizeOf(context) ?? const Size(1, 1);
  return Rect.fromCenter(
      center: size.center(Offset.zero), width: 1, height: 1);
}
