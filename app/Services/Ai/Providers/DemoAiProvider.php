<?php

namespace App\Services\Ai\Providers;

use App\Services\Ai\AiProvider;
use App\Services\Ai\AiResponse;

/**
 * The AI of the public demo: a simulation that never leaves the machine and costs nothing.
 *
 * It is deterministic: the same ticket always gets the same answer. The category comes
 * from keywords of the ticket, the priority from words of urgency. Reply suggestions and
 * duplicate checks answer "nothing found". Every answer matches the JSON schema it receives,
 * so it goes through the same validation as a real answer.
 */
class DemoAiProvider implements AiProvider
{
    /** Keywords of each category, checked in this order: the first match wins. */
    private const KEYWORDS = [
        'messagerie' => ['outlook', 'messagerie', 'e-mail', 'courriel', 'boîte mail', 'mail'],
        'acces-comptes' => ['mot de passe', 'identifiant', 'verrouill', 'compte', 'accès', 'droits'],
        'reseau' => ['wi-fi', 'wifi', 'vpn', 'réseau', 'internet', 'partage'],
        'materiel' => ['imprimante', 'écran', 'clavier', 'souris', 'ordinateur', 'portable', 'batterie', 'scanner'],
        'logiciel' => ['logiciel', 'application', 'excel', 'word', 'mise à jour', 'installer', 'licence'],
    ];

    private const URGENT = ['urgent', 'bloqué', 'bloquant', 'impossible', 'panne', 'plus rien', 'tout le service'];

    public function name(): string
    {
        return 'demo';
    }

    public function model(): string
    {
        return 'simulation';
    }

    public function complete(string $systemPrompt, string $userPrompt, ?array $jsonSchema = null): AiResponse
    {
        $ticket = $this->ticketText($userPrompt);
        $category = $this->category($ticket);
        $answer = [];

        foreach ($jsonSchema['properties'] ?? [] as $field => $definition) {
            /** @var list<string|int> $allowed */
            $allowed = $definition['enum'] ?? [];

            $answer[$field] = match (true) {
                $field === 'category' => $this->allowedOr($category ?? 'autre', $allowed),
                $field === 'priority' => $this->allowedOr($this->isUrgent($ticket) ? 'high' : 'normal', $allowed),
                $field === 'confidence' => $category === null ? 0.55 : 0.86,
                ($definition['type'] ?? null) === 'array' => [],
                ($definition['type'] ?? null) === 'boolean' => false,
                ($definition['type'] ?? null) === 'number' => 0.5,
                default => $allowed[0] ?? '',
            };
        }

        // Rough size of a real call, so that the AI log of the demo looks like one.
        $inputTokens = intdiv(mb_strlen($systemPrompt.$userPrompt), 4);

        return new AiResponse((string) json_encode($answer), $inputTokens, 40, $this->model());
    }

    /**
     * The text between the <ticket> tags when there are some, otherwise the whole prompt, in lower case.
     */
    private function ticketText(string $prompt): string
    {
        $text = preg_match('/<ticket>(.*)<\/ticket>/s', $prompt, $matches) === 1 ? $matches[1] : $prompt;

        // Placeholders of the masked personal data ("[e-mail]"...) are no clue about the category.
        return mb_strtolower((string) preg_replace('/\[[^\]]*\]/u', ' ', $text));
    }

    private function category(string $text): ?string
    {
        foreach (self::KEYWORDS as $slug => $words) {
            foreach ($words as $word) {
                if (str_contains($text, $word)) {
                    return $slug;
                }
            }
        }

        return null;
    }

    private function isUrgent(string $text): bool
    {
        foreach (self::URGENT as $word) {
            if (str_contains($text, $word)) {
                return true;
            }
        }

        return false;
    }

    /**
     * @param  list<string|int>  $allowed
     */
    private function allowedOr(string $value, array $allowed): string|int
    {
        if ($allowed === [] || in_array($value, $allowed, true)) {
            return $value;
        }

        return in_array('autre', $allowed, true) ? 'autre' : $allowed[0];
    }
}
