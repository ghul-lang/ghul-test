#!/bin/bash

# The runner is built once here and its binary run for every case, so what
# each case captures is the runner's own report: a `dotnet run` would build
# first and write the build's diagnostics into the same output.
if ! dotnet build -nologo -v quiet > build-output 2>&1 ; then
    cat build-output

    echo building the runner failed

    exit 1
fi

# GHUL_TEST_RUNNER names another build of the runner to check, such as a
# Native AOT executable, by its absolute path.
RUNNER="${GHUL_TEST_RUNNER:-dotnet bin/Debug/net10.0/ghul-test.dll}"

# The disassembler that runner ships: a Native AOT executable has it beside it.
if [ -n "${GHUL_TEST_RUNNER:-}" ]; then
    ILDASM="$(dirname "$GHUL_TEST_RUNNER")/ildasm"
else
    ILDASM=bin/Debug/net10.0/runtimes/linux-x64/native/ildasm
fi

echo integration-tests/execution-fail...

TEST_PROCESSES=1 $RUNNER integration-tests/execution-fail | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/execution-fail unexpectedly succeeded

    exit 1
fi

if [ ! -f actual-output ] ; then
    echo integration-tests/execution-fail produced no output

    exit 1
fi

if ! diff integration-tests/execution-fail/expected-output actual-output ; then
    echo integration-tests/execution-fail output did not match expected output

    exit 1
fi

echo integration-tests/execution-fail: PASS


TEST_PROCESSES=1 $RUNNER integration-tests/execution-pass | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/execution-pass unexpectedly succeeded

    exit 1
fi

if [ ! -f actual-output ] ; then
    echo integration-tests/execution-pass produced no output

    exit 1
fi

if ! diff integration-tests/execution-pass/expected-output actual-output ; then
    echo integration-tests/execution-pass output did not match expected output

    exit 1
fi

echo integration-tests/execution-pass: PASS


echo integration-tests/info-messages...

# An info message is compared with the test's info.expected, and one a test
# without that file gives fails it.
if ! TEST_PROCESSES=1 $RUNNER integration-tests/info-messages/expected > actual-output 2>&1 ; then
    cat actual-output

    echo integration-tests/info-messages/expected unexpectedly failed

    exit 1
fi

if TEST_PROCESSES=1 $RUNNER integration-tests/info-messages/unexpected > actual-output 2>&1 ; then
    cat actual-output

    echo integration-tests/info-messages/unexpected unexpectedly succeeded

    exit 1
fi

if ! grep -q "unexpected: info messages:" actual-output || ! grep -q "> test.ghul: 3,21..3,22: info: " actual-output ; then
    cat actual-output

    echo integration-tests/info-messages/unexpected did not report the message

    exit 1
fi

echo integration-tests/info-messages: PASS


echo integration-tests/fixture...

# The program deletes and writes files in its working directory, which is a
# copy of the test's fixture/, so a second run finds the fixture as it was
# and the test directory holds nothing the program wrote.
FIXTURE_CASE=integration-tests/fixture/fixture-files

for run in 1 2 ; do
    if ! TEST_PROCESSES=1 $RUNNER $FIXTURE_CASE > actual-output 2>&1 ; then
        cat actual-output

        echo "integration-tests/fixture failed on run $run"

        exit 1
    fi
done

if [ -e $FIXTURE_CASE/written.txt ] || [ ! -f $FIXTURE_CASE/fixture/input.txt ] || [ ! -f $FIXTURE_CASE/fixture/docs/.keep ] ; then
    echo integration-tests/fixture: the run changed the test directory

    exit 1
fi

echo integration-tests/fixture: PASS


echo integration-tests/runtime-dll-override-valid...

# The configuration names the runtime a test runs against, and hello-world
# passes on the one the runner was built with.
RUNTIME_DLL="$(pwd)/bin/Debug/net10.0/ghul-runtime.dll"

if [ ! -f "$RUNTIME_DLL" ]; then
    echo "expected runtime DLL not found at $RUNTIME_DLL"
    exit 1
fi

TEST_PROCESSES=1 $RUNNER integration-tests/execution-pass | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/runtime-dll-override-valid unexpectedly failed

    exit 1
fi

if ! diff integration-tests/execution-pass/expected-output actual-output ; then
    echo integration-tests/runtime-dll-override-valid output did not match expected output

    exit 1
fi

echo integration-tests/runtime-dll-override-valid: PASS


echo integration-tests/runtime-dll-override-missing...

# A missing runtime DLL must fail fast with a clear message, not silently fall
# back to default discovery.
TEST_PROCESSES=1 $RUNNER --config missing-runtime integration-tests/execution-pass | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/runtime-dll-override-missing did not exit 1

    exit 1
fi

if ! grep -q "runtime DLL not found" actual-output ; then
    echo integration-tests/runtime-dll-override-missing did not report missing-DLL error

    exit 1
fi

echo integration-tests/runtime-dll-override-missing: PASS


echo integration-tests/dotnet-build...

TEST_PROCESSES=1 $RUNNER --config msbuild integration-tests/dotnet-build | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/dotnet-build unexpectedly failed

    exit 1
fi

if ! diff integration-tests/dotnet-build/expected-output actual-output ; then
    echo integration-tests/dotnet-build output did not match expected output

    exit 1
fi

echo integration-tests/dotnet-build: PASS


echo integration-tests/dotnet-build-direct...

# The same project, built with the compiler alone: the run above restored the
# runtime it references, so it qualifies.
TEST_PROCESSES=1 $RUNNER --verbose --config direct integration-tests/dotnet-build | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/dotnet-build-direct unexpectedly failed

    exit 1
fi

if ! diff integration-tests/dotnet-build/expected-direct-output actual-output ; then
    echo integration-tests/dotnet-build-direct output did not match expected output

    exit 1
fi

echo integration-tests/dotnet-build-direct: PASS


echo integration-tests/project-settings...

