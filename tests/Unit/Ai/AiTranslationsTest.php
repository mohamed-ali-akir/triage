<?php

use App\Services\Ai\AiProviderException;
use Illuminate\Support\Facades\Lang;

/**
 * The error codes written to the AI log that need no detail to be built:
 * every one of them has a French label in the administration.
 *
 * @return array<string, array{string}>
 */
function aiErrorCodes(): array
{
    $codes = ['invalid_output' => ['invalid_output']];

    foreach ((new ReflectionClass(AiProviderException::class))->getMethods(ReflectionMethod::IS_STATIC) as $method) {
        if ($method->getNumberOfRequiredParameters() === 0) {
            $code = $method->invoke(null)->errorCode;
            $codes[$code] = [$code];
        }
    }

    return $codes;
}

test('every error code of the AI log has a French label', function (string $code) {
    app()->setLocale('fr');

    expect(Lang::has("ai.errors.{$code}"))->toBeTrue();
})->with(aiErrorCodes());
