import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class FavoritePlacesData {
  const FavoritePlacesData({
    this.visitCounts = const {},
    this.pinnedPlaceIds = const {},
  });

  final Map<String, int> visitCounts;
  final Set<String> pinnedPlaceIds;

  FavoritePlacesData copyWith({
    Map<String, int>? visitCounts,
    Set<String>? pinnedPlaceIds,
  }) {
    return FavoritePlacesData(
      visitCounts: visitCounts ?? this.visitCounts,
      pinnedPlaceIds: pinnedPlaceIds ?? this.pinnedPlaceIds,
    );
  }
}

/// Persists each student's most-visited places and manually starred favorites on-device.
class FavoritePlacesStore {
  FavoritePlacesStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _storageKey = 'fud_student_favorite_places_v1';
  final FlutterSecureStorage _storage;
  FavoritePlacesData _cache = const FavoritePlacesData();

  Future<FavoritePlacesData> load() async {
    try {
      final raw = await _storage.read(key: _storageKey);
      if (raw == null || raw.isEmpty) return _cache;
      final parsed = jsonDecode(raw) as Map<String, dynamic>;
      final visitsRaw = parsed['visits'] as Map<String, dynamic>? ?? const {};
      final pinnedRaw = parsed['pinned'] as List<dynamic>? ?? const [];
      _cache = FavoritePlacesData(
        visitCounts: {
          for (final entry in visitsRaw.entries)
            if (entry.value is num) entry.key: (entry.value as num).toInt(),
        },
        pinnedPlaceIds: pinnedRaw.map((e) => e.toString()).toSet(),
      );
      return _cache;
    } catch (_) {
      return _cache;
    }
  }

  Future<FavoritePlacesData> recordVisit(String placeId) async {
    final nextVisits = Map<String, int>.from(_cache.visitCounts);
    nextVisits[placeId] = (nextVisits[placeId] ?? 0) + 1;
    _cache = _cache.copyWith(visitCounts: nextVisits);
    await _persist();
    return _cache;
  }

  Future<FavoritePlacesData> togglePin(String placeId) async {
    final nextPinned = Set<String>.from(_cache.pinnedPlaceIds);
    if (nextPinned.contains(placeId)) {
      nextPinned.remove(placeId);
    } else {
      nextPinned.add(placeId);
    }
    _cache = _cache.copyWith(pinnedPlaceIds: nextPinned);
    await _persist();
    return _cache;
  }

  Future<void> _persist() async {
    try {
      await _storage.write(
        key: _storageKey,
        value: jsonEncode({
          'visits': _cache.visitCounts,
          'pinned': _cache.pinnedPlaceIds.toList(),
        }),
      );
    } catch (_) {
      // Gracefully keep in-memory cache in headless tests
    }
  }
}

final favoritePlacesStoreProvider = Provider<FavoritePlacesStore>((ref) {
  return FavoritePlacesStore();
});
