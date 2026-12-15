import 'package:oref/oref.dart';

void main() {
  final quantity = Signal(1);
  final unitPrice = Signal(12);
  final total = Computed(() => quantity.value * unitPrice.value);
  final receipt = Effect((_) => print('Total: \$${total.value}'));

  try {
    // The receipt sees the new quantity and its volume discount together.
    batch(() {
      quantity.value = 5;
      unitPrice.value = 10;
    });
  } finally {
    receipt.dispose();
  }
}
