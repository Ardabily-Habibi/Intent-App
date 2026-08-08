/// Settings model untuk konfigurasi perilaku aplikasi POS Printer.
class AppSettings {
  final bool autoPrintMode;
  final int connectionTimeoutSec;

  const AppSettings({
    required this.autoPrintMode,
    required this.connectionTimeoutSec,
  });

  /// Default settings: auto print off, timeout 5 detik.
  static const AppSettings defaults = AppSettings(
    autoPrintMode: false,
    connectionTimeoutSec: 5,
  );

  /// Parse dari JSON dengan fallback ke defaults jika field tidak ada atau tipe salah.
  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      autoPrintMode: json['autoPrintMode'] is bool
          ? json['autoPrintMode'] as bool
          : AppSettings.defaults.autoPrintMode,
      connectionTimeoutSec: json['connectionTimeoutSec'] is int
          ? json['connectionTimeoutSec'] as int
          : AppSettings.defaults.connectionTimeoutSec,
    );
  }

  Map<String, dynamic> toJson() => {
        'autoPrintMode': autoPrintMode,
        'connectionTimeoutSec': connectionTimeoutSec,
      };

  AppSettings copyWith({
    bool? autoPrintMode,
    int? connectionTimeoutSec,
  }) {
    return AppSettings(
      autoPrintMode: autoPrintMode ?? this.autoPrintMode,
      connectionTimeoutSec: connectionTimeoutSec ?? this.connectionTimeoutSec,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettings &&
          runtimeType == other.runtimeType &&
          autoPrintMode == other.autoPrintMode &&
          connectionTimeoutSec == other.connectionTimeoutSec;

  @override
  int get hashCode => autoPrintMode.hashCode ^ connectionTimeoutSec.hashCode;

  @override
  String toString() =>
      'AppSettings(autoPrintMode: $autoPrintMode, connectionTimeoutSec: $connectionTimeoutSec)';
}
