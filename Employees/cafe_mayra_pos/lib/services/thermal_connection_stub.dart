import 'package:flutter/foundation.dart';
import 'thermal_connection_service.dart';

final ValueNotifier<ThermalConnectionState> connectionStateNotifier =
    ValueNotifier<ThermalConnectionState>(const ThermalConnectionState());

bool isBluetoothSupported() => false;

bool isCableSupported() => false;

Future<String> connectBluetooth() async {
  throw StateError(
    'Koneksi Bluetooth printer hanya tersedia saat dijalankan di browser yang mendukung Web Bluetooth (Chrome/Edge).',
  );
}

Future<String> connectCable({int baudRate = 9600}) async {
  throw StateError(
    'Koneksi printer kabel USB/Serial hanya tersedia saat dijalankan di browser yang mendukung Web Serial (Chrome/Edge desktop).',
  );
}

Future<void> disconnect() async {
  connectionStateNotifier.value = const ThermalConnectionState();
}

Future<bool> sendBytes(Uint8List bytes) async => false;
