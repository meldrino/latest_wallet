// lib/services/address_book_service.dart
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class AddressBookService {
  static const String _key = 'address_book';

  // Pre-seeded known addresses
  static const Map<String, String> _knownAddresses = {
    // Nano faucets
    'nano_3hua3dzbwidkkj143oodkpjkppoez5np9ekzpnnz6r18o79jrfno5x4mrdnz': 'Nano Faucet (nanodrop.io)',
    'nano_1iuz18n4g4wfp9gf7p1o8qteaudiqqqasro13hx59hy8h8b8po1bxo3gbqb': 'Nano Faucet (freenanofaucet.com)',
    'nano_3jwrszth46rk1mu7rmb4rhm54us8yg1gw3ipodqzt6m9sqp8mg9juckjss3': 'Nano Faucet (nanocafe.cc)',
    // Banano faucets
    'ban_1cake36ua5aqcq1c5i3dg7k8xtosw7r9r7qbbf5j15sk75cj9yglrzc1th': 'BananoCake Faucet',
    'ban_1faucet65w61eyn1eo6dtfbygpf1srs3fo9qgnfqkfxb4spcoh1ohx7a7d4': 'Banano Faucet',
    // Nanswap exchange
    'nano_3qb1qckpady6njewfotrdrcabreao9ewxp5bduabiz1zktspxwojnfqfbsxq': 'Nanswap Exchange',
  };

  Map<String, String> _entries = {};
  bool _loaded = false;

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      _entries = Map<String, String>.from(jsonDecode(raw));
    }
    _loaded = true;
  }

  Future<Map<String, String>> getAll() async {
    await _ensureLoaded();
    // Merge known addresses with user entries, user entries take priority
    return {..._knownAddresses, ..._entries};
  }

  Future<String?> getLabel(String address) async {
    await _ensureLoaded();
    return _entries[address] ?? _knownAddresses[address];
  }

  Future<void> setLabel(String address, String label) async {
    await _ensureLoaded();
    _entries[address] = label;
    await _save();
  }

  Future<void> removeLabel(String address) async {
    await _ensureLoaded();
    _entries.remove(address);
    await _save();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_entries));
  }
}
