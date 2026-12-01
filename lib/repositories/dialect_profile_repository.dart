import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/dialect_profile.dart';

class DialectProfileRepository {
  static const String _storageKey = 'majoong_dialect_profile_v1';
  static const int _maxStoredExpressions = 15;

  Future<DialectProfile> loadProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) {
        return DialectProfile.empty();
      }
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return DialectProfile.fromJson(decoded);
    } catch (_) {
      return DialectProfile.empty();
    }
  }

  Future<DialectProfile> recordDialectObservation({
    required DialectRegion region,
    String? expression,
  }) async {
    final current = await loadProfile();
    if (region == DialectRegion.standard) {
      return current;
    }

    final nextCounts = Map<DialectRegion, int>.from(current.regionCounts);
    final updatedCount = (nextCounts[region] ?? 0) + 1;
    nextCounts[region] = updatedCount;

    final nextExpressions = <DialectRegion, List<String>>{
      for (final entry in current.learnedExpressions.entries)
        entry.key: List<String>.from(entry.value),
    };

    final cleanedExpr = expression?.trim() ?? '';
    if (cleanedExpr.isNotEmpty) {
      final list = nextExpressions.putIfAbsent(region, () => <String>[]);
      if (!list.contains(cleanedExpr)) {
        list.add(cleanedExpr);
        if (list.length > _maxStoredExpressions) {
          list.removeAt(0);
        }
      }
    }

    int totalDialectCount = 0;
    for (final entry in nextCounts.entries) {
      if (entry.key == DialectRegion.standard) continue;
      totalDialectCount += entry.value;
    }

    final dominanceRatio =
    totalDialectCount == 0 ? 0.0 : updatedCount / totalDialectCount;

    DialectRegion? nextLocked = current.lockedRegion;
    if (nextLocked == null &&
        updatedCount >= DialectProfile.activationThreshold &&
        dominanceRatio >= DialectProfile.minDominanceRatio) {
      nextLocked = region;
    }

    final updated = DialectProfile(
      regionCounts: nextCounts,
      lockedRegion: nextLocked,
      learnedExpressions: nextExpressions,
    );

    await _saveProfile(updated);
    return updated;
  }

  Future<DialectProfile> resetProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
    } catch (_) {}
    return DialectProfile.empty();
  }

  Future<void> _saveProfile(DialectProfile profile) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(profile.toJson()));
    } catch (_) {}
  }
}