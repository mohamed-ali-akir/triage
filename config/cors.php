<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Cross-origin requests (CORS)
    |--------------------------------------------------------------------------
    |
    | The API is called by the Android and iOS applications, which are not web pages: it
    | needs no CORS header at all. Without this file, Laravel answers
    | "Access-Control-Allow-Origin: *" on every /api/* route, which invites any
    | website to call the API from the browser of a visitor.
    |
    | No path is opened here. To serve a web front end one day, list its paths
    | and its exact origin, never "*".
    |
    */

    'paths' => [],

    'allowed_methods' => ['*'],

    'allowed_origins' => [],

    'allowed_origins_patterns' => [],

    'allowed_headers' => ['*'],

    'exposed_headers' => [],

    'max_age' => 0,

    'supports_credentials' => false,

];
