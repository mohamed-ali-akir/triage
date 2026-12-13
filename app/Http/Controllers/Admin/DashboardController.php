<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Services\Dashboard\DashboardStatistics;
use Illuminate\Support\Facades\Cache;
use Illuminate\View\View;

class DashboardController extends Controller
{
    // The delays read every ticket: they are computed once, then kept this long.
    private const DELAYS_KEPT_SECONDS = 300;

    public function index(DashboardStatistics $statistics): View
    {
        // Numbers only in the cache (config/cache.php refuses to rebuild PHP objects).
        // The other figures are one grouped query each and stay live.
        $delays = Cache::remember('dashboard.delays', self::DELAYS_KEPT_SECONDS, fn (): array => $statistics->delays());

        return view('admin.dashboard.index', [
            'ticketsByStatus' => $statistics->ticketsByStatus(),
            'ticketsByCategory' => $statistics->ticketsByCategory(),
            'averageMinutesToTake' => $delays['take'],
            'averageMinutesToResolve' => $delays['resolve'],
            'sla' => $delays['sla'],
            'satisfaction' => $statistics->satisfaction(),
            'suggestions' => $statistics->suggestionsByStatus(),
            'aiUsageByDay' => $statistics->aiUsageByDay(),
            'aiUsageByPurpose' => $statistics->aiUsageByPurpose(),
        ]);
    }
}
