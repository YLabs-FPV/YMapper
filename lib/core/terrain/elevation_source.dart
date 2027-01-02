import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:latlong2/latlong.dart';

/// Looks up ground elevations
abstract class ElevationSource {
  /// Elevation of each position in meters. Throws if any can't be looked up.
  Future<List<double>> elevations(List<LatLng> positions);
}

/// The free Terrain Tiles dataset on AWS, which needs no API key.
///
/// Each pixel of a tile encodes an elevation in the "Terrarium" format.
/// https://registry.opendata.aws/terrain-tiles
class TerrainTiles implements ElevationSource {
  static const _size = 256;

  /// A pixel is at most 19 m, which is already finer than most of the data
  static const _zoom = 13;

  /// Returns the PNG file of a tile
  final Future<Uint8List> Function(int zoom, int x, int y) fetchTile;

  /// RGBA pixels of the tiles loaded so far
  final Map<(int, int), Uint8List> _tiles = {};

  TerrainTiles({this.fetchTile = _download});

  static Future<Uint8List> _download(int zoom, int x, int y) async {
    final response = await Dio(BaseOptions(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 20),
            responseType: ResponseType.bytes))
        .get<List<int>>(
            "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/$zoom/$x/$y.png");
    return Uint8List.fromList(response.data!);
  }

  @override
  Future<List<double>> elevations(List<LatLng> positions) async {
    return [for (final position in positions) await _elevation(position)];
  }

  /// Interpolates between the four closest pixels
  Future<double> _elevation(LatLng position) async {
    const worldSize = _size * (1 << _zoom);
    final latitude = position.latitude.clamp(-85.0, 85.0) * pi / 180;
    final x = (position.longitude + 180) / 360 * worldSize - 0.5;
    final y = (1 - log(tan(latitude) + 1 / cos(latitude)) / pi) /
            2 *
            worldSize -
        0.5;
    final left = x.floor();
    final top = y.floor();
    final dx = x - left;
    final dy = y - top;

    final topLeft = await _pixel(left, top);
    final topRight = await _pixel(left + 1, top);
    final bottomLeft = await _pixel(left, top + 1);
    final bottomRight = await _pixel(left + 1, top + 1);

    return (topLeft * (1 - dx) + topRight * dx) * (1 - dy) +
        (bottomLeft * (1 - dx) + bottomRight * dx) * dy;
  }

  Future<double> _pixel(int x, int y) async {
    const worldSize = _size * (1 << _zoom);
    final column = x % worldSize;
    final row = y.clamp(0, worldSize - 1);
    final key = (column ~/ _size, row ~/ _size);
    final pixels = _tiles[key] ??= await _load(key.$1, key.$2);
    final offset = ((row % _size) * _size + column % _size) * 4;
    return pixels[offset] * 256 +
        pixels[offset + 1] +
        pixels[offset + 2] / 256 -
        32768;
  }

  Future<Uint8List> _load(int x, int y) async {
    final codec = await ui.instantiateImageCodec(await fetchTile(_zoom, x, y));
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    codec.dispose();
    return data!.buffer.asUint8List();
  }
}
