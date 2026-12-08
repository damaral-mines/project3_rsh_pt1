#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT" || exit 1

make rsh server || { echo "Build failed"; exit 1; }

tmp="$(mktemp -d)"
SPID=""
P1=""
P2=""
cleanup() {
    [ -n "$P1" ] && kill "$P1" 2>/dev/null
    [ -n "$P2" ] && kill "$P2" 2>/dev/null
    [ -n "$SPID" ] && kill "$SPID" 2>/dev/null
    rm -rf "$tmp"
}
trap cleanup EXIT

cp "$ROOT/rsh" "$ROOT/server" "$ROOT/test/"*.in "$tmp/"

(
    cd "$tmp" || exit 1
    mkfifo serverFIFO user1 user2 u1in u2in

    ./server > server.out 2>/dev/null &
    SPID=$!
    sleep 0.3

    ./rsh user1 < u1in > user1.out 2>/dev/null &
    P1=$!
    ./rsh user2 < u2in > user2.out 2>/dev/null &
    P2=$!

    exec 3>u1in
    exec 4>u2in
    sleep 0.3

    while IFS= read -r line; do
        printf '%s\n' "$line" >&3
    done < test_user1.in
    sleep 0.6

    while IFS= read -r line; do
        printf '%s\n' "$line" >&4
    done < test_user2.in
    sleep 1

    kill -INT "$P1" "$P2" 2>/dev/null
    wait "$P1" 2>/dev/null
    wait "$P2" 2>/dev/null
    P1=""
    P2=""

    exec 3>&-
    exec 4>&-

    sleep 0.2
    kill -INT "$SPID" 2>/dev/null
    wait "$SPID" 2>/dev/null
    SPID=""

    pass=0
    fail=0
    for pair in "server.out:server.out" "test_user1.out:user1.out" "test_user2.out:user2.out"; do
        expected="${pair%%:*}"
        actual="${pair##*:}"
        if diff -u "$ROOT/test/$expected" "$actual"; then
            echo "PASS $expected"
            pass=$((pass+1))
        else
            echo "FAIL $expected"
            fail=$((fail+1))
        fi
    done

    echo "$pass passed, $fail failed"
    [ "$fail" -eq 0 ]
)
