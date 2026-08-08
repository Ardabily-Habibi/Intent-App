import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_settings.dart';
import '../../providers.dart';

/// [AsyncNotifier] yang mengurus load dan save [AppSettings].
class SettingsNotifier extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    final repo = ref.watch(settingsRepositoryProvider);
    return repo.loadSettings();
  }

  /// Simpan [settings] ke repository lalu invalidate [settingsProvider]
  /// agar semua consumer mendapatkan nilai terbaru.
  Future<void> saveSettings(AppSettings settings) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await ref.read(settingsRepositoryProvider).saveSettings(settings);
      ref.invalidate(settingsProvider);
      return settings;
    });
  }
}

/// Provider global untuk [SettingsNotifier].
final settingsNotifierProvider =
    AsyncNotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
