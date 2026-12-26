import 'dart:async';

import 'photo_engine.dart';
import 'photo_execution.dart';

PhotoExecution launch(PhotoSpec spec) {
  final result = Completer<String>();
  Future<void>(() {
    if (result.isCompleted) return;
    try {
      result.complete(renderPhoto(spec));
    } catch (e, st) {
      result.completeError(e, st);
    }
  });
  return PhotoExecution(result.future, () {
    if (!result.isCompleted) result.completeError(const PhotoCancelled());
  });
}
