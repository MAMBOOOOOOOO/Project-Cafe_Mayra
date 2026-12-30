import 'package:web/web.dart' as web;

String? readAiHistoryRaw(String key) {
  try {
    return web.window.localStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void writeAiHistoryRaw(String key, String value) {
  try {
    web.window.localStorage.setItem(key, value);
  } catch (_) {}
}

void removeAiHistoryRaw(String key) {
  try {
    web.window.localStorage.removeItem(key);
  } catch (_) {}
}
