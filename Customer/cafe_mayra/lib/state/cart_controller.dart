import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/foundation.dart';

class CartController extends ChangeNotifier {
  final List<OrderItem> _items = [];
  ServiceType _serviceType = ServiceType.takeaway;
  String _orderNote = '';

  List<OrderItem> get items => List.unmodifiable(_items);
  ServiceType get serviceType => _serviceType;
  String get orderNote => _orderNote;

  bool get isEmpty => _items.isEmpty;
  int get totalCount => _items.fold(0, (sum, e) => sum + e.qty);
  double get subtotal => _items.fold(0, (sum, e) => sum + e.subtotal);

  void addItem(OrderItem newItem) {
    final idx = _items.indexWhere((e) => e.hasSameCustomization(newItem));
    if (idx >= 0) {
      final existing = _items[idx];
      _items[idx] = existing.copyWith(qty: existing.qty + newItem.qty);
    } else {
      _items.add(newItem);
    }
    notifyListeners();
  }

  void incrementAt(int index) {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];
    _items[index] = item.copyWith(qty: item.qty + 1);
    notifyListeners();
  }

  void decrementAt(int index) {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];
    if (item.qty <= 1) {
      _items.removeAt(index);
    } else {
      _items[index] = item.copyWith(qty: item.qty - 1);
    }
    notifyListeners();
  }

  void removeAt(int index) {
    if (index < 0 || index >= _items.length) return;
    _items.removeAt(index);
    notifyListeners();
  }

  void setServiceType(ServiceType type) {
    _serviceType = type;
    notifyListeners();
  }

  void setOrderNote(String value) {
    _orderNote = value;
    notifyListeners();
  }

  void clear() {
    _items.clear();
    _orderNote = '';
    notifyListeners();
  }
}
