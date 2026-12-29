import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../trips/presentation/documents_view.dart';

enum IncomingError { tooLarge, unreadable }

/// Quello che un'altra app ha condiviso: un testo (anche con un link), un file, o perché il file non si è potuto copiare.
class IncomingShare {
  const IncomingShare({this.text, this.file, this.error, this.name});

  final String? text;
  final PickedFile? file;
  final IncomingError? error;

  /// Nome del file che non si è potuto copiare.
  final String? name;
}

/// Condivisione da altre app (canale travel_planner/incoming: IncomingActivity copia il contenuto, MainActivity lo
/// passa a Dart).
abstract interface class IncomingPlatform {
  /// Il contenuto in attesa, una volta sola; null se non c'è niente.
  Future<IncomingShare?> take();

  /// Butta il contenuto in attesa e le copie dei file.
  Future<void> discard();

  /// È arrivato qualcosa con l'app già aperta.
  void onIncoming(void Function() handler);
}

class ChannelIncomingPlatform implements IncomingPlatform {
  const ChannelIncomingPlatform();

  static const _channel = MethodChannel('travel_planner/incoming');

  @override
  Future<IncomingShare?> take() async {
    final data = await _channel.invokeMapMethod<String, Object?>('take');
    if (data == null) return null;
    if (data['error'] case final String error) return IncomingShare(error: error == 'tooLarge' ? IncomingError.tooLarge : IncomingError.unreadable, name: data['name'] as String?);
    final path = data['path'] as String?;
    if (path == null) return IncomingShare(text: data['text'] as String?);
    final copy = File(path);
    try {
      return IncomingShare(file: (name: data['name'] as String, bytes: await copy.readAsBytes()));
    } on FileSystemException {
      return const IncomingShare(error: IncomingError.unreadable);
    } finally {
      // Da qui in poi il contenuto è in memoria: niente copie dimenticate nella cache.
      if (await copy.exists()) await copy.delete();
    }
  }

  @override
  Future<void> discard() => _channel.invokeMethod<void>('discard');

  @override
  void onIncoming(void Function() handler) => _channel.setMethodCallHandler((call) async {
        if (call.method == 'incoming') handler();
      });
}

final incomingPlatformProvider = Provider<IncomingPlatform>((ref) => const ChannelIncomingPlatform());
