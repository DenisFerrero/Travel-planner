import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';

/// Legge byte da una posizione dell'archivio (richieste HTTP "Range" o dati in memoria nei test).
abstract interface class RangeSource {
  Future<Uint8List> read(int offset, int length);
}

/// Archivio servito da un server web che supporta le richieste parziali (Caddy, nginx, S3...).
class HttpRangeSource implements RangeSource {
  HttpRangeSource(this.url, {Dio? dio}) : _dio = dio ?? Dio();

  final String url;
  final Dio _dio;

  @override
  Future<Uint8List> read(int offset, int length) async {
    final response = await _dio.get<List<int>>(
      url,
      options: Options(responseType: ResponseType.bytes, headers: {'range': 'bytes=$offset-${offset + length - 1}'}),
    );
    final data = response.data ?? const <int>[];
    final bytes = data is Uint8List ? data : Uint8List.fromList(data);
    // Un server che ignora "Range" restituisce tutto il file.
    if (response.statusCode == 200 && bytes.length > length) return Uint8List.sublistView(bytes, offset, offset + length);
    return bytes;
  }
}

class MemoryRangeSource implements RangeSource {
  MemoryRangeSource(this.bytes);

  final Uint8List bytes;

  @override
  Future<Uint8List> read(int offset, int length) async => Uint8List.sublistView(bytes, offset, math.min(offset + length, bytes.length));
}

/// Posizione di un tile nella sezione dei dati: [runLength] tile consecutivi condividono lo stesso contenuto
/// (es. mare aperto).
class TileEntry {
  const TileEntry(this.tileId, this.offset, this.length, this.runLength);

  final int tileId;
  final int offset;
  final int length;

  /// 0 = rimanda a una directory foglia.
  final int runLength;
}

class PmTilesHeader {
  PmTilesHeader._(ByteData b)
      : rootOffset = _u64(b, 8),
        rootLength = _u64(b, 16),
        leafOffset = _u64(b, 40),
        tileDataOffset = _u64(b, 56),
        internalCompression = b.getUint8(97),
        tileCompression = b.getUint8(98),
        tileType = b.getUint8(99),
        minZoom = b.getUint8(100),
        maxZoom = b.getUint8(101);

  static const length = 127;
  static const gzip = 2;
  static const mvt = 1;

  final int rootOffset;
  final int rootLength;
  final int leafOffset;
  final int tileDataOffset;
  final int internalCompression;
  final int tileCompression;
  final int tileType;
  final int minZoom;
  final int maxZoom;

  // ByteData.getUint64 non esiste sul web.
  static int _u64(ByteData b, int at) => b.getUint32(at, Endian.little) + b.getUint32(at + 4, Endian.little) * 0x100000000;
}

/// Archivio PMTiles v3 (https://github.com/protomaps/PMTiles/blob/main/spec/v3/spec.md): un solo file con tutti
/// i tile, letto a pezzi. Funziona anche sul web (niente dart:io).
class PmTilesArchive {
  PmTilesArchive._(this.source, this.header, this._root);

  final RangeSource source;
  final PmTilesHeader header;
  final List<TileEntry> _root;
  final _leaves = <int, Future<List<TileEntry>>>{};

  static Future<PmTilesArchive> open(RangeSource source) async {
    // La specifica garantisce intestazione e directory principale nei primi 16 KiB.
    final start = await source.read(0, 16384);
    if (start.length < PmTilesHeader.length || String.fromCharCodes(start.sublist(0, 7)) != 'PMTiles' || start[7] != 3) {
      throw const FormatException('Non è un archivio PMTiles v3');
    }
    final header = PmTilesHeader._(ByteData.sublistView(start));
    if (header.tileType != PmTilesHeader.mvt) throw const FormatException('L\'archivio non contiene tile vettoriali');
    final rootBytes = header.rootOffset + header.rootLength <= start.length
        ? Uint8List.sublistView(start, header.rootOffset, header.rootOffset + header.rootLength)
        : await source.read(header.rootOffset, header.rootLength);
    return PmTilesArchive._(source, header, _directory(decompress(rootBytes, header.internalCompression)));
  }

