import 'dart:convert';
import 'dart:typed_data';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'report_downloader_stub.dart'
    if (dart.library.js_interop) 'report_downloader_web.dart';

class SettingsBackupService {
  static Object? _jsonEncodable(Object? value) {
    if (value is Timestamp) {
      return value.toDate().toIso8601String();
    }
    if (value is DateTime) {
      return value.toIso8601String();
    }
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), _jsonEncodable(v)));
    }
    if (value is List) {
      return value.map(_jsonEncodable).toList();
    }
    return value;
  }

  static String buildBackupJson({
    required CafeSettings settings,
    List<OrderModel> orders = const [],
    List<MenuItemModel> menus = const [],
    List<InventoryItem> inventory = const [],
    List<PromoModel> promos = const [],
    List<ShiftModel> shifts = const [],
  }) {
    final payload = {
      'exported_at': DateTime.now().toIso8601String(),
      'app': 'Cafe Mayra POS',
      'settings': _jsonEncodable(settings.toMap()),
      'menus': menus.map((m) => _jsonEncodable(m.toMap())).toList(),
      'inventory': inventory.map((i) => _jsonEncodable(i.toMap())).toList(),
      'promos': promos.map((p) => _jsonEncodable(p.toMap())).toList(),
      'orders': orders.map((o) => _jsonEncodable(o.toMap())).toList(),
      'shifts': shifts.map((s) => _jsonEncodable(s.toMap())).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static String downloadBackupJson({
    required CafeSettings settings,
    List<OrderModel> orders = const [],
    List<MenuItemModel> menus = const [],
    List<InventoryItem> inventory = const [],
    List<PromoModel> promos = const [],
    List<ShiftModel> shifts = const [],
  }) {
    final jsonText = buildBackupJson(
      settings: settings,
      orders: orders,
      menus: menus,
      inventory: inventory,
      promos: promos,
      shifts: shifts,
    );
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final filename = 'cafe_mayra_backup_$stamp.json';
    downloadBytesAsFile(
      Uint8List.fromList(utf8.encode(jsonText)),
      filename,
      'application/json',
    );
    return filename;
  }
}
