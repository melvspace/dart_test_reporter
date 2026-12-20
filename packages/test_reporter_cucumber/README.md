# Cucumber Messages Reporter

Show failing Gherkin steps alongside regular
[`test_reporter`](https://pub.dev/packages/test_reporter) output:

```text
FAIL  Checkout with a saved card
      Then I see the order confirmation
      features/checkout.feature:18
```

## Setup

Add `test_reporter` and `test_reporter_cucumber` as dev dependencies. Configure
your suite to write `cucumber-messages.ndjson` in the working directory. With
Gherkart, import `package:gherkart/gherkart_io.dart` and pass this reporter to
`runBddTests`:

```dart
final reporter = NdjsonFileReporter(outputPath: 'cucumber-messages.ndjson');
```

Run the suite with the adapter:

```sh
dart run test_reporter --reporter test_reporter_cucumber -- dart test
dart run test_reporter --reporter test_reporter_cucumber -- flutter test
```

The adapter reads the file after the tests exit. Use one writer per file.
Missing files and files left unchanged by the run are ignored.

Set `CUCUMBER_MESSAGES` to match a different output path:

```sh
CUCUMBER_MESSAGES=reports/messages.ndjson dart run test_reporter --reporter test_reporter_cucumber -- dart test
```

For a custom `test/reporter.dart` factory, import
`package:test_reporter_cucumber/test_reporter_cucumber.dart` and return
`CucumberReporter(messagesPath: 'reports/messages.ndjson')`.

## Generate an HTML report

The official [Cucumber HTML Formatter](https://github.com/cucumber/html-formatter)
can turn the same NDJSON file into a standalone HTML report. Use Node.js 22 or
later and install the formatter in your project:

```sh
npm install --save-dev @cucumber/html-formatter @cucumber/message-streams
```

Save this script as `cucumber-html.mjs`:

```js
import { createReadStream, createWriteStream } from 'node:fs';
import { pipeline } from 'node:stream/promises';
import { CucumberHtmlStream } from '@cucumber/html-formatter';
import { NdjsonToMessageStream } from '@cucumber/message-streams';

const [input = 'cucumber-messages.ndjson', output = 'cucumber.html'] =
  process.argv.slice(2);

await pipeline(
  createReadStream(input, { encoding: 'utf8' }),
  new NdjsonToMessageStream(),
  new CucumberHtmlStream(),
  createWriteStream(output),
);
```

Run this after the tests and open `cucumber.html` in a browser:

```sh
node cucumber-html.mjs
```

Pass the input and output paths as arguments to use different filenames.
In CI, clear old NDJSON before the test run and generate the report even if
the tests fail. Keep the test command's exit status as the job result.
