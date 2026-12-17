import 'package:flutter/material.dart';

import 'widgets/kano_brand_mark.dart';

class SessionLoadingScreen extends StatelessWidget {
  const SessionLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            KanoBrandMark(compact: true),
            SizedBox(height: 28),
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Restoring your session...'),
          ],
        ),
      ),
    );
  }
}