# check_only and library in a project test's test.json reach the compiler,
# not dotnet build: check-only expects no binary, and library has no entry
# point.
TEST_PROCESSES=1 $RUNNER --config msbuild integration-tests/project-settings | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/project-settings unexpectedly failed

    exit 1
fi

if ! diff integration-tests/project-settings/expected-output actual-output ; then
    echo integration-tests/project-settings output did not match expected output

    exit 1
fi

echo integration-tests/project-settings: PASS


echo integration-tests/project-settings-direct...

# The same projects built with the compiler alone, once the run above has
# restored them.
TEST_PROCESSES=1 $RUNNER --verbose --config direct integration-tests/project-settings | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/project-settings-direct unexpectedly failed

    exit 1
fi

if ! diff integration-tests/project-settings/expected-direct-output actual-output ; then
    echo integration-tests/project-settings-direct output did not match expected output

    exit 1
fi

echo integration-tests/project-settings-direct: PASS


echo integration-tests/removed-option...

# The options a configuration replaced are refused, naming what to write instead.
TEST_PROCESSES=1 $RUNNER --direct integration-tests/execution-pass | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/removed-option did not exit 1

    exit 1
fi

if ! grep -q -- "--direct was removed in ghul-test 6.0.0" actual-output ; then
    echo integration-tests/removed-option did not say the option was removed

    exit 1
fi

echo integration-tests/removed-option: PASS


echo integration-tests/compiler-override-honoured...

# The chosen compiler has to reach the build itself, not just be reported: a
# command that is not a compiler must fail the build it was handed to.
TEST_PROCESSES=1 $RUNNER --config msbuild --compiler /bin/false integration-tests/dotnet-build | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/compiler-override-honoured did not exit 1

    exit 1
fi

if ! grep -q "unexpected build failure" actual-output ; then
    echo integration-tests/compiler-override-honoured did not fail the build

    exit 1
fi

echo integration-tests/compiler-override-honoured: PASS


echo integration-tests/compiler-named-over-project...

# A compiler the run names wins over the one a project names in GhulCompiler,
# so a direct build tests the compiler the run asked for. The MSBuild run
# restores the project first.
TEST_PROCESSES=1 $RUNNER --config msbuild integration-tests/project-compiler | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/compiler-named-over-project did not build the project with MSBuild

    exit 1
fi

TEST_PROCESSES=1 $RUNNER --config direct --compiler /bin/false integration-tests/project-compiler | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ] || ! grep -q "unexpected build failure" actual-output ; then
    echo integration-tests/compiler-named-over-project built with the compiler the project names, not the one the run named

    exit 1
fi

echo integration-tests/compiler-named-over-project: PASS


echo integration-tests/compiler-override-missing...

# A missing compiler must fail fast with a clear message, not silently fall back
# to whatever the project resolves for itself.
TEST_PROCESSES=1 $RUNNER --config msbuild --compiler /tmp/ghul-test-no-such-compiler integration-tests/dotnet-build | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/compiler-override-missing did not exit 1

    exit 1
fi

if ! grep -q "compiler not found" actual-output ; then
    echo integration-tests/compiler-override-missing did not report missing-compiler error

    exit 1
fi

echo integration-tests/compiler-override-missing: PASS


echo integration-tests/compiler-override-command...

# Under a build that runs the compiler directly, --compiler naming anything but
# a .dll is the compiler itself, run as written, as a native or Node-hosted
# compiler is: a command that is not a compiler fails the build it was handed.
TEST_PROCESSES=1 $RUNNER --compiler /bin/false integration-tests/execution-pass 2>&1 | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/compiler-override-command did not exit 1

    exit 1
fi

if ! grep -q "^compiler under test: /bin/false --v3 --test-run$" actual-output ; then
    echo integration-tests/compiler-override-command did not report the command it ran

    exit 1
fi

if ! grep -q "unexpected build failure" actual-output ; then
    echo integration-tests/compiler-override-command did not fail the build

    exit 1
fi

echo integration-tests/compiler-override-command: PASS

echo integration-tests/undiscovered...

# A directory holding a test.ghul or an expected snapshot but no test.json
# is never run, so it is named and fails the run; a directory holding other
# source, such as a library a test builds against, is not a test at all.
TEST_PROCESSES=1 $RUNNER integration-tests/undiscovered | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/undiscovered did not exit 1

    exit 1
fi

if ! grep -q "not run: integration-tests/undiscovered/no-flags looks like a test but has no test.json" actual-output ; then
    echo integration-tests/undiscovered did not report the directory with no test.json

    exit 1
fi

if grep -q "not run: .*support" actual-output ; then
    echo integration-tests/undiscovered reported a directory that is not a test

    exit 1
fi

if ! grep -q "^1 ran: 1 passed, 0 failed$" actual-output ; then
    echo integration-tests/undiscovered did not still run the discovered test

    exit 1
fi

echo integration-tests/undiscovered: PASS

echo integration-tests/il-expected...

# A test carrying il.expected has the emitted assembly disassembled and
# compared, so this covers the whole path: running ildasm, dropping the lines
# that describe the run rather than the assembly, and diffing what is left.
TEST_PROCESSES=1 $RUNNER integration-tests/il-expected | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/il-expected unexpectedly failed

    exit 1
fi

if ! diff integration-tests/il-expected/expected-output actual-output ; then
    echo integration-tests/il-expected output did not match expected output

    exit 1
fi

echo integration-tests/il-expected: PASS

echo integration-tests/ildasm-override-missing...

# A disassembler named explicitly but absent must fail fast with one clear
# message, not fall back to discovery and quietly use something else.
TEST_PROCESSES=1 $RUNNER --config missing-ildasm integration-tests/execution-pass | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/ildasm-override-missing did not exit 1

    exit 1
fi

if ! grep -q "disassembler not found" actual-output ; then
    echo integration-tests/ildasm-override-missing did not report the missing disassembler

    exit 1
fi

echo integration-tests/ildasm-override-missing: PASS

echo integration-tests/il-item-missing...

