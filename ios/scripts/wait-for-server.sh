#!/usr/bin/env bash
# Waits until a server answers on a URL, for a bounded time, and says how long it took.
#
#   wait-for-server.sh <url> <timeout in seconds> <server log> [pid of the server]
#
# A fixed pause is not enough on a loaded CI runner: twice, `php artisan serve` was not yet
# listening 3 s after its start, curl was refused (exit code 7) and the journey never ran.
# Fails at once if the server process has stopped, and prints its log in every failure.
set -uo pipefail

url="$1"
timeout="$2"
log="$3"
pid="${4:-}"

start=$SECONDS
while true; do
    if curl --fail --silent --output /dev/null --max-time 5 "$url"; then
        echo "Serveur prêt en $((SECONDS - start)) s : $url"
        exit 0
    fi
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
        echo "Le serveur s'est arrêté avant de répondre sur $url." >&2
        cat "$log" >&2 || true
        exit 1
    fi
    if [ $((SECONDS - start)) -ge "$timeout" ]; then
        echo "Le serveur ne répond pas sur $url après $timeout s." >&2
        cat "$log" >&2 || true
        exit 1
    fi
    sleep 1
done
