import 'dart:async';
import 'dart:io';

import 'package:cucumber_messages/cucumber_messages.dart' as cm;
import 'package:test/test.dart';
import 'package:test_reporter/test_reporter.dart';
import 'package:test_reporter_cucumber/test_reporter_cucumber.dart';

void main() {
  late File messages;
  late List<String> output;

  setUp(() async {
    final directory = await Directory.systemTemp.createTemp(
      'cucumber_reporter',
    );
    addTearDown(() => directory.delete(recursive: true));
    messages = File('${directory.path}/messages.ndjson');
    output = [];
  });

  Future<void> send(CucumberReporter reporter, TestEvent event) => runZoned(
    () => reporter.onEvent(event),
    zoneSpecification: ZoneSpecification(
      print: (_, _, _, line) => output.add(line),
    ),
  );

  CucumberReporter createReporter() =>
      CucumberReporter(messagesPath: messages.path);

  const exit = TestExitEvent(time: 10, exitCode: 1);
  const summary =
      'FAIL  Checkout with a saved card\n'
      '      And I pay with Visa\n'
      '      features/checkout.feature:18';

  test(
    'resolves an outline step inside a rule, including its original keyword',
    () async {
      final reporter = createReporter();
      await messages.writeAsString(_run());
      await send(
        reporter,
        const TestMessageEvent(
          testID: 1,
          messageType: 'print',
          message: 'ordinary test',
          time: 1,
        ),
      );

      expect(output, ['Message: ordinary test']);
      await send(reporter, exit);
      expect(output, ['Message: ordinary test', 'Test exited: 1', summary]);
    },
  );

  test('ignores a failed attempt that was retried and then passed', () async {
    final reporter = createReporter();
    await messages.writeAsString(_run(retry: true));

    await send(reporter, exit);
    expect(output, ['Test exited: 1']);
  });

  test(
    'ignores a missing or unchanged file and reads a rewritten file',
    () async {
      await send(createReporter(), exit);
      await messages.writeAsString(_run());
      final reporter = createReporter();
      await send(reporter, exit);
      expect(output, ['Test exited: 1', 'Test exited: 1']);

      await messages.writeAsString('${_run()}\n');
      await send(reporter, exit);
      expect(output.last, summary);
    },
  );

  test('diagnoses malformed messages without throwing', () async {
    final reporter = createReporter();
    await messages.writeAsString('{"testStepFinished":{}}\n');

    await send(reporter, exit);
    expect(output, [
      'Test exited: 1',
      'Cucumber Messages (${messages.absolute.path}): invalid Cucumber Messages data',
    ]);
  });

  test('warns on a wrong envelope field type after a passing run', () async {
    final reporter = createReporter();
    await messages.writeAsString('{"testStepFinished":[]}\n');

    await send(reporter, const TestExitEvent(time: 10, exitCode: 0));
    expect(output.last, endsWith('invalid Cucumber Messages data'));
  });
}

String _run({bool retry = false}) {
  const uri = 'features/checkout.feature';
  const location = cm.Location(line: 18);
  const timestamp = cm.Timestamp(seconds: 0, nanos: 0);
  final envelopes = [
    const cm.Envelope(
      gherkinDocument: cm.GherkinDocument(
        uri: uri,
        comments: [],
        feature: cm.Feature(
          location: cm.Location(line: 1),
          tags: [],
          language: 'en',
          keyword: 'Feature',
          name: 'Checkout',
          description: '',
          children: [
            cm.FeatureChild(
              rule: cm.Rule(
                id: 'rule',
                location: cm.Location(line: 3),
                keyword: 'Rule',
                name: 'Saved cards',
                description: '',
                tags: [],
                children: [
                  cm.RuleChild(
                    scenario: cm.Scenario(
                      id: 'scenario',
                      location: cm.Location(line: 15),
                      keyword: 'Scenario Outline',
                      name: 'Checkout with a saved card',
                      description: '',
                      tags: [],
                      examples: [],
                      steps: [
                        cm.Step(
                          id: 'ast-step',
                          location: location,
                          keyword: 'And ',
                          text: 'I pay with <card>',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    const cm.Envelope(
      pickle: cm.Pickle(
        id: 'pickle',
        uri: uri,
        name: 'Checkout with a saved card',
        language: 'en',
        tags: [],
        astNodeIds: ['scenario', 'example-row'],
        steps: [
          cm.PickleStep(
            id: 'pickle-step',
            text: 'I pay with Visa',
            astNodeIds: ['example-row', 'ast-step'],
          ),
        ],
      ),
    ),
    const cm.Envelope(
      testCase: cm.TestCase(
        id: 'case',
        pickleId: 'pickle',
        testSteps: [cm.TestStep(id: 'test-step', pickleStepId: 'pickle-step')],
      ),
    ),
    for (var attempt = 0; attempt < (retry ? 2 : 1); attempt++) ...[
      cm.Envelope(
        testCaseStarted: cm.TestCaseStarted(
          id: 'attempt-$attempt',
          testCaseId: 'case',
          attempt: attempt,
          timestamp: timestamp,
        ),
      ),
      cm.Envelope(
        testStepFinished: cm.TestStepFinished(
          testCaseStartedId: 'attempt-$attempt',
          testStepId: 'test-step',
          timestamp: timestamp,
          testStepResult: cm.TestStepResult(
            duration: const cm.Duration(seconds: 0, nanos: 0),
            status: attempt == 0
                ? cm.TestStepResultStatus.failed
                : cm.TestStepResultStatus.passed,
          ),
        ),
      ),
      cm.Envelope(
        testCaseFinished: cm.TestCaseFinished(
          testCaseStartedId: 'attempt-$attempt',
          timestamp: timestamp,
          willBeRetried: retry && attempt == 0,
        ),
      ),
    ],
  ];
  return envelopes.map(cm.envelopeToJsonString).join('\n');
}