# An il.item the assembly does not contain has to be reported. The
# disassembler says nothing about one and exits zero, writing only the
# assembly preamble, so a snapshot captured from it would assert nothing about
# the construct it names and pass for good.
TEST_PROCESSES=1 $RUNNER integration-tests/il-item-missing | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/il-item-missing did not exit 1

    exit 1
fi

if ! grep -q "which the emitted assembly does not contain" actual-output ; then
    echo integration-tests/il-item-missing did not report the missing item

    exit 1
fi

echo integration-tests/il-item-missing: PASS

echo integration-tests/il-item-property...

# An il.item naming a field or property is a documented use, and the enclosing
# class is written out around it, so the check that the item was found has to
# accept a member directive rather than only a method.
TEST_PROCESSES=1 $RUNNER integration-tests/il-item-property | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/il-item-property unexpectedly failed

    exit 1
fi

if ! diff integration-tests/il-item-property/expected-output actual-output ; then
    echo integration-tests/il-item-property output did not match expected output

    exit 1
fi

echo integration-tests/il-item-property: PASS


echo integration-tests/il-item-typo...

# A member that does not exist on a type that does. The enclosing class is
# written out either way, so this is the case a check for the class alone
# would wave through.
TEST_PROCESSES=1 $RUNNER integration-tests/il-item-typo | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/il-item-typo did not exit 1

    exit 1
fi

if ! grep -q "which the emitted assembly does not contain" actual-output ; then
    echo integration-tests/il-item-typo did not report the missing member

    exit 1
fi

echo integration-tests/il-item-typo: PASS

echo integration-tests/ildasm-override-relative...

# A configuration's relative ildasm path is taken from the file and then run
# from another directory: every test is launched with its own folder as the
# working directory. Unresolved, it would name a different file there, or
# nothing.
# The file it names arrives from the package without its execute bit, and
# the runner leaves a path a configuration names as it is.
chmod +x bin/Debug/net10.0/runtimes/linux-x64/native/ildasm

TEST_PROCESSES=1 $RUNNER --config relative-ildasm integration-tests/il-expected | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/ildasm-override-relative unexpectedly failed

    exit 1
fi

if ! diff integration-tests/il-expected/expected-output actual-output ; then
    echo integration-tests/ildasm-override-relative output did not match expected output

    exit 1
fi

echo integration-tests/ildasm-override-relative: PASS

echo integration-tests/ildasm-env-missing...

# GHUL_TEST_ILDASM overrides the configuration's ildasm, so a path that
# does not exist has to fail the same way rather than being ignored in favour
# of the shipped copy - which would silently run something other than what was
# asked for.
TEST_PROCESSES=1 GHUL_TEST_ILDASM=/tmp/ghul-test-no-such-ildasm $RUNNER integration-tests/il-expected | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/ildasm-env-missing did not exit 1

    exit 1
fi

if ! grep -q "disassembler not found" actual-output ; then
    echo integration-tests/ildasm-env-missing did not report the missing disassembler

    exit 1
fi

echo integration-tests/ildasm-env-missing: PASS

echo integration-tests/run-in...

# A test carrying run.in has that file written to the program's standard input.
# The program reads to end of input, so this covers the close as well as the
# write: without it the read never returns and the run times out.
TEST_PROCESSES=1 $RUNNER integration-tests/run-in | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/run-in unexpectedly failed

    exit 1
fi

if ! diff integration-tests/run-in/expected-output actual-output ; then
    echo integration-tests/run-in output did not match expected output

    exit 1
fi

echo integration-tests/run-in: PASS


echo integration-tests/run-args...

# A test carrying run.args gives the program that command line, one
# argument a line. The second argument holds a space, so this also covers an
# argument reaching the program whole rather than split in two.
TEST_PROCESSES=1 $RUNNER integration-tests/run-args | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/run-args unexpectedly failed

    exit 1
fi

if ! diff integration-tests/run-args/expected-output actual-output ; then
    echo integration-tests/run-args output did not match expected output

    exit 1
fi

echo integration-tests/run-args: PASS


echo integration-tests/invariant-globalization...

# Every process a test runs gets DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1,
# unless the test carries a cultures file. Each case prints what its program
# was given.
TEST_PROCESSES=1 $RUNNER integration-tests/invariant-globalization | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/invariant-globalization unexpectedly failed

    exit 1
fi

if ! diff integration-tests/invariant-globalization/expected-output actual-output ; then
    echo integration-tests/invariant-globalization output did not match expected output

    exit 1
fi

echo integration-tests/invariant-globalization: PASS


echo integration-tests/run-stderr...

# A test carrying run.err.expected asserts what the program wrote to its
# standard error, which is captured either way but compared only when the
# expectation is there.
TEST_PROCESSES=1 $RUNNER integration-tests/run-stderr | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/run-stderr unexpectedly failed

    exit 1
fi

if ! diff integration-tests/run-stderr/expected-output actual-output ; then
    echo integration-tests/run-stderr output did not match expected output

    exit 1
fi

echo integration-tests/run-stderr: PASS


echo integration-tests/run-stderr-fail...

# ... and reports a difference on that stream as a failure, rather than
# passing because the standard output matched.
TEST_PROCESSES=1 $RUNNER integration-tests/run-stderr-fail | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/run-stderr-fail unexpectedly succeeded

    exit 1
fi

if ! diff integration-tests/run-stderr-fail/expected-output actual-output ; then
    echo integration-tests/run-stderr-fail output did not match expected output

    exit 1
fi

echo integration-tests/run-stderr-fail: PASS


echo integration-tests/run-spacing...

# Run output is compared exactly, so a test whose output is off by one space
# fails, and passes only where it carries ignore-space.
TEST_PROCESSES=1 $RUNNER integration-tests/run-spacing | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/run-spacing unexpectedly succeeded

    exit 1
fi

if ! diff integration-tests/run-spacing/expected-output actual-output ; then
    echo integration-tests/run-spacing output did not match expected output

    exit 1
fi

echo integration-tests/run-spacing: PASS


echo integration-tests/run-exit...

