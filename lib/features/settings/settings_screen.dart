import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/validators.dart';
import '../../models/app_settings.dart';
import 'settings_provider.dart';

/// Settings screen untuk konfigurasi perilaku aplikasi dan koneksi printer.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late TextEditingController _timeoutController;
  late bool _autoPrintMode;
  String? _timeoutError;

  @override
  void initState() {
    super.initState();
    _timeoutController = TextEditingController();
    _autoPrintMode = false;
  }

  @override
  void dispose() {
    _timeoutController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsNotifierProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Text(
            'Error: $error',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
        data: (settings) {
          // Pre-fill fields dari current settings (hanya saat pertama kali data)
          if (_timeoutController.text.isEmpty) {
            _timeoutController.text = settings.connectionTimeoutSec.toString();
            _autoPrintMode = settings.autoPrintMode;
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Perilaku Cetak Section
                Text(
                  'Perilaku Cetak',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  title: const Text('Auto Print Mode'),
                  subtitle:
                      const Text('Cetak langsung tanpa preview'),
                  value: _autoPrintMode,
                  onChanged: (value) {
                    setState(() {
                      _autoPrintMode = value;
                    });
                  },
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 24),

                // Koneksi Section
                Text(
                  'Koneksi',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Timeout (detik)',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _timeoutController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: InputDecoration(
                    hintText: '3–30',
                    errorText: _timeoutError,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (value) {
                    setState(() {
                      final timeout = int.tryParse(value);
                      if (timeout == null && value.isNotEmpty) {
                        _timeoutError = 'Harus berupa angka';
                      } else if (timeout != null && !validateTimeout(timeout)) {
                        _timeoutError = 'Timeout harus antara 3–30 detik';
                      } else {
                        _timeoutError = null;
                      }
                    });
                  },
                ),
                const SizedBox(height: 32),

                // Simpan Pengaturan Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: settingsAsync.isLoading ? null : _saveSettings,
                    child: settingsAsync.isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Simpan Pengaturan'),
                  ),
                ),
                const SizedBox(height: 32),

                // Divider
                const Divider(),
                const SizedBox(height: 16),

                // Version
                Center(
                  child: Text(
                    'Versi: 1.0.0+1',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.grey,
                        ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _saveSettings() {
    // Validate timeout
    final timeoutText = _timeoutController.text.trim();
    if (timeoutText.isEmpty) {
      setState(() {
        _timeoutError = 'Timeout tidak boleh kosong';
      });
      return;
    }

    final timeout = int.tryParse(timeoutText);
    if (timeout == null) {
      setState(() {
        _timeoutError = 'Harus berupa angka';
      });
      return;
    }

    if (!validateTimeout(timeout)) {
      setState(() {
        _timeoutError = 'Timeout harus antara 3–30 detik';
      });
      return;
    }

    // Validation passed, create new settings
    final newSettings = AppSettings(
      autoPrintMode: _autoPrintMode,
      connectionTimeoutSec: timeout,
    );

    // Save settings
    ref.read(settingsNotifierProvider.notifier).saveSettings(newSettings).then(
      (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Pengaturan disimpan'),
              backgroundColor: Colors.green,
            ),
          );
        }
      },
    ).catchError((error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan: $error'),
            backgroundColor: Colors.red,
          ),
        );
      }
    });
  }
}
