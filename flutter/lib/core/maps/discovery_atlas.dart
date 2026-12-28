import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/maps/landmark_feed.dart';
import 'package:yalla_5roga/core/maps/landmark_layout.dart';

String _normalize(String value) => value
    .toLowerCase()
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r"[\sـًٌٍَُِّْ’'.,-]"), '');

sealed class AtlasEntry {
  AtlasEntry(this.id, this.en, this.ar, this.parent, this.aliases)
    : terms = [
        en,
        ar,
        ...aliases.split('|'),
      ].map(_normalize).where((v) => v.isNotEmpty).toSet();
  final String id, en, ar, parent;
  final Set<String> terms;
  final String aliases;
  Iterable<String> get names => [en, ar, ...aliases.split('|')];
  String label(String language) => language == 'ar' ? ar : en;
  LatLng get point;
}

class AtlasRegion extends AtlasEntry {
  AtlasRegion(List row)
    : kind = row[4],
      box = List<num>.from(row[5]),
      point = LatLng(
        (row[7][1] as num).toDouble(),
        (row[7][0] as num).toDouble(),
      ),
      super(row[0], row[1], row[2], row[3], (row[6] as List).join('|'));
  final String kind;
  final List<num> box;
  bool get governorate => kind == 'governorate';
  List<LatLng> get corners => [
    LatLng(box[1].toDouble(), box[0].toDouble()),
    LatLng(box[3].toDouble(), box[2].toDouble()),
  ];
  @override
  final LatLng point;
}

class Landmark extends AtlasEntry {
  Landmark(List row)
    : placeId = row[0],
      art = row[4],
      point = LatLng((row[5] as num).toDouble(), (row[6] as num).toDouble()),
      super(row[0] ?? 'reference:${row[4]}', row[1], row[2], row[3], row[7]);
  final String? placeId;
  final String art;
  @override
  final LatLng point;
  String get asset => 'assets/map/landmarks/$art.png';
}

class DiscoveryAtlas {
  DiscoveryAtlas.fromJson(Map<String, dynamic> json)
    : regions = {
        for (final List row in json['regions'])
          row[0] as String: AtlasRegion(row),
      },
      landmarks = Map.fromEntries(
        (json['landmarks'] as List)
            .cast<List>()
            .map(Landmark.new)
            .map((s) => MapEntry(s.id, s)),
      );

  final Map<String, AtlasRegion> regions;
  final Map<String, Landmark> landmarks;
  static DiscoveryAtlas parse(String raw) =>
      DiscoveryAtlas.fromJson(jsonDecode(raw));
  static final Future<DiscoveryAtlas> shared = _load();
  late final anchors = LandmarkLayout.solve({
    for (final site in landmarks.values) site.id: site.point,
  });

  static Future<DiscoveryAtlas> _load() async {
    final raw = await rootBundle.loadString('assets/map/landmarks/atlas.json');
    final extra = await LandmarkFeed.cached();
    return compute(_prepare, (raw, extra));
  }

  static DiscoveryAtlas _prepare((String, List<List>) input) {
    final atlas = parse(input.$1);
    final available = atlas.landmarks.values.map((s) => s.art).toSet();
    for (final row in input.$2) {
      final region = atlas.regions[row[3]];
      if (region == null || atlas.landmarks.containsKey(row[0])) continue;
      final box = region.box;
      if (row[6] < box[0] ||
          row[6] > box[2] ||
          row[5] < box[1] ||
          row[5] > box[3]) {
        continue;
      }
      if (!available.contains(row[4])) row[4] = 'museum';
      final site = Landmark(row);
      atlas.landmarks[site.id] = site;
    }
    // Complete the collision pass on the parsing isolate.
    atlas.anchors;
    return atlas;
  }

  String contextFor(AtlasEntry entry, String language) {
    final parent = regions[entry.parent];
    final governorate = regions[parent?.parent];
    return [
      if (parent != null) parent.label(language),
      if (governorate != null) governorate.label(language),
    ].join(language == 'ar' ? '، ' : ', ');
  }

  AtlasRegion? nativeMatch(Map properties, LatLng tap) {
    final labels = {
      for (final k in ['name', 'name:ar', 'name_ar', 'name:en', 'name_en'])
        if (properties[k] is String) _normalize(properties[k]),
    };
    final matches = regions.values.where((region) {
      final box = region.box;
      return !region.governorate &&
          tap.longitude >= box[0] &&
          tap.longitude <= box[2] &&
          tap.latitude >= box[1] &&
          tap.latitude <= box[3] &&
          region.terms.any(labels.contains);
    }).toList();
    return matches.length == 1 ? matches.single : null;
  }

  List<AtlasEntry> search(String query, {int limit = 8}) {
    final term = _normalize(query);
    if (term.length < 2) return [];
    final exact = <AtlasEntry>[],
        prefix = <AtlasEntry>[],
        partial = <AtlasEntry>[];
    for (final item in [...landmarks.values, ...regions.values]) {
      if (item.terms.contains(term)) {
        exact.add(item);
      } else if (item.terms.any((s) => s.startsWith(term))) {
        prefix.add(item);
      } else if (item.terms.any((s) => s.contains(term))) {
        partial.add(item);
      }
    }
    return [...exact, ...prefix, ...partial].take(limit).toList();
  }
}