# A test carrying run.exit.expected passes when the program ends with that
# status, which is how a program whose subject is failing is tested at all.
TEST_PROCESSES=1 $RUNNER integration-tests/run-exit | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/run-exit unexpectedly failed

    exit 1
fi

if ! diff integration-tests/run-exit/expected-output actual-output ; then
    echo integration-tests/run-exit output did not match expected output

    exit 1
fi

echo integration-tests/run-exit: PASS


echo integration-tests/run-exit-fail...

# ... and fails when it ends with a different one.
TEST_PROCESSES=1 $RUNNER integration-tests/run-exit-fail | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/run-exit-fail unexpectedly succeeded

    exit 1
fi

if ! diff integration-tests/run-exit-fail/expected-output actual-output ; then
    echo integration-tests/run-exit-fail output did not match expected output

    exit 1
fi

echo integration-tests/run-exit-fail: PASS


echo integration-tests/back-pressure...

# The program fills its error pipe before it has finished reading its input,
# which deadlocks a runner that writes the whole input before reading any
# output. Both pipes have to be drained while the program is still running.
TEST_PROCESSES=1 $RUNNER integration-tests/back-pressure | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/back-pressure unexpectedly failed

    exit 1
fi

if ! diff integration-tests/back-pressure/expected-output actual-output ; then
    echo integration-tests/back-pressure output did not match expected output

    exit 1
fi

echo integration-tests/back-pressure: PASS


echo integration-tests/run-session...

# A test carrying run.session is driven the way a person at a terminal drives
# it: each line is sent when the program is sitting at a prompt, and echoed
# into the transcript there. The same input as a run.in produces the prompts
# with the answers missing, which is what this asserts is no longer captured.
TEST_PROCESSES=1 $RUNNER integration-tests/run-session | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/run-session unexpectedly failed

    exit 1
fi

if ! diff integration-tests/run-session/expected-output actual-output ; then
    echo integration-tests/run-session output did not match expected output

    exit 1
fi

echo integration-tests/run-session: PASS


echo integration-tests/input-conflict...

# run.in and run.session say different things about how input is sent, so a
# test carrying both is refused rather than having both written to the same
# stream. The test also carries a format.expected, because the formatted
# binary is given the input too and is run first: the refusal has to come
# before either of them, not from the run alone.
TEST_PROCESSES=1 $RUNNER integration-tests/input-conflict | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/input-conflict did not exit 1

    exit 1
fi

if ! grep -q "carries both run.in and run.session" actual-output ; then
    echo integration-tests/input-conflict did not report the conflict

    exit 1
fi

echo integration-tests/input-conflict: PASS


echo integration-tests/png-expected...

# The image the test writes is compared against its .expected. That
# expectation was recompressed by another tool, so the two files hold the
# same picture in different bytes: a comparison of the bytes alone would
# reject it, which is the whole reason the images are decoded.
TEST_PROCESSES=1 $RUNNER integration-tests/png-expected | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/png-expected unexpectedly failed

    exit 1
fi

if ! diff integration-tests/png-expected/expected-output actual-output ; then
    echo integration-tests/png-expected output did not match expected output

    exit 1
fi

echo integration-tests/png-expected: PASS

echo integration-tests/png-missing...

# An expectation naming an image the test never wrote is a failure, not a
# comparison quietly skipped.
TEST_PROCESSES=1 $RUNNER integration-tests/png-missing | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/png-missing did not exit 1

    exit 1
fi

if ! grep -q "the test wrote no such file" actual-output ; then
    echo integration-tests/png-missing did not report the missing image

    exit 1
fi

echo integration-tests/png-missing: PASS


echo integration-tests/png-filters...

# One image, written six times, against expectations that encode it with
# each of the five scanline filters in turn. The filters are how a PNG
# describes a line in terms of the bytes left of it and the line above, so
# an expectation from any other tool will use them even though the images
# written here do not.
TEST_PROCESSES=1 $RUNNER integration-tests/png-filters | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/png-filters unexpectedly failed

    exit 1
fi

if ! diff integration-tests/png-filters/expected-output actual-output ; then
    echo integration-tests/png-filters output did not match expected output

    exit 1
fi

echo integration-tests/png-filters: PASS


echo integration-tests/format-pass...

TEST_PROCESSES=1 $RUNNER integration-tests/format-pass | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/format-pass unexpectedly failed

    exit 1
fi

if ! diff integration-tests/format-pass/expected-output actual-output ; then
    echo integration-tests/format-pass output did not match expected output

    exit 1
fi

echo integration-tests/format-pass: PASS


echo integration-tests/format-fail...

TEST_PROCESSES=1 $RUNNER integration-tests/format-fail | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/format-fail unexpectedly succeeded

    exit 1
fi

if ! diff integration-tests/format-fail/expected-output actual-output ; then
    echo integration-tests/format-fail output did not match expected output

    exit 1
fi

echo integration-tests/format-fail: PASS


echo integration-tests/ildasm-not-executable...

# A NuGet package carries no Unix permissions, so the disassembler shipped
# inside the tool arrives without its execute bit and launching it fails with
# "Permission denied" naming a path that exists. Only reproducible against the
# packaged layout, which is what every consumer installs, so the built tool is
# run directly here with the bit cleared.
chmod -x "$ILDASM"

rm -f integration-tests/il-expected/hello-world/il.out

TEST_PROCESSES=1 $RUNNER integration-tests/il-expected | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/ildasm-not-executable unexpectedly failed

    exit 1
fi

if [ ! -x "$ILDASM" ]; then
    echo integration-tests/ildasm-not-executable did not restore the execute bit

    exit 1
fi

echo integration-tests/ildasm-not-executable: PASS

echo integration-tests/run-check...

# A program whose output varies is judged by a run.check rather than by a
# snapshot. The test also carries a run.expected that disagrees, which asserts
# the snapshot is ignored where a recognizer is present rather than both being
# applied.
TEST_PROCESSES=1 $RUNNER integration-tests/run-check | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/run-check unexpectedly failed

    exit 1
fi

