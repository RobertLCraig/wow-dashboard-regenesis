<?php

it('renders the Umami tag in production', function () {
    app()->detectEnvironment(fn () => 'production');

    $this->get('/')->assertOk()->assertSee('cdf54f7a-885a-4190-b7ab-da8c52b68337', false);
});

it('leaves the Umami tag out outside production', function () {
    $this->get('/')->assertOk()->assertDontSee('stats.enhanceify.co.uk', false);
});
