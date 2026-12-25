String formatMoney(num? value) {
  final numeric = value?.toDouble() ?? 0;
  return numeric.toStringAsFixed(2);
}

String formatEtb(num? value) => 'ETB ${formatMoney(value)}';

String formatQuantity(num? value) {
  final numeric = value?.toDouble() ?? 0;
  final text = numeric.toStringAsFixed(3);
  final trimmed = text.replaceFirst(RegExp(r'\.?0+$'), '');
  return trimmed.isEmpty ? '0' : trimmed;
}

String formatPercent(num? rate) {
  final numeric = rate?.toDouble() ?? 0;
  return '${(numeric * 100).toStringAsFixed(1)}%';
}

DateTime addisTime(DateTime value) {
  final utc = value.isUtc ? value : value.toUtc();
  return utc.add(const Duration(hours: 3));
}

String _two(int value) => value.toString().padLeft(2, '0');

String formatReportDate(DateTime? value, {String empty = '—'}) {
  if (value == null) {
    return empty;
  }
  final addis = addisTime(value);
  return '${addis.year}-${_two(addis.month)}-${_two(addis.day)}';
}

String formatReportDateTime(DateTime? value, {String empty = '—'}) {
  if (value == null) {
    return empty;
  }
  final addis = addisTime(value);
  return '${addis.year}-${_two(addis.month)}-${_two(addis.day)} '
      '${_two(addis.hour)}:${_two(addis.minute)}';
}

String formatCalendarDate(DateTime value) {
  return '${value.year}-${_two(value.month)}-${_two(value.day)}';
}

String formatShortDateLabel(String value) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    return value;
  }
  return '${_two(parsed.month)}-${_two(parsed.day)}';
}

String formatCompactCurrency(num? value) {
  final numeric = value?.toDouble() ?? 0;
  final abs = numeric.abs();
  if (abs >= 1000000) {
    return 'ETB ${(numeric / 1000000).toStringAsFixed(1)}M';
  }
  if (abs >= 1000) {
    return 'ETB ${(numeric / 1000).toStringAsFixed(1)}K';
  }
  return 'ETB ${numeric.toStringAsFixed(0)}';
}
