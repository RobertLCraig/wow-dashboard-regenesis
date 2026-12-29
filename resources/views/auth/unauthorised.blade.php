<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <title>Not authorised | Regenesis</title>
    <link rel="icon" type="image/webp" href="{{ asset('favicon.webp') }}">
    <link rel="icon" type="image/png" href="{{ asset('favicon.png') }}">
    <link rel="apple-touch-icon" href="{{ asset('img/brand/phoenix-emoji.png') }}">
    <style>
        body{font-family:ui-sans-serif,system-ui,sans-serif;background:#0f0f17;color:#e6e6f0;margin:0;min-height:100vh;display:grid;place-items:center;text-align:center;padding:2rem;}
        .card{max-width:480px;}
        .brand{margin:0 0 1.5rem;}
        .brand img{max-width:200px;height:auto;}
        h1{font-size:1.5rem;}
        p{color:#aaa;line-height:1.6;}
        a{color:#5865F2;}
    </style>
@include('partials.umami')
</head>
<body>
<div class="card">
    <div class="brand">
        <picture>
            <source srcset="{{ asset('img/brand/phoenix-wordmark.webp') }}" type="image/webp">
            <img src="{{ asset('img/brand/phoenix-wordmark.png') }}" alt="Regenesis" width="200">
        </picture>
    </div>
    <h1>You don't have access</h1>
    <p>This dashboard is restricted to the Regenesis Discord server. You need the guild member role for Social and the Roster, or a Raid Leader, Officer, Big6, or GuildMaster role for the rest.</p>
    <p>If you should have access, ask an officer to verify your role assignment, then <a href="{{ route('auth.discord.start') }}">sign in again</a>.</p>
</div>
</body>
</html>
