#!/bin/bash
# One cell of the proof: one tree at one clock.
#
# usage: cell.sh <present|fixed> <label> <"now" | "YYYY-MM-DD HH:MM:SS" (UTC)> <pass|fail>
#
# Moves the runner's clock if a time is given, shows the clock from a small
# Rust program, checks the chain of examples/sample.pem with openssl, and runs
#   cargo test --locked custom_ca_store
# twice. The clock is put back before the script ends.
set -u

tree=$1
label=$2
at=$3
expect=$4

dir="$GITHUB_WORKSPACE/$tree"
out="$RUNNER_TEMP/out/$tree-$label"
mkdir -p "$out"

real0=
restore() {
    if [ -n "$real0" ]; then
        up1=$(cut -d' ' -f1 /proc/uptime)
        back=$(awk -v r="$real0" -v a="$up0" -v b="$up1" 'BEGIN { printf "%d", r + (b - a) + 0.5 }')
        sudo date -u -s "@$back" > /dev/null
        real0=
        sudo systemctl start chrony 2> /dev/null || sudo timedatectl set-ntp true 2> /dev/null || true
        echo "clock put back: $(date -u '+%F %T') UTC"
    fi
}
trap restore EXIT

echo "real clock before: $(date -u '+%F %T') UTC"
if [ "$at" != now ]; then
    sudo timedatectl set-ntp false 2> /dev/null || true
    sudo systemctl stop chrony systemd-timesyncd 2> /dev/null || true
    real0=$(date +%s)
    up0=$(cut -d' ' -f1 /proc/uptime)
    sudo date -u -s "$at" > /dev/null
fi

echo "::group::clock"
echo "host:                              $(date -u '+%F %T') UTC"
secs=$("$RUNNER_TEMP/now")
echo "Rust std::time::SystemTime::now(): $secs = $(date -u -d "@$secs" '+%F %T') UTC"
echo "$secs" > "$out/clock.txt"
echo "::endgroup::"

echo "::group::the files, and openssl verify at this clock"
(cd "$dir/examples" && sha256sum sample.pem sample.rsa)
awk -v d="$out" '/BEGIN CERT/{n++} {print > (d "/cert" n ".pem")}' "$dir/examples/sample.pem"
for n in 1 2 3; do
    echo "certificate $n: $(openssl x509 -in "$out/cert$n.pem" -noout -subject -enddate | tr '\n' ' ')"
done
openssl verify -CAfile "$out/cert3.pem" -untrusted "$out/cert2.pem" "$out/cert1.pem" 2>&1
verify=$?
echo "openssl verify: exit $verify"
echo "::endgroup::"

results=
for n in 1 2; do
    echo "::group::cargo test --locked custom_ca_store ($n of 2)"
    (cd "$dir" && timeout 600 cargo test --locked custom_ca_store) > "$out/test-$n.log" 2>&1
    rc=$?
    cat "$out/test-$n.log"
    compiled=$(grep -c '^ *Compiling ' "$out/test-$n.log")
    if grep -q '^test custom_ca_store \.\.\. ok$' "$out/test-$n.log" && [ "$rc" = 0 ]; then
        r=pass
    elif grep -q '^test custom_ca_store \.\.\. FAILED$' "$out/test-$n.log" && [ "$rc" != 0 ]; then
        r=fail
    else
        r=other
    fi
    echo "cargo: exit $rc, custom_ca_store: $r, crates compiled in this call: $compiled"
    results="$results test$n=$r exit$n=$rc compiled$n=$compiled"
    echo "::endgroup::"
done

restore

line="tree=$tree clock=$label expected=$expect verify=$verify$results"
echo "RESULT $line"
echo "$line" >> "$RUNNER_TEMP/out/results.txt"
exit 0
