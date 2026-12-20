import 'dart:convert';
import 'dart:io';

import 'package:cucumber_messages/cucumber_messages.dart' as cm;
import 'package:test_reporter/basic_reporter.dart' as basic;
import 'package:test_reporter/test_reporter.dart';

/// Adds a failing-step summary to the basic Dart test output.
class CucumberReporter implements TestReporter {
  /// Reads [messagesPath] after the test process exits. Defaults to
  /// `cucumber-messages.ndjson` in the working directory.
  ///
  /// Construct this reporter before starting the tests so it can distinguish
  /// the current run's file from one left by a previous run.
  CucumberReporter({String? messagesPath})
    : _messages = File(messagesPath ?? 'cucumber-messages.ndjson').absolute {
    _previousFile = _fileVersion;
  }

  final File _messages;
  final _basic = basic.createReporter(const []);
  late (DateTime, DateTime, int)? _previousFile;

  (DateTime, DateTime, int)? get _fileVersion {
    final stat = _messages.statSync();
    if (stat.type == FileSystemEntityType.notFound) return null;
    return (stat.modified, stat.changed, stat.size);
  }

  @override
  Future<void> onEvent(TestEvent event) async {
    await _basic.onEvent(event);
    if (event is! TestExitEvent) return;

    try {
      final version = _fileVersion;
      if (version == null || version == _previousFile) return;
      _previousFile = version;

      final lines = _messages
          .openRead()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await _reportFailures(cm.decodeNdjsonEnvelopes(lines));
    } on FileSystemException {
      _warn('could not read the file');
    } on FormatException {
      _warn('invalid NDJSON');
    } on cm.SchemaViolationException {
      _warn('invalid Cucumber Messages data');
    } on TypeError {
      // The generated decoder casts fields to their expected JSON types.
      _warn('invalid Cucumber Messages data');
    } on StateError {
      // The generated decoder throws StateError for unknown enum values.
      _warn('invalid Cucumber Messages data');
    }
  }

  void _warn(String message) {
    print('Cucumber Messages (${_messages.path}): $message');
  }
}

Future<void> _reportFailures(Stream<cm.Envelope> envelopes) async {
  final documents = <String, Map<String, cm.Step>>{};
  final pickles = <String, cm.Pickle>{};
  final cases = <String, cm.TestCase>{};
  final starts = <String, cm.TestCaseStarted>{};
  final retried = <String>{};
  final failures = <cm.TestStepFinished>[];

  await for (final envelope in envelopes) {
    switch (envelope) {
      case cm.Envelope(gherkinDocument: final document?):
        if (document.uri case final uri?) {
          documents[uri] = {
            for (final step in _gherkinSteps(document)) step.id: step,
          };
        }
      case cm.Envelope(pickle: final pickle?):
        pickles[pickle.id] = pickle;
      case cm.Envelope(testCase: final testCase?):
        cases[testCase.id] = testCase;
      case cm.Envelope(testCaseStarted: final start?):
        starts[start.id] = start;
      case cm.Envelope(testCaseFinished: final finish?)
          when finish.willBeRetried:
        retried.add(finish.testCaseStartedId);
      case cm.Envelope(testStepFinished: final finish?):
        switch (finish.testStepResult.status) {
          case cm.TestStepResultStatus.failed ||
              cm.TestStepResultStatus.ambiguous ||
              cm.TestStepResultStatus.undefined ||
              cm.TestStepResultStatus.pending:
            failures.add(finish);
          default:
            break;
        }
      default:
        break;
    }
  }

  for (final failure in failures) {
    if (retried.contains(failure.testCaseStartedId)) continue;
    final start = starts[failure.testCaseStartedId];
    final testCase = cases[start?.testCaseId];
    if (testCase == null) continue;

    final pickle = pickles[testCase.pickleId];
    final testStep = testCase.testSteps
        .where((step) => step.id == failure.testStepId)
        .firstOrNull;
    final pickleStep = pickle?.steps
        .where((step) => step.id == testStep?.pickleStepId)
        .firstOrNull;
    if (pickle == null || pickleStep == null) continue;

    final steps = documents[pickle.uri];
    final source = pickleStep.astNodeIds
        .map((id) => steps?[id])
        .nonNulls
        .firstOrNull;
    final keyword = source?.keyword.trim();
    final text = keyword == null || keyword.isEmpty
        ? pickleStep.text
        : '$keyword ${pickleStep.text}';
    final location = source == null
        ? pickle.uri
        : '${pickle.uri}:${source.location.line}';

    print('FAIL  ${pickle.name}\n      $text\n      $location');
  }
}

Iterable<cm.Step> _gherkinSteps(cm.GherkinDocument document) sync* {
  for (final child in document.feature?.children ?? const <cm.FeatureChild>[]) {
    yield* child.background?.steps ?? const <cm.Step>[];
    yield* child.scenario?.steps ?? const <cm.Step>[];
    for (final ruleChild in child.rule?.children ?? const <cm.RuleChild>[]) {
      yield* ruleChild.background?.steps ?? const <cm.Step>[];
      yield* ruleChild.scenario?.steps ?? const <cm.Step>[];
    }
  }
}
