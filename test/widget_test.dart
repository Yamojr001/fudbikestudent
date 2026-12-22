import 'package:flutter_test/flutter_test.dart';
import 'package:fud_core/fud_core.dart';
import 'package:fud_student_app/app/student_app.dart';

void main() {
  testWidgets('FudStudentApp renders bootstrap screen with flavor config', (tester) async {
    final config = AppConfig.forEnvironment(
      FudEnvironment.dev,
      baseAppName: 'FUD Bike Student',
    );
    await tester.pumpWidget(FudStudentApp(config: config));

    expect(find.text('FUD BIKE — Student'), findsOneWidget);
    expect(find.text('Environment: DEV'), findsOneWidget);
  });
}
