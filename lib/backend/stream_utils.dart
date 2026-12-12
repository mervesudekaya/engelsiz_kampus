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

/// İki akışın son değerlerini birleştirir (rxdart'taki combineLatest2).
/// İkisi de en az bir değer verince yayın başlar.
Stream<R> combineLatest2<A, B, R>(
  Stream<A> a,
  Stream<B> b,
  R Function(A, B) combine,
) {
  late StreamController<R> controller;
  StreamSubscription<A>? subA;
  StreamSubscription<B>? subB;
  A? lastA;
  B? lastB;
  var hasA = false, hasB = false;
  void emit() {
    if (hasA && hasB) controller.add(combine(lastA as A, lastB as B));
  }

  controller = StreamController<R>(
    onListen: () {
      subA = a.listen((v) {
        lastA = v;
        hasA = true;
        emit();
      }, onError: controller.addError);
      subB = b.listen((v) {
        lastB = v;
        hasB = true;
        emit();
      }, onError: controller.addError);
    },
    onCancel: () async {
      await subA?.cancel();
      await subB?.cancel();
    },
  );
  return controller.stream;
}
