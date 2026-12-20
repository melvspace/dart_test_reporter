# Cucumber Messages Reporter

Show failing Gherkin steps in CI logs alongside the usual
[`test_reporter`](https://pub.dev/packages/test_reporter) console output:

```text
FAIL  Checkout with a saved card
      Then I see the order confirmation
      features/checkout.feature:18
```

Add `test_reporter` and `test_reporter_cucumber` as dev dependencies. Configure
your suite to write Cucumber Messages NDJSON to `cucumber-messages.ndjson` in
the working directory. For example, pass this reporter to Gherkart's
`runBddTests` (import `package:gherkart/gherkart_io.dart`):

```dart
final reporter = NdjsonFileReporter(outputPath: 'cucumber-messages.ndjson');
```

Run the suite with the adapter:

```sh
dart run test_reporter --reporter test_reporter_cucumber -- dart test
dart run test_reporter --reporter test_reporter_cucumber -- flutter test
```

The adapter reads the file after the test process exits. Use one file per
invocation; if suites run in parallel, avoid pointing multiple writers at the
same file. A missing file or a file left unchanged by the run adds no summary.

Set `CUCUMBER_MESSAGES` to match a different output path:

```sh
CUCUMBER_MESSAGES=reports/messages.ndjson dart run test_reporter --reporter test_reporter_cucumber -- dart test
```

If your project already uses a `test/reporter.dart` factory, return
`CucumberReporter(messagesPath: 'reports/messages.ndjson')` from it and import
`package:test_reporter_cucumber/test_reporter_cucumber.dart`.
