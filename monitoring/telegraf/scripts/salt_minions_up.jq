# Emit the reachability of every accepted salt minion as telegraf line protocol,
# see https://progress.opensuse.org/issues/210759
#
# Input is the concatenated `salt --out=json` documents of one `test.ping` run,
# slurped with `jq -s`; `--slurpfile keys` holds the `salt-key -L --out=json`
# roster of accepted keys. Every accepted minion yields a sample on every
# probe, 1 for an answer and 0 otherwise, so the alert can use `last()` without
# keeping a stale failure alive after a recovered probe.
# A probe in which no minion answered at all emits nothing: that is a broken
# master or the whole fleet being down, and the "reachability check stale"
# alert covers both instead of flagging every minion at once. An empty roster
# is an error for the same reason, as no master without accepted keys exists.

($keys[0].minions // []) as $roster
| (add // {}) as $answers
| if ($roster | length) == 0 then error("salt-key returned no accepted minions") else . end
| select(($answers | length) > 0)
| "salt_minions total=\($roster | length)i,unreachable=\([$roster[] | select($answers[.] != true)] | length)i",
  ($roster[]
   | "salt_minion_reachable,minion=\(.) value=\(if $answers[.] == true then 1 else 0 end)i")
