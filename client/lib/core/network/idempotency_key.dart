import 'dart:math';

final _random = Random();

String newIdempotencyKey(String prefix) {
  final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final randomPart = List.generate(
    4,
    (_) => _random.nextInt(36).toRadixString(36),
  ).join();
  return '$prefix-$timestamp-$randomPart';
}
