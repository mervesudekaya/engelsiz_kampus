import 'dart:async';
import 'dart:math' as math;

/// Demo modunun bellek içi "veritabanı" koleksiyonu. Firestore gibi
/// dinlenebilir: [watch] önce mevcut durumu, sonra her değişikliği verir.
/// Uygulama kapanınca silinir; hiçbir şey cihaz dışına gitmez.
class LocalCollection<T> {
  final _items = <String, T>{};
  final _changes = StreamController<void>.broadcast();

  T? operator [](String id) => _items[id];
  Iterable<T> get values => _items.values;

  void put(String id, T value) {
    _items[id] = value;
    _changes.add(null);
  }

  void remove(String id) {
    if (_items.remove(id) != null) _changes.add(null);
  }

  /// Dinlemeye başlandığı anda değişikliklere abone olur; ilk değer ile
  /// abonelik arasında hiçbir değişiklik kaçmaz.
  Stream<R> watch<R>(R Function(Map<String, T> items) select) =>
      Stream.multi((controller) {
        void emit() => controller.add(select(Map.unmodifiable(_items)));
        emit();
        final sub = _changes.stream.listen((_) => emit());
        controller.onCancel = sub.cancel;
      });
}

final _random = math.Random();

/// Firestore'un otomatik id'sine benzer 20 karakterlik id.
String randomId() {
  const chars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  return List.generate(20, (_) => chars[_random.nextInt(chars.length)]).join();
}
