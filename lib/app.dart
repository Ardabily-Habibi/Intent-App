import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/history/history_provider.dart';
import 'features/history/print_history_screen.dart';
import 'features/home/home_screen.dart';
import 'features/preview/print_preview_screen.dart';
import 'features/printers/printer_list_screen.dart';
import 'features/settings/settings_screen.dart';
import 'models/app_settings.dart';
import 'models/print_job.dart';
import 'models/printer_config.dart';
import 'providers.dart';
import 'services/deep_link_service.dart';
import 'services/print_service.dart';

/// Root widget aplikasi POS Printer App.
class PosApp extends StatelessWidget {
  const PosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'POS Printer App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
      ),
      home: const MainShell(),
    );
  }
}

/// Main shell dengan BottomNavigationBar untuk 4 tab.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  StreamSubscription<DeepLinkResult>? _deepLinkSubscription;

  @override
  void initState() {
    super.initState();
    _setupDeepLinkListener();
  }

  void _setupDeepLinkListener() {
    final deepLinkService = ref.read(deepLinkServiceProvider);

    _deepLinkSubscription = deepLinkService.linkStream.listen((result) {
      switch (result) {
        case DeepLinkSuccess(:final bytes, :final fileType):
          _handleDeepLinkSuccess(bytes, fileType);
        case DeepLinkError(:final message):
          _showErrorSnackBar(message);
      }
    });
  }

  Future<void> _handleDeepLinkSuccess(
    Uint8List bytes,
    FileType fileType,
  ) async {
    // Baca settings; kalau gagal, jatuh ke default (auto print nonaktif).
    AppSettings settings;
    try {
      settings = await ref.read(settingsProvider.future);
    } catch (_) {
      settings = AppSettings.defaults;
    }

    if (!mounted) return;

    if (settings.autoPrintMode) {
      await _autoPrint(bytes, fileType, settings.connectionTimeoutSec);
    } else {
      _navigateToPrintPreview(bytes, fileType);
    }
  }

  /// Kirim langsung ke printer default tanpa preview (Auto Print Mode).
  Future<void> _autoPrint(
    Uint8List bytes,
    FileType fileType,
    int timeoutSec,
  ) async {
    PrinterConfig? printer;
    try {
      printer = await ref.read(defaultPrinterProvider.future);
    } catch (_) {
      _showErrorSnackBar('Gagal memuat konfigurasi printer');
      return;
    }

    if (!mounted) return;

    if (printer == null) {
      _showErrorSnackBar('Belum ada printer default dikonfigurasi');
      return;
    }

    _showInfoSnackBar('Mencetak ke ${printer.name}...');

    final result = await ref
        .read(printServiceProvider)
        .sendBytes(
          bytes: bytes,
          printer: printer,
          timeoutSec: timeoutSec,
          fileType: fileType,
          onJobComplete: (job) async {
            await ref.read(printHistoryRepositoryProvider).insert(job);
            ref.invalidate(printHistoryProvider);
            ref.invalidate(failedJobCountProvider);
            ref.invalidate(historyNotifierProvider);
          },
        );

    if (!mounted) return;

    switch (result) {
      case PrintSuccess():
        _showSuccessSnackBar('Berhasil dicetak ke ${printer.name}');
      case PrintFailure(:final errorMessage):
        _showErrorSnackBar('Gagal mencetak: $errorMessage');
    }
  }

  void _navigateToPrintPreview(Uint8List bytes, FileType fileType) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) =>
            PrintPreviewScreen(bytes: bytes, fileType: fileType),
      ),
    );
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _showSuccessSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.green),
    );
  }

  void _showInfoSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _deepLinkSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Watch failed job count for badge
    final failedCountAsync = ref.watch(failedJobCountProvider);
    final failedCount = failedCountAsync.maybeWhen(
      data: (count) => count,
      orElse: () => 0,
    );

    final currentIndex = ref.watch(selectedTabProvider);

    return Scaffold(
      body: IndexedStack(
        index: currentIndex,
        children: [
          HomeScreen(
            onTabChange: (index) =>
                ref.read(selectedTabProvider.notifier).state = index,
          ),
          const PrinterListScreen(),
          const PrintHistoryScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: currentIndex,
        onTap: (index) {
          ref.read(selectedTabProvider.notifier).state = index;
        },
        items: [
          const BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          const BottomNavigationBarItem(
            icon: Icon(Icons.print),
            label: 'Printers',
          ),
          BottomNavigationBarItem(
            icon: failedCount > 0
                ? Badge(
                    label: Text('$failedCount'),
                    child: const Icon(Icons.history),
                  )
                : const Icon(Icons.history),
            label: 'History',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
