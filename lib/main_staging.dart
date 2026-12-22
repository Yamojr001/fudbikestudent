import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'app/student_app.dart';

void main() {
  final config = AppConfig.forEnvironment(
    FudEnvironment.staging,
    baseAppName: 'FUD Bike Student',
  );
  runApp(
    ProviderScope(
      overrides: [appConfigProvider.overrideWithValue(config)],
      child: FudStudentApp(config: config),
    ),
  );
}