if ! diff integration-tests/run-check/expected-output actual-output ; then
    echo integration-tests/run-check output did not match expected output

    exit 1
fi

echo integration-tests/run-check: PASS


echo integration-tests/run-check-fail...

# What the recognizer writes is what the failure report carries, because an
# exit status alone does not say which part of the output was wrong.
TEST_PROCESSES=1 $RUNNER integration-tests/run-check-fail | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/run-check-fail unexpectedly succeeded

    exit 1
fi

if ! diff integration-tests/run-check-fail/expected-output actual-output ; then
    echo integration-tests/run-check-fail output did not match expected output

    exit 1
fi

echo integration-tests/run-check-fail: PASS


echo integration-tests/library-run-files...

# A library is never run, so a file saying what running it produces is a
# mistake. Unreported it reads as a passing assertion, because the expectation
# is simply never compared - which is how a build that emitted nothing could
# pass against an empty run.expected.
TEST_PROCESSES=1 $RUNNER integration-tests/library-run-files | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/library-run-files did not exit 1

    exit 1
fi

if ! diff integration-tests/library-run-files/expected-output actual-output ; then
    echo integration-tests/library-run-files output did not match expected output

    exit 1
fi

echo integration-tests/library-run-files: PASS


echo integration-tests/build-only...

# A test whose test.json sets "run": false is built and not run: the program
# in not-run throws, so running it would fail. A file describing the run
# beside one fails it, as it does a library.
TEST_PROCESSES=1 $RUNNER integration-tests/build-only | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/build-only did not exit 1

    exit 1
fi

if ! diff integration-tests/build-only/expected-output actual-output ; then
    echo integration-tests/build-only output did not match expected output

    exit 1
fi

echo integration-tests/build-only: PASS


echo integration-tests/check-only...

# A configuration that sets check_only type-checks its tests: one that
# compiles passes without being run, whatever its run.expected says, and one
# with a type error fails.
TEST_PROCESSES=1 $RUNNER --config check-only integration-tests/check-only | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/check-only did not exit 1

    exit 1
fi

if ! diff integration-tests/check-only/expected-output actual-output ; then
    echo integration-tests/check-only output did not match expected output

    exit 1
fi

echo integration-tests/check-only: PASS


echo integration-tests/project-tests...

# A directory holding a ghul-project.json is built by ghul-cli, here the
# local tool, and its program run from out/<target>/: the same expectation
# files decide a project test as any other, so one program that runs and
# one that does not build cover both halves.
TEST_PROCESSES=1 $RUNNER --config ghul-cli integration-tests/project-tests | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/project-tests unexpectedly failed

    exit 1
fi

if ! diff integration-tests/project-tests/expected-output actual-output ; then
    echo integration-tests/project-tests output did not match expected output

    exit 1
fi

echo integration-tests/project-tests: PASS


echo integration-tests/project-tests-target...

# --target picks which of a manifest's targets a project test is built for,
# and a project that does not list it is not a test of that target. The run
# then has nothing to do, which fails it.
TEST_PROCESSES=1 $RUNNER --config ghul-cli-llvm integration-tests/project-tests | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/project-tests-target did not fail a run without any tests

    exit 1
fi

if ! grep -q "^0 ran: 0 passed, 0 failed$" actual-output ; then
    echo integration-tests/project-tests-target ran a project that does not list the target

    exit 1
fi

echo integration-tests/project-tests-target: PASS


echo integration-tests/build-targets-direct...

# build_targets makes a variant of a project test built directly, and passes
# over one for a target the run does not cover.
TEST_PROCESSES=1 $RUNNER --config direct-build-targets integration-tests/dotnet-build | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ] || ! grep -q "pass: integration-tests/dotnet-build/hello-world\[dotnet\]" actual-output ; then
    echo integration-tests/build-targets-direct did not build the dotnet variant directly

    exit 1
fi

echo integration-tests/build-targets-direct: PASS

echo integration-tests/build-targets-ghul-cli...

# Under ghul-cli, each project is built for the listed targets its manifest
# lists too.
TEST_PROCESSES=1 $RUNNER --config ghul-cli-build-targets integration-tests/project-tests | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ] || ! grep -q "pass: integration-tests/project-tests/hello\[wasm\]" actual-output ; then
    echo integration-tests/build-targets-ghul-cli did not build the wasm variant

    exit 1
fi

echo integration-tests/build-targets-ghul-cli: PASS


echo integration-tests/project-shared...

# A project variant sits beside the test rather than inside it, so a source
# path the manifest gives relative to the project still reaches the file.
TEST_PROCESSES=1 $RUNNER --config ghul-cli-build-targets integration-tests/project-shared/app | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ] || ! grep -q "pass: integration-tests/project-shared/app\[wasm\]" actual-output ; then
    echo integration-tests/project-shared did not build the variant against its relative source

    exit 1
fi

echo integration-tests/project-shared: PASS


echo integration-tests/own-build-targets...

# A test whose test.json names build_targets runs once per target, in a
# directory of its own, `.targets/<target>/<test>/`, with that target's
# expectation standing in for the plain one: `run.dotnet.expected` is what the
# variant is held to, and the `run.expected` beside it says something else.
TEST_PROCESSES=1 $RUNNER integration-tests/own-build-targets | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/own-build-targets failed

    exit 1
fi

if ! diff integration-tests/own-build-targets/expected-output actual-output ; then
    echo integration-tests/own-build-targets output did not match expected output

    exit 1
fi

if [ ! -f integration-tests/own-build-targets/hello/.targets/dotnet/hello/run.expected ] ; then
    echo integration-tests/own-build-targets did not resolve the expectation into the variant directory

    exit 1
fi

echo integration-tests/own-build-targets: PASS

echo integration-tests/spread...

# Two runs that divide a suite between their targets with --spread build each
# test once between them. A test whose test.json names its targets is not
# divided.
spread_built=0

