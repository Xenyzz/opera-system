enum TableStatus {
  free,
  occupied,
  paid;

  static TableStatus fromApi(String value) => switch (value) {
        'free' => TableStatus.free,
        'occupied' => TableStatus.occupied,
        'paid' => TableStatus.paid,
        _ => throw FormatException('Unknown table status: $value'),
      };

  String get label => switch (this) {
        TableStatus.free => '\u0421\u0432\u043e\u0431\u043e\u0434\u0435\u043d',
        TableStatus.occupied => '\u0417\u0430\u043d\u044f\u0442',
        TableStatus.paid => '\u041e\u043f\u043b\u0430\u0447\u0435\u043d',
      };
}
