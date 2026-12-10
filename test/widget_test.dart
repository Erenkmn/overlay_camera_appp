// Açılış ekranının temel widget testi.

import 'package:flutter_test/flutter_test.dart';
import 'package:overlay_camera_app/main.dart';

void main() {
  testWidgets('Açılış ekranı Pose! başlığını ve Resim Seç düğmesini gösterir',
      (WidgetTester tester) async {
    await tester.pumpWidget(const PoseApp());

    expect(find.text('Pose!'), findsOneWidget);
    expect(find.text('Resim Seç'), findsOneWidget);
  });
}
