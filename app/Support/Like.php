<?php

namespace App\Support;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;

class Like
{
    /**
     * Keep the rows whose column contains the text, read literally.
     *
     * In LIKE, "%" and "_" are wildcards: a search for "100%" or for the address
     * "jean_dupont@..." matched other rows too. They are escaped with "!", given
     * explicitly with ESCAPE because SQLite has no default escape character
     * (MySQL and MariaDB accept the same clause).
     *
     * @template TModel of Model
     *
     * @param  Builder<TModel>  $query
     * @return Builder<TModel>
     */
    public static function contains(Builder $query, string $column, string $text, string $boolean = 'and'): Builder
    {
        $pattern = '%'.str_replace(['!', '%', '_'], ['!!', '!%', '!_'], $text).'%';

        return $query->whereRaw($query->getQuery()->getGrammar()->wrap($column)." like ? escape '!'", [$pattern], $boolean);
    }
}
