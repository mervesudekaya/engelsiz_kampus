import 'dart:async';

/// Her yeni dış değerde önceki iç akışı bırakıp yenisine geçer
/// (rxdart'taki switchMap; ek paket eklememek için).
Stream<R> switchMap<T, R>(Stream<T> source, Stream<R> Function(T) mapper) {
  late StreamController<R> controller;
  StreamSubscription<T>? outer;
  StreamSubscription<R>? inner;
  controller = StreamController<R>(
    onListen: () {
      outer = source.listen(
        (value) {
          inner?.cancel();
          inner = mapper(value)
              .listen(controller.add, onError: controller.addError);
        },
        onError: controller.addError,
        onDone: () {},
      );
    },
    onCancel: () async {
      await inner?.cancel();
      await outer?.cancel();
    },
  );
  return controller.stream;
}