for target in dotnet wasm ; do
    TEST_PROCESSES=1 $RUNNER --config "spread-$target" --spread dotnet,wasm --commands spread-commands integration-tests/execution-pass integration-tests/own-build-targets | tee actual-output
    spread_built=$((spread_built + $(grep -c execution-pass spread-commands || true)))

    if [ "$target" = dotnet ] && ! grep -q own-build-targets spread-commands ; then
        echo integration-tests/spread left out a test that names its targets

        exit 1
    fi
done

rm -f spread-commands

if [ "$spread_built" != 1 ] ; then
    echo "integration-tests/spread built the test $spread_built times, not once"

    exit 1
fi

if $RUNNER --spread dotnet integration-tests/execution-pass > actual-output ; then
    echo integration-tests/spread accepted a single target

    exit 1
fi

echo integration-tests/spread: PASS

echo integration-tests/own-build-targets-unknown...

# build_targets naming something ghul-test cannot run is reported rather
# than run under whatever target it would have defaulted to.
TEST_PROCESSES=1 $RUNNER integration-tests/own-build-targets-unknown | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/own-build-targets-unknown did not exit 1

    exit 1
fi

if ! grep -q "not run: integration-tests/own-build-targets-unknown/hello: test.json: build_targets names wasm32, which is not a target ghul-test can run" actual-output ; then
    echo integration-tests/own-build-targets-unknown did not report the unknown target

    exit 1
fi

echo integration-tests/own-build-targets-unknown: PASS

echo integration-tests/own-build-targets-flags...

# A test cannot name its target twice: once in its flags and again in its
# build_targets.
TEST_PROCESSES=1 $RUNNER integration-tests/own-build-targets-flags | tee actual-output

if [ "${PIPESTATUS[0]}" != "1" ]; then
    echo integration-tests/own-build-targets-flags did not exit 1

    exit 1
fi

if ! grep -q "not run: integration-tests/own-build-targets-flags/hello: test.json names build_targets and its flags name a target too" actual-output ; then
    echo integration-tests/own-build-targets-flags did not report the target named twice

    exit 1
fi

echo integration-tests/own-build-targets-flags: PASS

echo integration-tests/target-flags...

# A configuration's target flags are added to every run a test's build_targets
# produces for that target: the test prints a second line only when built with --define extra.
TEST_PROCESSES=1 $RUNNER --config extra-define integration-tests/target-flags | tee actual-output

if [ "${PIPESTATUS[0]}" != "0" ]; then
    echo integration-tests/target-flags failed

    exit 1
fi

if ! grep -q "pass: integration-tests/target-flags/hello\[dotnet\]" actual-output ; then
    echo integration-tests/target-flags did not pass the test with the extra flags

    exit 1
fi

echo integration-tests/target-flags: PASS

echo integration-tests/configurations...

# A run names a configuration from the ghul-test.json at or above the working
# directory, and the configuration says where the compiler and the runtime
# come from, so CI has no bearing on it. Run from the fixture directory, with
# CI unset, so nothing but the configuration can be choosing.
CONFIG_RUNNER="${GHUL_TEST_RUNNER:-dotnet $(pwd)/bin/Debug/net10.0/ghul-test.dll}"

expect_configuration_pass() {
    local name=$1
    shift

    (cd integration-tests/configurations && env -u CI TEST_PROCESSES=1 $CONFIG_RUNNER "$@") | tee actual-output

    if [ "${PIPESTATUS[0]}" != "0" ]; then
        echo integration-tests/configurations: $name failed
        exit 1
    fi

    if ! grep -q "all tests passed" actual-output ; then
        echo integration-tests/configurations: $name did not pass its tests
        exit 1
    fi
}

expect_configuration_problem() {
    local name=$1 problem=$2
    shift 2

    (cd integration-tests/configurations && env -u CI TEST_PROCESSES=1 $CONFIG_RUNNER "$@") | tee actual-output

    if [ "${PIPESTATUS[0]}" != "1" ]; then
        echo integration-tests/configurations: $name did not exit 1
        exit 1
    fi

    if ! grep -q -- "$problem" actual-output ; then
        echo integration-tests/configurations: $name did not report: $problem
        exit 1
    fi
}

expect_configuration_pass "named" --config tool tests
expect_configuration_pass "default" tests
expect_configuration_pass "extended" --config extended tests
expect_configuration_pass "target flags" --config with-target-flags ../target-flags

expect_configuration_problem "run targets, passing every test over" "no tests ran" --config wasm-only tests

if ! grep -q "^1 skipped: 1 for a target this run doesn't build$" actual-output ; then
    echo integration-tests/configurations: run targets did not pass the dotnet test over
    exit 1
fi

expect_configuration_pass "run targets, keeping a variant" --config dotnet-only ../own-build-targets

if ! grep -q "pass: ../own-build-targets/hello\[dotnet\]" actual-output ; then
    echo integration-tests/configurations: run targets did not keep the dotnet variant
    exit 1
fi

expect_configuration_pass "build targets, resolving per-target expectations" --config build-targets ../build-targets

if ! grep -q "pass: ../build-targets/hello\[dotnet\]" actual-output || ! grep -q "^1 skipped: 1 for a target this run doesn't build$" actual-output ; then
    echo integration-tests/configurations: build targets did not build the dotnet variant and pass the wasm one over
    exit 1
fi

expect_configuration_pass "build targets, a test naming its target run in place" --config build-targets ../build-targets-named

if ! grep -q "pass: ../build-targets-named/hello$" actual-output ; then
    echo integration-tests/configurations: build targets made a variant of a test that names its target
    exit 1
fi

expect_configuration_pass "build targets, a test's own winning" --config build-targets ../own-build-targets

if ! grep -q "^1 ran: 1 passed, 0 failed$" actual-output || grep -q "skipped" actual-output || grep -q "own-build-targets.*win over" actual-output ; then
    echo integration-tests/configurations: build targets did not report the own build_targets of a test winning
    exit 1
fi

expect_configuration_problem "a tag no test has" "no tests ran" --config dotnet-only --tag no-such-tag ../own-build-targets

