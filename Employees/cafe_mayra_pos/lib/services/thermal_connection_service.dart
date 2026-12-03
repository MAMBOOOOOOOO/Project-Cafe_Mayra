import 'dart:typed_data';
import 'thermal_connection_stub.dart'
    if (dart.library.js_interop) 'thermal_connection_web.dart' as impl;

enum ThermalConnectionType {
  none('Belum Terhubung'),
  bluetooth('Bluetooth'),
  cable('Kabel USB / Serial');

  const ThermalConnectionType(this.label);
  final String label;
}

class ThermalConnectionState {
  const ThermalConnectionState({
    this.type = ThermalConnectionType.none,
    this.deviceName = '',
    this.baudRate = 9600,
  });

  final ThermalConnectionType type;
  final String deviceName;
  final int baudRate;

  bool get isConnected => type != ThermalConnectionType.none;
}

class ThermalConnectionService {
  ThermalConnectionService._();

  static final ThermalConnectionService instance = ThermalConnectionService._();

  final state = impl.connectionStateNotifier;

  bool get isConnected => state.value.isConnected;
  bool get isBluetoothSupported => impl.isBluetoothSupported();
  bool get isCableSupported => impl.isCableSupported();

  Future<String> connectBluetooth() => impl.connectBluetooth();

  Future<String> connectCable({int baudRate = 9600}) =>
      impl.connectCable(baudRate: baudRate);

  Future<void> disconnect() => impl.disconnect();

  Future<bool> sendBytes(Uint8List bytes) => impl.sendBytes(bytes);
}
