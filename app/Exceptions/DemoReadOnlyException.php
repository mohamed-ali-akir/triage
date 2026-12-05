<?php

namespace App\Exceptions;

use Symfony\Component\HttpKernel\Exception\AccessDeniedHttpException;

/**
 * Something tried to write while the public demo is read-only.
 * A 403: the API renders it as JSON, the website as an error page.
 */
class DemoReadOnlyException extends AccessDeniedHttpException
{
    public const MESSAGE = 'Démo en lecture seule : rien n\'est enregistré.';

    public function __construct(string $message = self::MESSAGE)
    {
        parent::__construct($message);
    }
}
