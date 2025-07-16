In config/runtime.exs around lines 46 to 61, the code uses String.to_integer()
directly on environment variables without error handling, which can cause
crashes if the values are invalid. Replace these calls with a helper function
that safely parses the string to a positive integer using Integer.parse/1, and
raises a clear error if parsing fails or the value is not positive. Define this
helper function in the same file and use it for historical_daily_limit,
historical_batch_size, and historical_batch_interval_ms to ensure robust integer
parsing and better error messages.

In test/historical_streaming_basic_test.exs around lines 17 to 31, the test only
checks basic map access without verifying real configuration parsing or
validation. Enhance the test by adding cases that parse configuration from
environment variables, validate values like date format and positive numbers,
check default value assignments, and handle errors for invalid configurations to
better reflect actual application behavior.

In test/historical_streaming_basic_test.exs around lines 11 to 15, the test
currently checks only the error domain when calling ZkbClient.fetch_history with
invalid input. To improve specificity, update the test to also assert the exact
error type or code returned, ensuring the validation error is precisely
identified and the test coverage is more comprehensive.

In test/historical_streaming_basic_test.exs at line 1, the test module name does
not follow the project's namespace conventions. Rename the module from
HistoricalStreamingBasicTest to WandererKills.Ingest.Historical.BasicTest to
align with the project's naming structure.

In lib/wanderer_kills/dashboard.ex lines 392 to 464, the
get_historical_streaming_stats/0 function is too long, mixes concerns, and uses
a race-prone pattern with broad error handling. Refactor by splitting it into
smaller functions: one to check if streaming is enabled and delegate
accordingly, another to safely get the streaming status using GenServer.whereis
combined with a try/catch around the status call to handle process exits
explicitly, and separate functions to format the different status responses.
This modular approach reduces complexity, handles race conditions better, and
improves error specificity and maintainability.

In lib/wanderer_kills/dashboard.ex lines 392 to 464, the
get_historical_streaming_stats/0 function is too long, mixes concerns, and uses
a race-prone pattern with broad error handling. Refactor by splitting it into
smaller functions: one to check if streaming is enabled and delegate
accordingly, another to safely get the streaming status using GenServer.whereis
combined with a try/catch around the status call to handle process exits
explicitly, and separate functions to format the different status responses.
This modular approach reduces complexity, handles race conditions better, and
improves error specificity and maintainability.

In lib/wanderer_kills/ingest/killmails/zkb_client.ex around lines 756 to 761,
the typeof/1 function lacks a clause to detect maps, which are expected for
history responses. Add a new clause to typeof/1 that matches when the term is a
map and returns "map" as the type string. This will improve logging accuracy for
unexpected response types.

In lib/wanderer_kills/ingest/historical/historical_streamer.ex around lines 309
to 326, the parse_date function currently returns Date.utc_today() when the date
string is invalid, which can hide errors. Modify the function to raise an error
or return an explicit failure (e.g., {:error, :invalid_date}) instead of
defaulting to today, so that invalid date formats are caught early and handled
properly.

In .github/workflows/ci.yml at line 229, the nested GitHub expression using
multiple && and || operators reduces readability. Refactor this by splitting the
complex expression into simpler parts, such as defining a separate variable or
using multiple echo statements to output the dialyzer status message. This will
improve maintainability and make the logic easier to understand.

In .github/workflows/ci.yml at line 229, the nested GitHub expression using
multiple && and || operators reduces readability. Refactor this by splitting the
complex expression into simpler parts, such as defining a separate variable or
using multiple echo statements to output the dialyzer status message. This will
improve maintainability and make the logic easier to understand.

In test/historical_streaming_basic_test.exs around lines 33 to 49, the test for
ZkbClient.fetch_history duplicates coverage already provided in
test/fetcher/zkb_service_test.exs. To fix this, either remove this redundant
test to avoid duplication or modify it to focus on unique integration-level
scenarios not covered in the unit tests, ensuring it adds distinct value.
