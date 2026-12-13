@props(['for'])

<label for="{{ $for }}" {{ $attributes->class('block text-sm font-medium text-slate-700') }}>{{ $slot }}</label>
