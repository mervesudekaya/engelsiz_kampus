import 'package:cloud_firestore/cloud_firestore.dart';

/// Firestore'dan (Timestamp), yerel kuyruktan (ISO metni) veya bellekten
/// (DateTime) gelen tarihi okur.
DateTime? parseDate(Object? value) => switch (value) {
  Timestamp t => t.toDate(),
  DateTime d => d,
  String s => DateTime.tryParse(s),
  int ms => DateTime.fromMillisecondsSinceEpoch(ms),
  _ => null,
};

double? parseDouble(Object? value) => value is num ? value.toDouble() : null;

/// Enum değerini adından okur; bilinmeyen değerde [fallback] döner
/// (eski / bozuk veride uygulama çökmesin).
T parseEnum<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.where((v) => v.name == name).firstOrNull ?? fallback;

/// Yerel kuyrukta (shared_preferences) saklamak için DateTime'ları ISO
/// metnine çevirir.
Map<String, Object?> toJsonSafe(Map<String, Object?> map) => {
  for (final MapEntry(:key, :value) in map.entries)
    key: switch (value) {
      DateTime d => d.toIso8601String(),
      Map<String, Object?> m => toJsonSafe(m),
      _ => value,
    },
};
