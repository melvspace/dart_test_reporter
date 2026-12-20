import 'dart:io';

import 'package:test_reporter/test_reporter.dart';

import 'src/cucumber_reporter.dart';

export 'src/cucumber_reporter.dart';

/// Entry point for `test_reporter --reporter test_reporter_cucumber`.
TestReporter createReporter(List<String> args) {
  return CucumberReporter(
    messagesPath: Platform.environment['CUCUMBER_MESSAGES'],
  );
}
