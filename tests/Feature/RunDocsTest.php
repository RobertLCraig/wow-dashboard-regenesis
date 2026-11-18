<?php

// Card 0038: dev work is moving to the Ubuntu VM, which has no pwsh and no Herd.
// The run commands a session reads must work there too.

function runDocsSection(string $markdown, string $heading): string
{
    if (! preg_match('/^## '.preg_quote($heading, '/').'\s*$(.*?)(?=^## |\z)/ms', $markdown, $m)) {
        throw new RuntimeException("No '## {$heading}' section.");
    }

    return $m[1];
}

function expectNoWindowsRunCommand(string $text): void
{
    expect($text)
        ->not->toMatch('/\.bat\b/i')
        ->not->toMatch('/\bC:[\\\\\/]/i')
        ->not->toMatch('/powershell|pwsh/i');
}

it('names no windows-only run command in the handover pick-up section', function () {
    $pickUp = runDocsSection(file_get_contents(base_path('docs/HANDOVER.md')), 'How to pick up');

    expect($pickUp)
        ->toContain('vendor/bin/pest')
        ->toContain('vendor/bin/pint --test');
    expectNoWindowsRunCommand($pickUp);
});

// Cards 0025 and 0037 left docs/board/ on 2026-11-03 (commit 791b434) and are now board tasks
// RG-0025 and RG-0037 in Postgres. A test may not call that service, so their Plans are checked
// by hand on the board, not here.

/** Every line inside a fenced code block, so a command is checked wherever in the file it sits. */
function runDocsCodeLines(string $markdown): array
{
    preg_match_all('/^```[^\n]*\n(.*?)^```/ms', $markdown, $m);

    return array_values(array_filter(
        explode("\n", implode("\n", $m[1])),
        fn (string $line) => trim($line) !== '',
    ));
}

/** Rob, 2026-11-03: docs are written for ubuntu-dev first; a laptop-only step says so on its line. */
function expectWindowsLinesLabelled(array $lines): void
{
    foreach ($lines as $line) {
        if (preg_match('/\.bat\b|\bC:[\\\\\/]|powershell|pwsh/i', $line)) {
            expect($line)->toContain('laptop only');
        }
    }
}

it('labels every windows-only command in a handover code block laptop only', function () {
    $lines = runDocsCodeLines(file_get_contents(base_path('docs/HANDOVER.md')));

    // A parse that found no code would pass this vacuously.
    expect(preg_grep('/^vendor\/bin\/pest\b/', $lines))->not->toBeEmpty();
    expectWindowsLinesLabelled($lines);
});

it('gives handover shell commands that run as written, with no <placeholder> for bash to read as a redirect', function () {
    preg_match_all('/^```(?:sh|bash|shell)\n(.*?)^```/ms', file_get_contents(base_path('docs/HANDOVER.md')), $m);
    $lines = array_filter(explode("\n", implode("\n", $m[1])), fn (string $line) => trim($line) !== '');

    expect($lines)->not->toBeEmpty();
    foreach ($lines as $line) {
        // Only the command is run; a trailing "# ..." comment may say anything.
        $command = preg_replace('/(^|\s)#.*$/', '', $line);
        expect($command)->not->toMatch('/<[^>\s]+>/');
    }
});

it('names in the handover current state only board commands that the what next block gives', function () {
    $handover = file_get_contents(base_path('docs/HANDOVER.md'));
    preg_match_all('/`board[: ](\w+)/', runDocsSection($handover, 'Current state'), $named);
    $given = implode("\n", runDocsCodeLines(runDocsSection($handover, "What's next (in order)")));

    // A Current state that names no board command would pass this vacuously.
    expect($named[1])->not->toBeEmpty();
    foreach ($named[1] as $command) {
        expect($given)->toMatch('/^board '.preg_quote($command, '/').'\b/m');
    }
});

it('sends no handover reader to an empty card folder for work, and names the board instead', function () {
    $handover = file_get_contents(base_path('docs/HANDOVER.md'));
    $queues = ['todo', 'in-progress', 'ai-review', 'human-review'];

    // The queue folders emptied when the cards became board tasks (commit 791b434). A folder that
    // holds a card again may be named; only an empty one sends the reader to nothing.
    foreach ($queues as $queue) {
        if (glob(base_path("docs/board/{$queue}/*.md")) === []) {
            expect($handover)->not->toContain("docs/board/{$queue}/");
        }
    }
    expect(runDocsSection($handover, 'Blockers / open questions'))->toContain('board status');
});

it('gives the bash route first in the README Deploy section and labels the pwsh lines laptop only', function () {
    $lines = runDocsCodeLines(runDocsSection(file_get_contents(base_path('README.md')), 'Deploy'));
    $commands = array_values(array_filter($lines, fn (string $line) => ! str_starts_with(ltrim($line), '#')));

    expect($commands[0] ?? '')->toStartWith('bash deploy-local.sh');
    expectWindowsLinesLabelled($lines);
});

it('gives the bash deploy route in the README First deploy section and the ops runbook', function () {
    $readme = file_get_contents(base_path('README.md'));
    preg_match('/^### 7\. First deploy\s*$(.*?)(?=^#{2,3} )/ms', $readme, $m);

    expect($m[1] ?? '')->toContain('bash deploy-local.sh')
        ->and(file_get_contents(base_path('docs/ops-runbook.md')))->toContain('deploy-local.sh');
});
