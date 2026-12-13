<?php

namespace App\Services\Ai;

/**
 * The answer of a provider, with the usage figures needed for the AI log.
 */
final readonly class AiResponse
{
    public function __construct(
        public string $text,
        public int $inputTokens,
        public int $outputTokens,
        // The model that really answered: it can differ from the one asked for (fallback).
        public string $model,
    ) {}

    /**
     * The answer read as JSON, or null when it is not a JSON object or list.
     * Some models wrap their JSON in a Markdown code block (```json ... ```): it is removed first.
     *
     * @return array<mixed>|null
     */
    public function json(): ?array
    {
        $data = json_decode(trim((string) preg_replace('/^```(?:json)?\s*|\s*```$/u', '', trim($this->text))), true);

        return is_array($data) ? $data : null;
    }
}
