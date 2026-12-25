import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

class LogoImageHelper {
  LogoImageHelper._();

  static final LinkedHashMap<String, Uint8List> _fileCache =
      LinkedHashMap<String, Uint8List>();
  static const int _maxCacheEntries = 8;

  /// Removes uniform light/off-white exterior backgrounds via edge flood-fill,
  /// crops tightly to the visible mark, and downscales overly large images.
  static Uint8List trimAndNormalizeLogo(
    Uint8List rawBytes, {
    int maxDimension = 900,
    int padding = 2,
  }) {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return rawBytes;

    final image = decoded.numChannels == 4
        ? decoded
        : decoded.convert(numChannels: 4);
    final width = image.width;
    final height = image.height;
    if (width < 4 || height < 4) return rawBytes;

    final corners = [
      image.getPixel(0, 0),
      image.getPixel(width - 1, 0),
      image.getPixel(0, height - 1),
      image.getPixel(width - 1, height - 1),
    ];

    var lightOrTransparentCorners = 0;
    var sumR = 0.0;
    var sumG = 0.0;
    var sumB = 0.0;
    var lightCount = 0;

    for (final c in corners) {
      final r = c.r.toInt();
      final g = c.g.toInt();
      final b = c.b.toInt();
      final a = c.a.toInt();
      if (a < 20) {
        lightOrTransparentCorners++;
      } else {
        final maxCh = math.max(r, math.max(g, b));
        final minCh = math.min(r, math.min(g, b));
        if (r >= 210 && g >= 210 && b >= 210 && (maxCh - minCh) <= 32) {
          lightOrTransparentCorners++;
          sumR += r;
          sumG += g;
          sumB += b;
          lightCount++;
        }
      }
    }

    if (lightOrTransparentCorners >= 3 && lightCount > 0) {
      final bgR = (sumR / lightCount).round();
      final bgG = (sumG / lightCount).round();
      final bgB = (sumB / lightCount).round();

      final totalPixels = width * height;
      final visited = Uint8List(totalPixels);
      final queue = Int32List(totalPixels);
      var head = 0;
      var tail = 0;

      bool isBgPixel(int x, int y) {
        final p = image.getPixel(x, y);
        final a = p.a.toInt();
        if (a < 20) return true;
        final r = p.r.toInt();
        final g = p.g.toInt();
        final b = p.b.toInt();
        return r >= 195 &&
            g >= 195 &&
            b >= 195 &&
            (r - bgR).abs() <= 36 &&
            (g - bgG).abs() <= 36 &&
            (b - bgB).abs() <= 36;
      }

      void tryEnqueue(int x, int y) {
        if (x < 0 || x >= width || y < 0 || y >= height) return;
        final idx = y * width + x;
        if (visited[idx] != 0) return;
        visited[idx] = 1;
        if (isBgPixel(x, y)) {
          image.setPixelRgba(x, y, 0, 0, 0, 0);
          queue[tail++] = idx;
        }
      }

      for (var x = 0; x < width; x++) {
        tryEnqueue(x, 0);
        tryEnqueue(x, height - 1);
      }
      for (var y = 1; y < height - 1; y++) {
        tryEnqueue(0, y);
        tryEnqueue(width - 1, y);
      }

      while (head < tail) {
        final idx = queue[head++];
        final x = idx % width;
        final y = idx ~/ width;
        tryEnqueue(x - 1, y);
        tryEnqueue(x + 1, y);
        tryEnqueue(x, y - 1);
        tryEnqueue(x, y + 1);
      }
    }

    var minX = width;
    var minY = height;
    var maxX = -1;
    var maxY = -1;

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (image.getPixel(x, y).a >= 24) {
          if (x < minX) minX = x;
          if (y < minY) minY = y;
          if (x > maxX) maxX = x;
          if (y > maxY) maxY = y;
        }
      }
    }

    var result = image;
    if (maxX >= minX && maxY >= minY) {
      final cropWidth = maxX - minX + 1;
      final cropHeight = maxY - minY + 1;
      if (cropWidth >= 4 && cropHeight >= 4) {
        final x0 = math.max(0, minX - padding);
        final y0 = math.max(0, minY - padding);
        final x1 = math.min(width - 1, maxX + padding);
        final y1 = math.min(height - 1, maxY + padding);
        result = img.copyCrop(
          image,
          x: x0,
          y: y0,
          width: x1 - x0 + 1,
          height: y1 - y0 + 1,
        );
      }
    }

    final longest = math.max(result.width, result.height);
    if (longest > maxDimension) {
      if (result.width >= result.height) {
        result = img.copyResize(
          result,
          width: maxDimension,
          interpolation: img.Interpolation.average,
        );
      } else {
        result = img.copyResize(
          result,
          height: maxDimension,
          interpolation: img.Interpolation.average,
        );
      }
    }

    return Uint8List.fromList(img.encodePng(result));
  }

  /// Loads and normalizes a logo file from disk with a small in-memory cache
  /// keyed by path, modified time, and byte size.
  static Future<Uint8List?> loadTrimmedFile(String path) async {
    final cleanPath = path.trim();
    if (cleanPath.isEmpty) return null;
    try {
      final file = File(cleanPath);
      if (!await file.exists()) return null;
      final stat = await file.stat();
      final key =
          '$cleanPath|${stat.modified.microsecondsSinceEpoch}|${stat.size}';
      final cached = _fileCache.remove(key);
      if (cached != null) {
        _fileCache[key] = cached;
        return cached;
      }
      final rawBytes = await file.readAsBytes();
      if (rawBytes.isEmpty) return null;
      final normalized = trimAndNormalizeLogo(rawBytes);
      _putCache(key, normalized);
      return normalized;
    } on Object {
      return null;
    }
  }

  /// Synchronous variant for callers that must return immediately.
  static Uint8List? loadTrimmedFileSync(String path) {
    final cleanPath = path.trim();
    if (cleanPath.isEmpty) return null;
    try {
      final file = File(cleanPath);
      if (!file.existsSync()) return null;
      final stat = file.statSync();
      final key =
          '$cleanPath|${stat.modified.microsecondsSinceEpoch}|${stat.size}';
      final cached = _fileCache.remove(key);
      if (cached != null) {
        _fileCache[key] = cached;
        return cached;
      }
      final rawBytes = file.readAsBytesSync();
      if (rawBytes.isEmpty) return null;
      final normalized = trimAndNormalizeLogo(rawBytes);
      _putCache(key, normalized);
      return normalized;
    } on Object {
      return null;
    }
  }

  static void clearCache() => _fileCache.clear();

  static void _putCache(String key, Uint8List bytes) {
    _fileCache[key] = bytes;
    while (_fileCache.length > _maxCacheEntries) {
      _fileCache.remove(_fileCache.keys.first);
    }
  }
}
