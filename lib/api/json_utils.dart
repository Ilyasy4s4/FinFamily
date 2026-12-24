/// Utilitas kecil untuk membaca JSON dari backend.
DateTime parseDateOnly(dynamic value, {DateTime? fallback}) {
  if (value is String && value.trim().isNotEmpty) {
    final text = value.trim();
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(text);
    if (match != null) {
      return DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
      );
    }
    final parsed = DateTime.tryParse(text);
    if (parsed != null) return parsed.toLocal();
  }
  return fallback ?? DateTime.now();
}

String formatDateOnly(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

DateTime parseDateTime(dynamic value, {DateTime? fallback}) {
  if (value is String && value.trim().isNotEmpty) {
    final parsed = DateTime.tryParse(value.trim());
    if (parsed != null) return parsed.toLocal();
  }
  return fallback ?? DateTime.now();
}

T enumByName<T extends Enum>(List<T> values, dynamic name, T fallback) {
  if (name is String) {
    for (final value in values) {
      if (value.name == name) return value;
    }
  }
  return fallback;
}

int asInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

String asString(dynamic value, {String fallback = ''}) =>
    value is String ? value : (value == null ? fallback : value.toString());

Map<String, dynamic> asMap(dynamic value) =>
    value is Map<String, dynamic> ? value : <String, dynamic>{};

List<dynamic> asList(dynamic value) => value is List ? value : const [];
