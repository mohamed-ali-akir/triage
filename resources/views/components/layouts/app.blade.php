@props(['title' => null])

<!DOCTYPE html>
<html lang="{{ str_replace('_', '-', app()->getLocale()) }}">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="csrf-token" content="{{ csrf_token() }}">
    <title>{{ $title ? $title.' — ' : '' }}{{ config('app.name') }}</title>
    @vite('resources/css/app.css')
</head>
<body class="min-h-screen bg-slate-50 text-slate-900 antialiased">
    @if (config('demo.enabled'))
        <div role="note" class="border-b border-amber-200 bg-amber-50 px-4 py-2 text-center text-sm text-amber-900">
            <strong>Mode démo</strong> : données fictives, lecture seule (rien n'est enregistré), aucun e-mail
            envoyé, IA simulée. Remise à zéro chaque nuit.
        </div>
    @endif

    <x-layouts.navigation />

    <main class="mx-auto max-w-6xl px-4 py-8 sm:px-6">
        <x-flash />

        {{ $slot }}
    </main>
</body>
</html>
