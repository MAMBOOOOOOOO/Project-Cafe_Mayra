import 'dart:js_interop';
import 'package:flutter/foundation.dart';
import 'thermal_connection_service.dart';

@JS('navigator')
external _JsNavigator get _navigator;

extension type _JsNavigator(JSObject _) implements JSObject {
  external _JsBluetooth? get bluetooth;
  external _JsSerial? get serial;
}

extension type _JsBluetooth(JSObject _) implements JSObject {
  external JSPromise<_JsBluetoothDevice> requestDevice(JSObject options);
}

extension type _JsBluetoothDevice(JSObject _) implements JSObject {
  external String? get name;
  external _JsBluetoothGatt? get gatt;
}

extension type _JsBluetoothGatt(JSObject _) implements JSObject {
  external bool get connected;
  external JSPromise<_JsBluetoothGattServer> connect();
  external void disconnect();
}

extension type _JsBluetoothGattServer(JSObject _) implements JSObject {
  external JSPromise<JSArray<_JsBluetoothService>> getPrimaryServices();
}

extension type _JsBluetoothService(JSObject _) implements JSObject {
  external JSPromise<JSArray<_JsBluetoothCharacteristic>> getCharacteristics();
}

extension type _JsBluetoothCharacteristic(JSObject _) implements JSObject {
  external _JsCharacteristicProperties get properties;
  external JSPromise<JSAny?> writeValueWithResponse(JSUint8Array value);
  external JSPromise<JSAny?> writeValueWithoutResponse(JSUint8Array value);
  external JSPromise<JSAny?> writeValue(JSUint8Array value);
}

extension type _JsCharacteristicProperties(JSObject _) implements JSObject {
  external bool get write;
  external bool get writeWithoutResponse;
}

extension type _JsSerial(JSObject _) implements JSObject {
  external JSPromise<_JsSerialPort> requestPort();
}

extension type _JsSerialPort(JSObject _) implements JSObject {
  external _JsWritableStream? get writable;
  external JSPromise<JSAny?> open(JSObject options);
  external JSPromise<JSAny?> close();
}

extension type _JsWritableStream(JSObject _) implements JSObject {
  external _JsWritableStreamWriter getWriter();
}

extension type _JsWritableStreamWriter(JSObject _) implements JSObject {
  external JSPromise<JSAny?> write(JSUint8Array chunk);
  external void releaseLock();
}

@JS('Object.assign')
external JSObject _jsObjectAssign(JSObject target, JSObject source);

final ValueNotifier<ThermalConnectionState> connectionStateNotifier =
    ValueNotifier<ThermalConnectionState>(const ThermalConnectionState());

_JsBluetoothDevice? _btDevice;
_JsBluetoothCharacteristic? _btChar;
_JsSerialPort? _serialPort;

bool isBluetoothSupported() {
  try {
    return _navigator.bluetooth != null;
  } catch (_) {
    return false;
  }
}

bool isCableSupported() {
  try {
    return _navigator.serial != null;
  } catch (_) {
    return false;
  }
}

Future<String> connectBluetooth() async {
  final bt = _navigator.bluetooth;
  if (bt == null) {
    throw StateError(
      'Browser ini tidak mendukung Web Bluetooth. Gunakan Chrome/Edge melalui HTTPS atau localhost.',
    );
  }
  await disconnect();

  final options = <String, Object?>{
    'acceptAllDevices': true,
    'optionalServices': const <String>[
      '000018f0-0000-1000-8000-00805f9b34fb',
      '0000ff00-0000-1000-8000-00805f9b34fb',
      'e7810a71-73ae-499d-8c15-faa9aef0c3f2',
      '49535343-fe7d-4ae5-8fa9-9fafd205e455',
    ],
  }.jsify() as JSObject;

  try {
    final device = await bt.requestDevice(options).toDart;
    final gatt = device.gatt;
    if (gatt == null) {
      throw StateError('Perangkat Bluetooth tidak memiliki layanan GATT printer.');
    }
    final server = await gatt.connect().toDart;
    final services = (await server.getPrimaryServices().toDart).toDart;
    _JsBluetoothCharacteristic? writableChar;
    for (final svc in services) {
      final chars = (await svc.getCharacteristics().toDart).toDart;
      for (final ch in chars) {
        if (ch.properties.writeWithoutResponse || ch.properties.write) {
          writableChar = ch;
          break;
        }
      }
      if (writableChar != null) break;
    }
    if (writableChar == null) {
      try {
        gatt.disconnect();
      } catch (_) {}
      throw StateError(
        'Printer Bluetooth tidak menyediakan characteristic tulis ESC/POS yang kompatibel.',
      );
    }

    _btDevice = device;
    _btChar = writableChar;
    final label = (device.name ?? '').trim().isNotEmpty
        ? device.name!.trim()
        : 'Printer Bluetooth Thermal';
    connectionStateNotifier.value = ThermalConnectionState(
      type: ThermalConnectionType.bluetooth,
      deviceName: label,
    );
    return label;
  } catch (e) {
    if (e is StateError) rethrow;
    throw StateError('Koneksi Bluetooth dibatalkan atau gagal: $e');
  }
}

Future<String> connectCable({int baudRate = 9600}) async {
  final serial = _navigator.serial;
  if (serial == null) {
    throw StateError(
      'Browser ini tidak mendukung Web Serial API untuk printer kabel USB/Serial. Gunakan Chrome/Edge desktop.',
    );
  }
  await disconnect();

  try {
    final port = await serial.requestPort().toDart;
    final openOptions =
        _jsObjectAssign(JSObject(), {'baudRate': baudRate}.jsify() as JSObject);
    await port.open(openOptions).toDart;
    _serialPort = port;
    final label = 'Printer Kabel ($baudRate bps)';
    connectionStateNotifier.value = ThermalConnectionState(
      type: ThermalConnectionType.cable,
      deviceName: label,
      baudRate: baudRate,
    );
    return label;
  } catch (e) {
    if (e is StateError) rethrow;
    throw StateError('Koneksi kabel USB/Serial dibatalkan atau gagal: $e');
  }
}

Future<void> disconnect() async {
  try {
    _btDevice?.gatt?.disconnect();
  } catch (_) {}
  _btDevice = null;
  _btChar = null;

  try {
    await _serialPort?.close().toDart;
  } catch (_) {}
  _serialPort = null;

  connectionStateNotifier.value = const ThermalConnectionState();
}

Future<bool> sendBytes(Uint8List bytes) async {
  final state = connectionStateNotifier.value;
  if (state.type == ThermalConnectionType.bluetooth && _btChar != null) {
    final ch = _btChar!;
    // BLE ATT write MTU safe chunk size (20 bytes)
    const chunkSize = 20;
    for (int offset = 0; offset < bytes.length; offset += chunkSize) {
      final end =
          (offset + chunkSize < bytes.length) ? offset + chunkSize : bytes.length;
      final chunk = Uint8List.sublistView(bytes, offset, end).toJS;
      if (ch.properties.writeWithoutResponse) {
        await ch.writeValueWithoutResponse(chunk).toDart;
      } else {
        await ch.writeValueWithResponse(chunk).toDart;
      }
    }
    return true;
  }

  if (state.type == ThermalConnectionType.cable && _serialPort != null) {
    final writable = _serialPort!.writable;
    if (writable == null) return false;
    final writer = writable.getWriter();
    try {
      await writer.write(bytes.toJS).toDart;
    } finally {
      writer.releaseLock();
    }
    return true;
  }

  return false;
}
