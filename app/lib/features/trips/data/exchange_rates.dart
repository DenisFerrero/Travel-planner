import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/offline_store.dart';
import 'exchange_rate_models.dart';
import 'trips_repository.dart';

/// Cambi suggeriti per le spese in un'altra valuta. L'ultimo ricevuto per ogni coppia resta sul dispositivo e si usa
/// senza rete; se non c'è, il cambio si scrive a mano.
class ExchangeRates {
  ExchangeRates(this._repository, this._store);

  final TripsRepository _repository;
  final OfflineStore _store;

  Future<ExchangeRateSuggestion?> suggest(String from, String to, DateTime date) async {
    final key = 'exchangeRate:$from:$to';
    try {
      final suggestion = await _repository.exchangeRate(from, to, date);
      if (suggestion != null) await _store.setSetting(key, jsonEncode(suggestion.toJson()));
      return suggestion;
    } catch (_) {
      final cached = await _store.setting(key);
      if (cached == null) return null;
      final last = ExchangeRateSuggestion.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      return last == null ? null : ExchangeRateSuggestion(from: last.from, to: last.to, rate: last.rate, date: last.date, offline: true);
    }
  }
}

final exchangeRatesProvider = Provider<ExchangeRates>((ref) => ExchangeRates(ref.watch(tripsRepositoryProvider), ref.watch(offlineStoreProvider)));
