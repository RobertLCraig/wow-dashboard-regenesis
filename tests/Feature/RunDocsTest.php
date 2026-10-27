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

function runDocsCard(string $number): string
{
    $files = glob(base_path("docs/board/*/{$number}-*.md"));
    expect($files)->toHaveCount(1);

    return file_get_contents($files[0]);
}

function expectNoWindowsRunCommand(string $text): void
{
    expect($text)
        ->not->toMatch('/\.bat\b/i')
        ->not->toMatch('/\bC:[\\\\\/]/i')
        ->not->toMatch('/powershell|pwsh/i');
}

it('names no windows-only run command in the handover or an open card plan', function () {
    $pickUp = runDocsSection(file_get_contents(base_path('docs/HANDOVER.md')), 'How to pick up');

    expect($pickUp)
        ->toContain('vendor/bin/pest')
        ->toContain('vendor/bin/pint --test');
    expectNoWindowsRunCommand($pickUp);
});

// The card half of criterion #1. A loop build cannot edit a card (ProgressBoard reverts it),
// so card 0038's Plan leaves these two Plans to an attended session. Remove the skip once done.
it('names no windows-only run command in the plan of card', function (string $number) {
    expectNoWindowsRunCommand(runDocsSection(runDocsCard($number), 'Plan'));
})->with(['0025', '0037'])
    ->skip('card 0038: the Plans of cards 0025 and 0037 need an attended session to rewrite');
