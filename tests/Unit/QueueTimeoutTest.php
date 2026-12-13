<?php

use App\Jobs\ClassifyTicket;
use App\Jobs\DetectDuplicates;
use App\Jobs\SuggestReply;

/*
 * A worker hands a job to another worker once retry_after has passed, even if the first
 * one is still running it: the AI would then be called twice for the same ticket.
 * Laravel asks for retry_after to stay longer than the timeout of every job.
 */
test('the database queue never hands a job that is still running to a second worker', function (string $job) {
    $timeout = (new ReflectionClass($job))->getProperty('timeout')->getDefaultValue();

    expect(config('queue.connections.database.retry_after'))->toBeGreaterThan($timeout);
})->with([ClassifyTicket::class, DetectDuplicates::class, SuggestReply::class]);
