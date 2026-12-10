import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/gk_fact_model.dart';
import '../../../core/utils/app_config.dart';
import 'package:home_widget/home_widget.dart';
import 'dart:math';

class GkService {
  static const _cacheKey        = 'gk_of_day_index';
  static const _cacheDateKey    = 'gk_of_day_date';
  static const _factsKey        = 'gk_facts_cache';
  static const _factsCacheDateKey = 'gk_facts_cache_date';

  static List<GkFactModel>? _allFacts;

  // ── Load facts — Supabase first, local JSON as fallback ──────────────────
  Future<List<GkFactModel>> _loadFacts() async {
    if (_allFacts != null) return _allFacts!;

    // Try Supabase
    try {
      final remote = await _fetchFromSupabase();
      if (remote.isNotEmpty) {
        _allFacts = remote;
        return _allFacts!;
      }
    } catch (e) {
      print('Supabase fetch error: $e');
    }

    // Fallback to local JSON asset
    try {
      final raw = await rootBundle.loadString('assets/data/gk_facts.json');
      final list = jsonDecode(raw) as List;
      _allFacts = list.map((e) => GkFactModel.fromJson(e)).toList();
      print('GK loaded from local asset: ${_allFacts!.length} facts');
      return _allFacts!;
    } catch (e) {
      print('Local GK load error: $e');
      return [];
    }
  }

  Future<List<GkFactModel>> _fetchFromSupabase() async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/gk_facts?select=id,category,fact&active=eq.true&order=id.asc',
    );

    final response = await http.get(uri, headers: {
      'apikey': AppConfig.supabaseAnonKey,
      'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
    }).timeout(const Duration(seconds: 10));

    if (response.statusCode != 200) {
      throw Exception('Supabase HTTP ${response.statusCode}');
    }

    final list = jsonDecode(response.body) as List;
    final facts = list.map((e) => GkFactModel.fromJson(e)).toList();
    print('GK loaded from Supabase: ${facts.length} facts');
    return facts;
  }

    static const _monthNames = [
    'january', 'february', 'march', 'april', 'may', 'june',
    'july', 'august', 'september', 'october', 'november', 'december',
  ];

  /// Returns (month, day) if [text] starts with a calendar date such as
  /// "July 22 ...", "Sep 5 ..." or "22 July ...", otherwise null.
  ({int month, int day})? _parseLeadingDate(String text) {
    final t = text.trim();

    int? monthOf(String word) {
      final w = word.toLowerCase();
      if (w.length < 3) return null;
      for (var i = 0; i < 12; i++) {
        if (_monthNames[i].startsWith(w)) return i + 1;
      }
      return null;
    }

    // "July 22 ..." / "Sep 5 ..."
    final a = RegExp(r'^([A-Za-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?\b')
        .firstMatch(t);
    if (a != null) {
      final m = monthOf(a.group(1)!);
      final d = int.parse(a.group(2)!);
      if (m != null && d >= 1 && d <= 31) return (month: m, day: d);
    }

    // "22 July ..." / "22nd July ..."
    final b = RegExp(r'^(\d{1,2})(?:st|nd|rd|th)?\s+([A-Za-z]{3,9})\b')
        .firstMatch(t);
    if (b != null) {
      final m = monthOf(b.group(2)!);
      final d = int.parse(b.group(1)!);
      if (m != null && d >= 1 && d <= 31) return (month: m, day: d);
    }
    return null;
  }

  /// Picks today's fact index: a date-matched fact if one exists,
  /// otherwise a date-seeded random pick from the general pool.
  int _pickIndexForToday(List<GkFactModel> facts, DateTime now) {
    final todayMatches = <int>[];
    final general = <int>[];
    var keyed = 0, unparsed = 0;

    for (var i = 0; i < facts.length; i++) {
      final f = facts[i];
      if (f.category != 'dates') {
        general.add(i);
        continue;
      }
      final d = _parseLeadingDate(f.fact);
      if (d == null) {
        unparsed++;
        general.add(i); // no date found, so treat as a normal fact
      } else {
        keyed++;
        if (d.month == now.month && d.day == now.day) todayMatches.add(i);
        // date-keyed facts for other days are skipped
      }
    }

    print('GK pick: total=${facts.length} general=${general.length} '
        'dateKeyed=$keyed dateUnparsed=$unparsed '
        'matchesToday=${todayMatches.length}');

    final rng = Random(now.year * 10000 + now.month * 100 + now.day);

    if (todayMatches.isNotEmpty) {
      final idx = todayMatches[rng.nextInt(todayMatches.length)];
      print('GK pick: date-matched fact id=${facts[idx].id}');
      return idx;
    }

    final pool = general.isNotEmpty
        ? general
        : List<int>.generate(facts.length, (i) => i);
    final idx = pool[rng.nextInt(pool.length)];
    print('GK pick: random fact id=${facts[idx].id} '
        'category=${facts[idx].category}');
    return idx;
  }

  // ── Fact of the Day ───────────────────────────────────────────────────────
  Future<GkFactModel?> getFactOfDay() async {
    final facts = await _loadFacts();
    if (facts.isEmpty) return null;

    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final cachedDate = prefs.getString(_cacheDateKey);
    final cachedIndex = prefs.getInt(_cacheKey);

    if (cachedDate == today && cachedIndex != null) {
      final fact = facts[cachedIndex % facts.length];
      await _pushToWidget(fact);
      return fact;
    }

    final index = _pickIndexForToday(facts, DateTime.now());

    await prefs.setString(_cacheDateKey, today);
    await prefs.setInt(_cacheKey, index);
    await _pushToWidget(facts[index]);
    return facts[index];
  }

  Future<bool> updateFact(int id, String updatedFact, String updatedCategory) async {
    try {
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/gk_facts?id=eq.$id',
      );

      final response = await http.patch(
        uri,
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
          'Content-Type': 'application/json',
          'Prefer': 'return=representation',
        },
        body: jsonEncode({
        'fact': updatedFact,
        'category': updatedCategory,
      }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 || response.statusCode == 204) {
        // Invalidate in-memory cache so next load fetches fresh from Supabase
        _allFacts = null;
        print('GK fact updated successfully: id=$id');
        return true;
      } else {
        print('Supabase PATCH error: ${response.statusCode} — ${response.body}');
        return false;
      }
    } catch (e) {
      print('updateFact error: $e');
      return false;
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  Future<List<GkFactModel>> getFactsForCategory(String category) async {
    final facts = await _loadFacts();
    return facts.where((f) => f.category == category).toList();
  }

  Future<int> getTotalCount() async {
    final facts = await _loadFacts();
    return facts.length;
  }

  // ── Widget push ───────────────────────────────────────────────────────────
  Future<void> _pushToWidget(GkFactModel fact) async {
    try {
      const categoryEmojis = {
        'positions':     '🏛️',
        'history':       '📜',
        'science':       '🔬',
        'sports':        '⚽',
        'organisations': '🌐',
        'schemes':       '📋',
        'dates':         '📅',
        'currency':      '💰',
        'indexes':       '📊',
        'discoverers':   '💡',
        'geography':     '🗺️',
        'politics':      '🗳️',
        'authors':       '✍️',
        'miscellaneous': '🎲',
      };
      final emoji = categoryEmojis[fact.category] ?? '🎲';
      await HomeWidget.saveWidgetData('gk_of_day_fact', fact.fact);
      await HomeWidget.saveWidgetData(
          'gk_of_day_category', '$emoji ${fact.category.toUpperCase()}');
      await HomeWidget.updateWidget(androidName: 'GkOfDayWidget');
    } catch (e) {
      print('GK widget push error: $e');
    }
  }
}