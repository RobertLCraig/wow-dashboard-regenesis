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

it('gives the bash deploy route wherever a deploy command is given', function () {
    $readme = file_get_contents(base_path('README.md'));
    preg_match('/^### 7\. First deploy\s*$(.*?)(?=^#{2,3} )/ms', $readme, $m);

    expect($m[1] ?? '')->toContain('bash deploy-local.sh')
        ->and(file_get_contents(base_path('docs/ops-runbook.md')))->toContain('deploy-local.sh');
});
