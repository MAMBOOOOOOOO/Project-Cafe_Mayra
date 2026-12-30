final Map<String, String> _memoryStorage = {};

String? readAiHistoryRaw(String key) => _memoryStorage[key];

void writeAiHistoryRaw(String key, String value) {
  _memoryStorage[key] = value;
}

void removeAiHistoryRaw(String key) {
  _memoryStorage.remove(key);
}
