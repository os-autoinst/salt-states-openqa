#!/bin/sh
# Report the reachability of every accepted salt minion from this salt master
# as telegraf line protocol, see https://progress.opensuse.org/issues/210759
#
# The roster comes from "salt-key" and not from the ping output: a minion that
# does not answer contributes no document at all, and a minion whose key was
# deleted, rejected or denied is not even targeted, so the ping alone could
# never report either of them as unreachable.
#
# "test.ping" instead of "salt-run manage.status": the master's presence sets
# are empty after a master restart, so an offline fleet would look healthy. A
# minion that answers is also a stronger claim than a minion that is connected.
#
# "--hide-timeout" keeps salt from printing "Minion did not return" text into
# the output: jq fails on it and every metric of the probe would be lost.
#
# "salt" exits non-zero as soon as one minion does not answer, so its exit code
# carries no signal; the answer documents are simply whatever came back.
#
# The 120s minion timeout forgives hosts that answer slowly while they run
# their own highstate, which is why it stays well below telegraf's 300s
# command timeout.

set -eu

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

/usr/bin/salt-key -L --out=json > "$tmp/keys.json" 2>/dev/null
/usr/bin/salt --timeout 120 --hide-timeout '*' test.ping --out=json > "$tmp/ping.json" 2>/dev/null || true

jq -s -r --slurpfile keys "$tmp/keys.json" -f /etc/telegraf/scripts/salt_minions_up.jq "$tmp/ping.json"
