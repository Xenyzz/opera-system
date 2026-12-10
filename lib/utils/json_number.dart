/// Strict numeric readers for JSON values returned by the API.
///
/// Pydantic serializes Decimal values as JSON strings in the current backend,
/// while integer fields are normally JSON numbers. Both representations are
/// accepted, but malformed values throw instead of silently becoming zero.
int jsonInt(Map<String, dynamic> json, String key, {required String path}) {
  final value = json[key];
  final number = _readNumber(value);
  if (number == null || !number.isFinite) {
    throw _invalidNumber(value, key, path, 'an integer');
  }
  final integer = number.toInt();
  if (number != integer) {
    throw _invalidNumber(value, key, path, 'an integer');
  }
  return integer;
}

int? jsonNullableInt(Map<String, dynamic> json, String key, {required String path}) {
  if (json[key] == null) return null;
  return jsonInt(json, key, path: path);
}

double jsonDouble(Map<String, dynamic> json, String key, {required String path}) {
  final value = json[key];
  final number = _readNumber(value);
  if (number == null || !number.isFinite) {
    throw _invalidNumber(value, key, path, 'a finite number');
  }
  return number.toDouble();
}

double? jsonNullableDouble(Map<String, dynamic> json, String key,
    {required String path}) {
  if (json[key] == null) return null;
  return jsonDouble(json, key, path: path);
}

num? _readNumber(Object? value) {
  if (value is num) return value;
  if (value is String) return num.tryParse(value.trim());
  return null;
}

FormatException _invalidNumber(
  Object? value,
  String key,
  String path,
  String expected,
) {
  final actual = value is String ? 'String "$value"' : (value?.runtimeType.toString() ?? 'null');
  return FormatException('Invalid numeric field "$path.$key": expected $expected, received $actual.');
}