if ! grep -q "^1 skipped: 1 left out by the tag filter$" actual-output ; then
    echo integration-tests/configurations: a tag filter did not count the test it left out
    exit 1
fi

# One part of a suite can be empty without anything being wrong.
expect_configuration_pass "an empty shard" --config wasm-only --shard 1/1 tests
expect_configuration_pass "an empty share of a spread" --config wasm-only --spread dotnet,wasm tests
expect_configuration_pass "every test excluded" --config wasm-only --not-tag no-such-tag tests

mkdir -p integration-tests/configurations/disabled-tests/hello
echo '{}' > integration-tests/configurations/disabled-tests/hello/test.json
touch integration-tests/configurations/disabled-tests/hello/disabled

expect_configuration_pass "a disabled test" --config tool disabled-tests

rm -f integration-tests/configurations/disabled-tests/hello/{test.json,disabled}
rmdir integration-tests/configurations/disabled-tests/hello integration-tests/configurations/disabled-tests

expect_configuration_problem "unknown build target" "build_targets names cobol" --config build-targets-unknown ../build-targets

expect_configuration_problem "unknown run target" "run_targets names cobol" --config unknown-target tests

# A test's test.json holds configuration keys for that test alone: a key it
# sets replaces the configuration's, and one it leaves out keeps it.
expect_configuration_pass "test settings" --config settings settings-tests

if ! grep -q "pass: settings-tests/inherits$" actual-output || ! grep -q "pass: settings-tests/overrides$" actual-output ; then
    echo integration-tests/configurations: test settings did not keep the configuration flags in one test and replace them in the other
    exit 1
fi

if ! grep -q "pass: settings-tests/variants\[dotnet\]" actual-output || ! grep -q "^1 skipped: 1 for a target this run doesn't build$" actual-output ; then
    echo integration-tests/configurations: test settings did not build a variant per build target
    exit 1
fi

# A test's optimise comes after the configuration's flags for the target, so
# it is the level the compiler takes.
rm -f integration-tests/configurations/compiler-arguments
(cd integration-tests/configurations && env -u CI TEST_PROCESSES=1 $CONFIG_RUNNER --config recorded-llvm llvm-settings 2>&1) > actual-output

if [ "$(grep -A1 -x -- "--optimise" integration-tests/configurations/compiler-arguments | grep -vx -- "--optimise" | grep -v -- '^--$' | tail -1)" != "2" ] ; then
    cat actual-output
    echo integration-tests/configurations: a test's optimise did not come after the configuration's
    exit 1
fi

# commands_match <configuration> <tests>: --commands writes exactly the
# arguments a run of the same configuration hands its compiler.
commands_match() {
    local name=$1 tests=$2

    rm -f integration-tests/configurations/compiler-arguments integration-tests/configurations/commands.jsonl
    (cd integration-tests/configurations && env -u CI TEST_PROCESSES=1 $CONFIG_RUNNER --config "$name" "$tests" 2>&1) > actual-output
    (cd integration-tests/configurations && env -u CI TEST_PROCESSES=1 $CONFIG_RUNNER --config "$name" --commands commands.jsonl "$tests" 2>&1) >> actual-output

    if [ "$(wc -l < integration-tests/configurations/commands.jsonl)" != 1 ] ; then
        cat actual-output
        echo integration-tests/configurations: --commands with $name did not write one command for $tests
        exit 1
    fi

    # Node rather than jq, which the CI image does not have.
    if ! node -e '
        const c = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
        for (const a of [...c.options, ...c.sources, "-o", c.output]) console.log(a);
    ' integration-tests/configurations/commands.jsonl | diff - integration-tests/configurations/compiler-arguments ; then
        cat actual-output
        echo integration-tests/configurations: --commands with $name differs from what a run hands the compiler
        exit 1
    fi

    if ! grep -q "1 build commands written to commands.jsonl" actual-output ; then
        cat actual-output
        echo integration-tests/configurations: --commands with $name did not report what it wrote
        exit 1
    fi

    rm -f integration-tests/configurations/commands.jsonl
}

commands_match recorded-llvm llvm-settings
commands_match recorded tests

expect_test_settings_problem() {
    local name=$1 problem=$2

    (cd integration-tests/configurations && env -u CI TEST_PROCESSES=1 $CONFIG_RUNNER "bad-settings/$name") | tee actual-output

    if [ "${PIPESTATUS[0]}" != "1" ]; then
        echo integration-tests/configurations: test settings $name did not exit 1
        exit 1
    fi

    if ! grep -q -- "$problem" actual-output ; then
        echo integration-tests/configurations: test settings $name did not report: $problem
        exit 1
    fi
}

expect_test_settings_problem retired-ghulflags "has a ghulflags file, which is no longer read; put its contents in the flags of a test.json"
expect_test_settings_problem retired-targets "has a targets file, which is no longer read; put its contents in the build_targets of a test.json"
expect_test_settings_problem run-wide "compiler says how the whole run is made, so a test cannot set it"
expect_test_settings_problem unknown "check-only is not a configuration key"
expect_test_settings_problem bad-optimise "optimise must be 0, 1, 2 or 3"

# recorded_arguments <configuration> [options...]: runs the configuration,
# whose compiler records what it was given and fails, and leaves the
# arguments in compiler-arguments and the run's output, stderr too, in
# actual-output.
recorded_arguments() {
    local name=$1
    shift

    rm -f integration-tests/configurations/compiler-arguments
    (cd integration-tests/configurations && env -u CI TEST_PROCESSES=1 $CONFIG_RUNNER --config "$name" "$@" tests 2>&1) > actual-output

    if [ ! -f integration-tests/configurations/compiler-arguments ] ; then
        cat actual-output
        echo integration-tests/configurations: $name did not run its compiler
        exit 1
    fi
}

recorded_arguments recorded

if ! grep -qx -- "-a" integration-tests/configurations/compiler-arguments ; then
    echo integration-tests/configurations: recorded was not handed the reference assemblies
    exit 1
fi