  /// Dove si trova il tile, oppure null se l'archivio non lo contiene (fuori dalla zona estratta).
  Future<TileEntry?> entry(int tileId) async {
    var directory = _root;
    for (var depth = 0; depth < 4; depth++) {
      final found = _find(directory, tileId);
      if (found == null) return null;
      if (found.runLength > 0) return found;
      final at = header.leafOffset + found.offset;
      directory = await (_leaves[at] ??= source
          .read(at, found.length)
          .then((bytes) => _directory(decompress(bytes, header.internalCompression)))
          .catchError((Object e) {
        _leaves.remove(at);
        throw e;
      }));
    }
    return null;
  }

  /// Byte del tile così come sono nell'archivio (di solito compressi con gzip).
  Future<Uint8List?> rawTile(int z, int x, int y) async {
    final found = await entry(zxyToTileId(z, x, y));
    return found == null ? null : source.read(header.tileDataOffset + found.offset, found.length);
  }

  /// Tile pronto per il disegno (protobuf MVT).
  Future<Uint8List?> tile(int z, int x, int y) async {
    final raw = await rawTile(z, x, y);
    return raw == null ? null : decompress(raw, header.tileCompression);
  }

  static TileEntry? _find(List<TileEntry> entries, int tileId) {
    var lo = 0, hi = entries.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final cmp = tileId - entries[mid].tileId;
      if (cmp > 0) {
        lo = mid + 1;
      } else if (cmp < 0) {
        hi = mid - 1;
      } else {
        return entries[mid];
      }
    }
    if (hi >= 0) {
      final e = entries[hi];
      if (e.runLength == 0 || tileId - e.tileId < e.runLength) return e;
    }
    return null;
  }

  static List<TileEntry> _directory(Uint8List bytes) {
    final reader = _VarintReader(bytes);
    final count = reader.next();
    final ids = List<int>.filled(count, 0), runs = List<int>.filled(count, 0);
    final lengths = List<int>.filled(count, 0), offsets = List<int>.filled(count, 0);
    var last = 0;
    for (var i = 0; i < count; i++) {
      last += reader.next();
      ids[i] = last;
    }
    for (var i = 0; i < count; i++) {
      runs[i] = reader.next();
    }
    for (var i = 0; i < count; i++) {
      lengths[i] = reader.next();
    }
    for (var i = 0; i < count; i++) {
      final v = reader.next();
      // 0 = subito dopo il precedente.
      offsets[i] = v == 0 && i > 0 ? offsets[i - 1] + lengths[i - 1] : v - 1;
    }
    return [for (var i = 0; i < count; i++) TileEntry(ids[i], offsets[i], lengths[i], runs[i])];
  }
}

/// Decomprime secondo il codice di compressione dell'intestazione (1 = nessuna, 2 = gzip).
Uint8List decompress(Uint8List bytes, int compression) => switch (compression) {
      PmTilesHeader.gzip => Uint8List.fromList(const GZipDecoder().decodeBytes(bytes)),
      0 || 1 => bytes,
      _ => throw UnsupportedError('Compressione $compression non supportata'),
    };

class _VarintReader {
  _VarintReader(this._bytes);

  final Uint8List _bytes;
  var _at = 0;

  int next() {
    // Moltiplicazioni invece di shift: sul web gli shift lavorano a 32 bit.
    var value = 0, factor = 1;
    while (true) {
      final b = _bytes[_at++];
      value += (b & 0x7f) * factor;
      if (b < 0x80) return value;
      factor *= 128;
    }
  }
}

/// Numerazione dei tile lungo la curva di Hilbert, livello per livello (come nella specifica PMTiles).
int zxyToTileId(int z, int x, int y) {
  var acc = 0;
  for (var i = 0; i < z; i++) {
    acc += math.pow(4, i).toInt();
  }
  final n = 1 << z;
  var tx = x, ty = y;
  for (var s = n >> 1; s > 0; s >>= 1) {
    final rx = (tx & s) > 0 ? 1 : 0;
    final ry = (ty & s) > 0 ? 1 : 0;
    acc += s * s * ((3 * rx) ^ ry);
    if (ry == 0) {
      if (rx == 1) {
        tx = n - 1 - tx;
        ty = n - 1 - ty;
      }
      final t = tx;
      tx = ty;
      ty = t;
    }
  }
  return acc;
}
