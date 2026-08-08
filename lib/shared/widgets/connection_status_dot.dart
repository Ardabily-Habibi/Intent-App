import 'package:flutter/material.dart';

/// Small colored dot indicating connection status.
///
/// Displays a green dot when [isConnected] is true, red otherwise.
class ConnectionStatusDot extends StatelessWidget {
  final bool isConnected;

  const ConnectionStatusDot({
    super.key,
    required this.isConnected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: isConnected ? Colors.green : Colors.red,
        shape: BoxShape.circle,
      ),
    );
  }
}