if ! grep -q "^compiler under test: $(pwd)/integration-tests/configurations/record-compiler.sh --v3 --test-run$" actual-output || ! grep -q "^targets: every target a test names$" actual-output ; then
    cat actual-output
    echo integration-tests/configurations: recorded did not report its compiler and targets
    exit 1
fi

# Three tests sharing their arguments: the first two are built as before and
# the third by a fork server, started with the arguments they share, handed
# a response file with the test's sources and output, and the test's
# directory. The served build fails, so the test is built again as before.
rm -f integration-tests/configurations/compiler-arguments integration-tests/configurations/fork-server-arguments integration-tests/configurations/fork-requests
(cd integration-tests/configurations && env -u CI TEST_PROCESSES=1 $CONFIG_RUNNER --verbose --config recorded-fork fork-tests 2>&1) > actual-output

if ! grep -q "^1 fork servers compiled 1 of the [0-9]* builds: 1 from a snapshot, 0 cold$" actual-output ; then
    cat actual-output
    echo integration-tests/configurations: recorded-fork did not serve the third build from one fork server
    exit 1
fi

if grep -q "test.ghul" integration-tests/configurations/fork-server-arguments || ! grep -qx -- "--target" integration-tests/configurations/fork-server-arguments ; then
    cat integration-tests/configurations/fork-server-arguments
    echo integration-tests/configurations: recorded-fork did not start its server with the arguments the tests share
    exit 1
fi

if ! grep -qx "directory $(pwd)/integration-tests/configurations/fork-tests/c" integration-tests/configurations/fork-requests || ! grep -qx "test.ghul" integration-tests/configurations/fork-requests || ! grep -qx "binary.wasm" integration-tests/configurations/fork-requests ; then
    cat integration-tests/configurations/fork-requests
    echo integration-tests/configurations: recorded-fork did not send the third test its sources, output and directory
    exit 1
fi

if ! grep -q "fail: fork-tests/c" actual-output || grep -q "⚠️" actual-output ; then
    cat actual-output
    echo integration-tests/configurations: recorded-fork did not fail a test that fails built both ways
    exit 1
fi

rm -f integration-tests/configurations/fork-server-arguments integration-tests/configurations/fork-requests

# The same for project builds of a target other than dotnet: the third
# project's build goes to the fork server, run in its variant's directory.
(cd integration-tests/configurations && env -u CI TEST_PROCESSES=1 $CONFIG_RUNNER --verbose --config recorded-fork-direct fork-projects 2>&1) > actual-output

if ! grep -q "^1 fork servers compiled 1 of the [0-9]* builds: 1 from a snapshot, 0 cold$" actual-output || ! grep -qx "directory $(pwd)/integration-tests/configurations/fork-projects/.targets-c-wasm" integration-tests/configurations/fork-requests || ! grep -qx "binary.wasm" integration-tests/configurations/fork-requests ; then
    cat actual-output
    cat integration-tests/configurations/fork-requests
    echo integration-tests/configurations: recorded-fork-direct did not serve the third project build from a fork server
    exit 1
fi

rm -f integration-tests/configurations/fork-server-arguments integration-tests/configurations/fork-requests

# recorded_loader <test>: runs the recorded-loader configuration on one of
# its wasm tests, as recorded_arguments does.
recorded_loader() {
    rm -f integration-tests/configurations/compiler-arguments
    (cd integration-tests/configurations && env -u CI TEST_PROCESSES=1 $CONFIG_RUNNER --config recorded-loader "wasm-tests/$1" 2>&1) > actual-output

    if [ ! -f integration-tests/configurations/compiler-arguments ] ; then
        cat actual-output
        echo integration-tests/configurations: recorded-loader did not run its compiler for $1
        exit 1
    fi
}

recorded_loader stub

if ! grep -qx -- "$(pwd)/integration-tests/configurations/loader-library/loader.mjs" integration-tests/configurations/compiler-arguments || grep -q -- "--library-source" integration-tests/configurations/compiler-arguments ; then
    echo integration-tests/configurations: recorded-loader did not give a wasm test with its own core the loader alone
    exit 1
fi

if ! grep -q "^wasm loader: $(pwd)/integration-tests/configurations/loader-library/loader.mjs$" actual-output ; then
    cat actual-output
    echo integration-tests/configurations: recorded-loader did not name its loader in the header
    exit 1
fi

recorded_loader named

if [ "$(grep -cx -- "--wasm-loader" integration-tests/configurations/compiler-arguments)" != 1 ] || ! grep -qx "own.mjs" integration-tests/configurations/compiler-arguments ; then
    echo integration-tests/configurations: recorded-loader replaced the loader a test names
    exit 1
fi

recorded_arguments recorded-no-references

if grep -qx -- "-a" integration-tests/configurations/compiler-arguments ; then
    echo integration-tests/configurations: recorded-no-references was handed reference assemblies
    exit 1
fi

# --compiler names the compiler; the configuration still says what it is given.
recorded_arguments recorded-no-references --compiler "$(pwd)/integration-tests/configurations/record-compiler.sh"

if grep -qx -- "-a" integration-tests/configurations/compiler-arguments ; then
    echo integration-tests/configurations: --compiler overrode reference_assemblies
    exit 1
fi

rm -f integration-tests/configurations/compiler-arguments

(cd integration-tests/configurations && env -u CI -u TEST_PROCESSES $CONFIG_RUNNER --verbose --config three-processes tests) | tee actual-output

if ! grep -q "using 3 processes to run tests" actual-output ; then
    echo integration-tests/configurations: three-processes did not run three at once
    exit 1
fi

expect_configuration_problem "bad reference_assemblies" "reference_assemblies must be true or false" --config bad-references tests
expect_configuration_problem "no processes" "processes must be a whole number of at least 1" --config no-processes tests

expect_configuration_problem "unknown" "has no configuration named nightly" --config nightly tests
expect_configuration_problem "incomplete" "names its runtime" --config no-runtime tests
expect_configuration_problem "with --ci" "--ci was removed in ghul-test 6.0.0" --config tool --ci tests

echo integration-tests/configurations: PASS

exit 0
