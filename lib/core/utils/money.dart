String formatMoney(int piastres) {
  final value = piastres / 100;
  return '${value.toStringAsFixed(2)} ج.م';
}
