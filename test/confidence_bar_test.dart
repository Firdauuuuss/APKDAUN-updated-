import 'package:daunsehat_app/ui/widgets/confidence_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Uji widget sederhana untuk ConfidenceBar (dipakai pada halaman Hasil
/// Deteksi dan Keyakinan Rendah, F-07 dan F-09).
void main() {
  testWidgets('ConfidenceBar menampilkan persentase dan bilah', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ConfidenceBar(confidence: 0.93))),
    );

    expect(find.text('Tingkat keyakinan 93%'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, closeTo(0.93, 0.0001));
  });

  testWidgets('ConfidenceBar membatasi nilai di luar 0 sampai 1', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ConfidenceBar(confidence: 1.4))),
    );

    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, 1.0);
  });
}
