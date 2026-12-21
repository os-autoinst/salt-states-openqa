# openQA salt states

This contains salt states used to configure an openQA infrastructure, for
example as used for openqa.suse.de .

They should be generic enough to also be useful (with some modification) for
others.

## Merge and review policy

This repository has long relied on trust-based conventions: maintainers can
merge, and changes are expected to get a review when reasonably possible. We
propose to make that expectation explicit so that every change gets a real
opportunity for review without blocking work when reviewer capacity is limited.

We agree on a "lazy consensus with a review window":

1. **Review window.** When opening a merge request, the author tags at least
   two potential reviewers and waits for a review window before merging.
   Proposed window: **2 working days** (weekends and public holidays do not
   count). <!-- adjustable: window length -->
2. **Silence means consent.** If nobody comments, approves, or asks to hold
   the MR within the window, the author may merge it.
3. **Any comment or a hold stops the merge.** The MR stays unmerged until the
   concern is resolved or the reviewer withdraws it.
4. **Active review always wins.** If a reviewer starts a review within the
   window, the author waits for that review to finish.
5. **No silent blocking.** Once the author has addressed a reviewer's
   comments, the reviewer responds within **24 hours** (proposed; adjustable).
   If there is no response in that time, the author may treat the review as
   approved and merge. <!-- adjustable: response deadline -->
6. **Urgent infrastructure fixes** (outages, broken deployments) may be merged
   immediately by repository maintainers, followed by a post-merge review. The
   author notes in the MR why it was urgent.
7. **Risky changes are not eligible for any timeout** and require explicit
   approval from at least one reviewer. For now, risky changes include anything
   that can affect production deployment or many hosts at once.
   <!-- adjustable: refine this list with the team -->
8. **Trivial changes** (typos, comments, documentation-only) may be merged
   without waiting, at the author's discretion.

### Rationale

Reviewer capacity is limited, so this policy guarantees an opportunity to
review rather than a guaranteed review, and it prevents an MR from being blocked
silently after review has started. It makes the existing implicit convention
explicit and visible to new contributors, keeps the trust-based culture with
clear exceptions, and does not require changes to GitLab roles or permissions.

## How to use
### Setup production machine
1. Before adding a host, ensure it has a proper DNS setup. That includes
   that the involved DNS server(s) need to have a valid reverse DNS entry so
   that each host is easily discoverable.
2. Ensure Salt and a few useful utilities are installed:
   `zypper in salt-minion git-core htop vim systemd-coredump hostname`
3. Set `/etc/salt/minion_id` and `/etc/hostname` to the FQDN and hostname
   respectively.
4. Configure the salt minion to point to the master:
    * Set the "master", e.g. `echo 'master: osd-salt-master.qe.prg2.suse.org' > /etc/salt/minion.d/master.conf`
5. Configure the machine's role by putting e.g. `/etc/salt/grains` in
   `roles: worker` if applicable. By default with a role only generic states
   will be applied. Use `roles: salt-master` for the dedicated Salt master and
   `roles: webui` for the openQA web UI.
6. If the machine has only one NVMe with its rootfs on it, or if we don't want salt to re-format the NVMEs (eg it's been done already during installation) set `format_nvme: False` in `/etc/salt/grains`.
7. If it is an openQA worker, add its desired config to `workerconf.sls` in our Salt pillars.
8. Invoke `systemctl enable --now salt-minion` and tail its logs to see what is happening
   `tail -f /var/log/salt/minion`.
9. Invoke `sudo salt-key --accept=…` on the "master" (e.g. `osd-salt-master.qe.prg2.suse.org`).
10. Run a command like `sudo salt -C 'G@nodename:… or G@nodename:…' -l error --state-output=changes state.apply`
   on the "master" until no failing salt states are remaining

### Prepare the dedicated Salt master for deployments

The deployment pipeline in `deploy.yml` runs from the Salt master and uses
`ack` and `jq` during its `refresh` stage. That happens before the highstate
applies `salt.master`, so a new or rebuilt master needs both tools installed
before its first deployment:

```sh
sudo zypper install -y ack jq
command -v ack && command -v jq
```

After the first highstate, `ack` is kept installed by the
`salt-master-deploy-deps` state in `salt/master.sls` and `jq` by the
`telegraf-salt-master-deps` state in `monitoring/telegraf.sls`.

### Clone repositories for using Salt locally
For using Salt repositories locally, check them out and use commands from the
"Local test deployment" section:
```
. /etc/os-release
zypper ar -G http://download.suse.de/ibs/SUSE:/CA/${PRETTY_NAME// /_}/SUSE:CA.repo
zypper in ca-certificates-suse git-core
git -C /srv clone https://gitlab.suse.de/openqa/salt-states-openqa.git salt    # actual salt recipes
git -C /srv clone https://gitlab.suse.de/openqa/salt-pillars-openqa.git pillar # credentials such as SSH keys
```

### Common salt commands to use

Apply the complete configuration, so called "high state", to all nodes, while
only outputting errors and what changed:

```sh
salt -l error --state-output=changes \* state.apply
```

Run an individual command on a selected node, for example openqaworker42:

```sh
salt 'openqaworker42*' cmd.run 'uptime'
```

Run a same command on all worker nodes, i.e. nodes with the role "worker", in
this example "systemctl --no-legend --failed" to show all failed systemd
services:

```sh
salt -C 'G@roles:worker' cmd.run 'systemctl --no-legend --failed'
```

Apply a specific state from any `.sls` file on any machine:
```sh
salt \* state.sls network.accept_ra
```

Applies the specific state `stop_…_workers` from `worker.sls` on the specific
worker `openqaworker-arm-1.suse.de` with debug output enabled:

```sh
salt -l debug openqaworker-arm-1.suse.de state.sls_id stop_and_disable_all_not_configured_workers openqa.worker
```

Wipe and restart worker cache, restart all worker slots (e.g. useful when worker
services fail on all worker nodes due to problems with the cache service):

```sh
salt -C 'G@roles:worker' cmd.run 'systemctl stop openqa-worker-cacheservice openqa-worker-cacheservice-minion && rm -rf /var/lib/openqa/cache/* && systemctl start openqa-worker-cacheservice openqa-worker-cacheservice-minion && systemctl restart openqa-worker-auto-restart@*.service && until sudo systemctl status | grep -q "Jobs: 0 queue"; do sleep .1; done && systemctl --no-legend --failed'
```

To show the resulting target state and apply only that substate on nodes of a
specific role, e.g. the substate "monitoring.grafana" to all nodes
matching the role "monitor":

```sh
salt -C 'G@roles:monitor' state.show_sls,state.apply monitoring.influxdb,monitoring.influxdb
```

Add a worker host and apply the state immediately:

```sh
salt-key -y -a openqaworker13.suse.de
salt openqaworker13.suse.de state.apply
```

Remove a worker host:

```sh
salt-key -y -d openqaworker13.suse.de
```

### Taking machines out of production / maintenance mode

When a host needs debugging, hardware maintenance, or is temporarily offline, do **not** delete its key with `salt-key -d`. Instead, mark it in maintenance mode so it remains manageable with Salt while being excluded from automated deployment pipelines (`deploy.yml`) and highstate worker runs.

#### Set maintenance mode

From the Salt master:
```sh
sudo salt <minion> maintenance.enable 'poo#211083'
```
The optional reason is recorded as grain `maintenance_reason`:
```sh
sudo salt -C 'G@maintenance:True' grains.item maintenance_reason
```
The module ships with `deploy.yml`; on a minion that has not synced it yet, sync it first and call the module afterwards:
```sh
sudo salt <minion> saltutil.sync_modules
sudo salt <minion> maintenance.enable 'poo#211083'
```
If the module sync is not possible, fall back to the grain or the marker file:
```sh
sudo salt <minion> grains.setval maintenance True
```
Or locally on the minion:
```sh
sudo touch /etc/salt/maintenance
# or: sudo salt-call grains.setval maintenance True
```

#### Check maintenance state

```sh
sudo salt <minion> maintenance.status
```

#### Apply targeted fixes while in maintenance

Targeted state applications remain fully functional:
```sh
sudo salt <minion> state.apply <state>
```

#### Verify deployment pipeline targeting

Check which hosts will be included in automated deployment runs:
```sh
sudo salt -C '* and not G@maintenance:True' test.ping
```

#### Resume production

From the Salt master:
```sh
sudo salt <minion> maintenance.disable
```
This clears grain, reason and marker file. Or locally on the minion:
```sh
sudo rm -f /etc/salt/maintenance
sudo salt-call grains.delval maintenance destructive=True
sudo salt-call grains.delval maintenance_reason destructive=True
```

Maintenance mode only affects salt: openQA worker slots stay configured and keep accepting jobs, a manually triggered `state.highstate` still applies, and alerts are not silenced.

### Add salt manage package locks

Add a new file to [our pillars](https://gitlab.suse.de/openqa/salt-pillars-openqa/-/tree/master/packages/locks) expanding the existing `locked_packages`-list.
Multiple lists can coexist and will get merged by salt automatically if multiple apply to the same minion.
Assign this newly created list to all workers the lock should apply to. Advanced grain-matching can be used.
An example for such an entry can be found [here](https://gitlab.suse.de/openqa/salt-pillars-openqa/-/blob/6e7917eca9511074fb20816509405e148773cffb/top.sls#L16-17).

Our states will [ensure](https://gitlab.suse.de/openqa/salt-states-openqa/-/blob/master/openqa/auto-update.sh) this lock is in place and will take care of e.g. locking subsequent patches which would conflict with this salt managed lock.

### Handling and uploading large assets to OSD

When uploading multi-gigabyte assets (such as QCOW2 images or ISOs) to OSD
(`openqa.suse.de`), observe the following storage constraints:

- **/tmp is a tmpfs (RAM-backed)**: On Leap 16.0, `/tmp` is mounted in memory
  (`tmpfs`). To protect the system against Out-Of-Memory (OOM) conditions affecting
  PostgreSQL and openQA services, we cap `/tmp` in our Salt recipes to a limited
  size. Staging large assets in `/tmp` will exhaust this space and fail or risk
  driving the system into OOM.
- **/home has limited space**: `/home` is backed by a dedicated loopback
  image (`/srv/homes.img`) intentionally restricted in size to prevent filling
  the root filesystem (`/dev/vda1`).
- **/var/lib/openqa/share**: Backed by disk storage (`/assets`), which provides
  ample capacity for openQA assets.
- **2 GiB per-file limit for regular users**: `/etc/security/limits.d/90-user-filesize.conf`
  limits users in group `users` to 2 GiB per file to prevent accidental large copies.
  Large asset transfers must run as `geekotest` (via `sudo`), which is exempted by
  `/etc/security/limits.d/91-geekotest-filesize.conf`.

#### Method 1: Direct remote streaming via rsync (Recommended)

From your local machine, stream the file directly to its final destination using
your sudo privileges to write as `geekotest`, starting from standard `rsync -aHP`
with adjustments:

```sh
rsync -aHPS --no-owner --no-group --rsync-path="sudo -n -u geekotest rsync" my_image.qcow2 <username>@openqa.suse.de:/var/lib/openqa/share/factory/hdd/
```

- `-aHP`: standard archive mode with hard links, partial transfer, and progress.
- `-S` (`--sparse`): handles sparse files efficiently (essential for QCOW2).
- `--no-owner --no-group`: overrides the `-o -g` included in `-a`, avoiding errors
  from trying to chown to your local UID/GID on the remote host.
- `--rsync-path="sudo -n -u geekotest rsync"`: runs the remote receiver directly
  as `geekotest`, ensuring proper permissions without root SSH access.
- Avoids intermediate disk copies and avoids buffering large files in RAM.

#### Method 2: Server-side pull (Alternative)

If the asset is already hosted on an internal HTTP server, IBS/OBS, or an
SSH-accessible host, pull it directly on OSD as `geekotest`:

```sh
# HTTP/HTTPS download
sudo -u geekotest curl --fail --location --continue-at - --retry 3 --output /var/lib/openqa/share/factory/hdd/my_image.qcow2 https://.../my_image.qcow2

# Pull from remote SSH server
sudo -H -u geekotest rsync -aHP --no-owner --no-group user@remote.host:/path/to/my_image.qcow2 /var/lib/openqa/share/factory/hdd/
```

#### Method 3: Dedicated staging scratch area

If an asset requires local preprocessing (e.g. `qemu-img convert`), inspection,
or checksum verification before deployment:

1. Copy the asset into `/var/lib/openqa/share/staging/` (mode 1777, located on `/assets`)
   as `geekotest` (e.g. using `sudo -u geekotest ...`), otherwise the directory's
   sticky bit blocks `geekotest` from moving it later and the 2 GiB user limit
   aborts the copy.
2. Move it to the final destination as `geekotest` and ensure readable permissions:
   ```sh
   sudo -u geekotest mv /var/lib/openqa/share/staging/my_image.qcow2 /var/lib/openqa/share/factory/hdd/
   sudo -u geekotest chmod 644 /var/lib/openqa/share/factory/hdd/my_image.qcow2
   ```

*Notes:*
- Moving within `/var/lib/openqa/share` (`staging` to `factory/hdd`) is an
  instantaneous zero-copy atomic inode rename.
- Moving to `factory/hdd/fixed/` or `factory/iso/fixed/` targets a separate bind
  mount on `/space-slow` (btrfs), which performs a cross-filesystem copy.
- Files in `/var/lib/openqa/share/staging/` older than the retention period
  configured in Salt (`etc/webui/tmpfiles.d/openqa-staging.conf`) are
  automatically pruned by `systemd-tmpfiles`.

## Testing

### Local test deployment

In a virtual or physical machine one can enable the use of the repository or
setup a test environment as explained above in the section
"Initial setup of salt and repositories".

As an alternative one can use a container and for example mount the local
working copy of states and/or pillars into the container:

```sh
podman run --rm -it -v $PWD:/srv/salt -v $PWD/../salt-pillars-openqa:/srv/pillar registry.opensuse.org/home/okurz/container/containers/tumbleweed:salt-minion-git-core
```

Here assuming that the pillars repo can be found in a directory named
"salt-pillars-openqa" in a directory next to the states repo.

To test out all in a single call, e.g. that a file is generated correctly on a
monitoring instance:

```sh
podman run --rm -it -v $PWD:/srv/salt -v $PWD/../salt-pillars-openqa:/srv/pillar registry.opensuse.org/home/okurz/container/containers/tumbleweed:salt-minion-git-core sh -c 'echo -e "noservices: True\nroles: monitor" >> /etc/salt/grains && salt-call -l debug --local state.apply monitoring.grafana && cat /etc/grafana/ldap.toml'
```

### Full systemd service testing with Podman

Modern versions of Podman support running systemd as the init process inside
unprivileged, rootless containers. This can be used to test the full
lifecycle (enable, start, stop) of managed services:

```sh
# 1. Start a systemd-enabled background container:
IMAGE="registry.opensuse.org/home/okurz/container/ca/containers/\
tumbleweed:salt-minion-git-core-ssh"
podman run -d --name salt-test --systemd=always \
  -v $PWD:/srv/salt:ro \
  -v $PWD/../salt-pillars-openqa:/srv/pillar:ro \
  $IMAGE \
  /usr/lib/systemd/systemd

# 2. Wait for systemd to reach running state inside the container:
until podman exec salt-test systemctl is-system-running | \
  grep -E "running|degraded"; do
  sleep 0.05
done

# 3. Setup the role/grains inside the container:
podman exec salt-test sh -c \
  "echo 'roles: monitor' >> /etc/salt/grains"

# 4. Apply the Salt states:
podman exec salt-test salt-call --local state.apply

# 5. Verify service states directly inside the container:
podman exec salt-test systemctl status telegraf

# 6. Stop and remove the test container:
podman rm -f salt-test
```

To test out a single state, e.g. that `workers.ini` is generated correctly for a
specific worker instance, use a command like:

```sh
podman run --hostname=worker8 --rm -it -v $PWD:/srv/salt -v $PWD/../salt-pillars-openqa:/srv/pillar registry.opensuse.org/home/okurz/container/containers/tumbleweed:salt-minion-git-core sh -c 'echo -e "roles: worker\ncpu_flags:" "\n  - "{cx16,lahf_lm,popcnt,sse4_1,sse4_2,ssse3} >> /etc/salt/grains && salt-call -ldebug --local saltutil.sync_all && mkdir /etc/openqa && salt-call -l debug --local state.sls_id '/etc/openqa/workers.ini' openqa.worker && cat /etc/openqa/workers.ini'
```

Further remarks about the previous command:
* We mock `grains['host']` by specifying `--hostname …` when starting the container.
* We mock further particularities of the worker by writing additional grains to `/etc/salt/grains`
  which will override salt-provided values.
* We ensure custom grains are loaded by calling `saltutil.sync_grains` before the actual `state.…`
  command.
* To speed things up I have temporarily removed `pkg: worker.packages` from the state and create
  the directory `/etc/openqa` manually instead. Hacks like this can speed up testing tremendously.

Further common salt commands to execute in a local salt environment for
testing, debugging and investigation:

```sh
# apply all states
salt-call --local state.apply

# show verbose debug output
salt-call --local -l debug state.apply

# apply specific state (this example applies the state "firewalld" from file "workers.sls" within directory "openqa")
salt-call --local state.sls_id firewalld openqa.worker

# perform dry-run
salt-call --local state.sls_id firewalld openqa.worker test=True

# show all states in sls file (this example shows states from file "workers.sls" within directory "openqa")
salt-call --local state.show_sls openqa.worker

# show top-level structure defined in file "top.sls"
salt-call --local state.show_top
```

#### Grains
Grains (Python scripts found within `_grains` directory of this repository which are used to retrieve information
about the underlying system) can be executed and shown locally:

```
salt-call --local saltutil.sync_grains # use latest changes; should list changed Grains since last call
salt-call --local grains.items         # show Grain data
```

It is generally also possible to invoke grains directly via `python` but this way the execution environment might
not match the one from Salt and certain errors might not be reproducible.

Specific roles can be specified in salt grains, also for testing, e.g.:

```sh
echo 'roles: worker' > /etc/salt/grains
salt-call --local state.apply
```


### Test .gitlab-ci.yml locally

Run

```
make test
```

For the special deployment steps one can define the necessary variables
locally and override:

```
sudo gitlab-runner exec docker --env "SSH_PRIVATE_KEY=$SSH_PRIVATE_KEY" --env "TARGET=my.machine" --env "…" deploy
```

### CI tests
Changes provided in merge requests are tested with GitLab CI tests. These tests
are using a set of test pillars found within this repository's subdirectory
`t/pillar`.

### CI Variables
`SSH_KNOWN_HOSTS`: To add all available public SSH host keys for a trusted host that GitLab CI jobs can connect to via SSH, run:
```sh
ssh-keyscan -H <hostname_or_IP>
```
Paste the output into the **Value** field of the `SSH_KNOWN_HOSTS` CI/CD variable.
An example of this is the salt-master host, whose SSH key is added to `SSH_KNOWN_HOSTS` CI variable.

## Linting

Run `make check` to check YAML files (e.g. for duplicate keys).

> `make check` runs *yamllint* against sls files. If the sls includes some
> templating, it is recommended to exclude this file from the checks.
> This should occur automatically if Jinja templating delimiters are detected
> inside the sls file. Otherwise, you might do that manually by editing
> .yamllint configuration file.
>
> ```
> ignore: |
>   myfile.sls
> ```

You can also run `make tidy` to automatically format the YAML files.

## Take out or re-configure production worker slots temporarily
**You might need to take our more than one slot** as slots can be duplicated for
redundancy. Check the list of worker classes for a class with `…:limit=1` and
take out all slots that share this class.

**The easiest** way to take out worker slots temporarily is to keep them running
and [reserve them](https://open.qa/docs/#reserving-workers).

Alternatively, you can also just remove any production worker classes from
`/etc/openqa/workers.ini`. This also allows you to do other configuration
changes you might want to try out.
You need to stop Salt via `systemctl stop salt-minion.service` so it will not
change the config back. Otherwise, do *not* invoke any systemd commands because
the workers will apply the config change automatically.

If you really want to stop the worker slots, read the next section for how to do
it correctly.

Also, be aware of the more generic documentation in our
[Wiki](https://progress.opensuse.org/projects/openqav3/wiki#Use-a-production-host-for-testing-backend-changes-locally-eg-svirt-powerVM-IPMI-bare-metal-s390x-etc).

## Remarks about the systemd-units used to start workers
The salt states achieve a setup which allows stopping/restarting workers without
interrupting currently running jobs following the corresponding [upstream
documentation](https://open.qa/docs/#_stoppingrestarting_workers_without_interrupting_currently_running_jobs).

So `openqa-worker-plain@.service` services and `openqa-worker.target` are
disabled/stopped in this setup. The units `openqa-worker-auto-restart@.service`,
`openqa-reload-worker-auto-restart@.service` and
`openqa-reload-worker-auto-restart@.path` are used instead. Keep that in mind
when manually starting/stopping/masking units. It makes most sense to
mask/unmask all three units types only in accordance.

Due to the fact that the generic `openqa-worker@.service` is pointed to the
`openqa-worker-auto-restart@.service`, it should be generally safe to to use
any of those two names for systemd commands. Please note, the service will
still list itself under its real name, i.e.
`openqa-worker-auto-restart@.service`.

To take out worker slots temporarily, checkout the section above. If you want to
keep Salt running and disable the slots completely, you can mask the services
instead. This will also prevent Salt from starting/enabling them again.

### Examples
Take out particular worker slots:
```
systemctl mask --now openqa-worker-auto-restart@{20,21}.service openqa-reload-worker-auto-restart@{20,21}.{service,path}
```

To avoid spelling out the service names manually one can use the helper script
`openqa-worker-services`. So the following example is equivalent to the previous
one:
```
systemctl mask --now $(openqa-worker-services --masking 20 21)
```

This helper script returns all worker slots if no arguments are provided. So one
can for instance restart all slots easily like this (without explicitly
specifying the number of slots):
```
systemctl restart $(openqa-worker-services)
```


Take out particular worker slots without interrupting ongoing jobs:
```
systemctl mask --now $(openqa-worker-services --masking --reload-only 20 21)
systemctl mask $(openqa-worker-services 20 21)
systemctl kill --kill-who=main --signal HUP $(openqa-worker-services 20 21)
```

Find currently masked units:
```
systemctl list-unit-files --state=masked
```

Bring back particular worker slots:
```
systemctl unmask $(openqa-worker-services --masking 20 21)
systemctl start $(openqa-worker-services --starting 20 21)
```

## Testing specific template rendering locally
First, make sure you have the correct role set in `/etc/salt/grains`, e.g. if
you want to render a worker-specific template this file needs to contain
`roles: worker`. You may also add additional values like `host: worker37` to
test specific branches within the template.

You will need values from pillars. It might be sufficient to specify the
directory `t/pillar` contained by this repository. However, you can also point
it to your production pillar repository as it is done in the subsequent
examples. The subsequent commands need to be executed at the root of a checkout
of this repository and expect a checkout of the production pillars next to it.

To test whether pillar data can be loaded correctly for the role you want to
test with, use the following command:

```
sudo salt-call --pillar-root=../salt-pillars-openqa --local pillar.ls
```

You can use a command like the following to render a template and see whether
it is valid YAML:

```
sudo salt-call --out=json --pillar-root=../salt-pillars-openqa --local slsutil.renderer "$PWD/openqa/worker.sls" default_renderer=jinja | jq -r .local | yq
```

The section "Test alert provisioning locally" below contains another example
which shows how to add additional variables to the command-line.

## Hints about using Grafana

### Service dashboards and alert consistency
The service lists and panel IDs used for the webui and dedicated salt-master
dashboards are shared between telegraf and Grafana:

* `monitoring/grafana/webui_services.yaml`
* `monitoring/grafana/saltmaster_services.yaml`

Keep existing panel IDs stable when adding or removing services; do not
renumber entries. Gaps are allowed.

### Updating alert rules with the help of the Grafana web UI
1. Find the alert rule you want to modify under "Alerting" -> "Alert rules"
2. Click on "More" -> "Export" -> "With modifications"
3. Adjust the alert to your liking in the now opened "Modify export"-page
4. Update the relevant section in the relevant YAML file in this repository
    * `monitoring/grafana/alerting`: contains alerts not using templates
    * `monitoring/grafana/aleting-dashboard-*`: contains alerts using templates
        * Replace the concrete host/worker name with the placeholder (e.g. `{{ worker }}`)
          again

### Remarks about alerting API
* The API routes mentioned in previous sections are documented in the
  [official documentation](https://grafana.com/docs/grafana/latest/developers/http_api/alerting_provisioning).
  Replace the "latest" in that URL with e.g. "v9.3" to view the documentation
  page for an earlier version. This can be useful if the latest version hasn't
  been deployed yet to see the subset of routes actually available. Note that
  the documentation of [api/alerting](https://grafana.com/docs/grafana/v8.4/http_api/alerting)
  is not relevant as it is only about legacy alerts.
* All Grafana API routes can be browsed using the
  [Swagger Editor](https://editor.swagger.io/?url=https%3A%2F%2Fraw.githubusercontent.com%2Fgrafana%2Fgrafana%2Fmain%2Fpkg%2Fservices%2Fngalert%2Fapi%2Ftooling%2Fpost.json).
  This also reveals routes like `/api/ruler/grafana/api/v1/rules/{Namespace}/{Groupname}`
  which can be useful as well to delete alerts by folder/name.

### Test alert provisioning locally
Simply move the YAML files you want to test on your local Grafana instance
into `/etc/grafana/provisioning/alerting` and checkout the
[official documentation](https://grafana.com/docs/grafana/latest/alerting/set-up/provision-alerting-resources/file-provisioning)
for details.

For templated alert rules, one can render and deploy a specific template locally
by running e.g.:

```
sudo bash -c "salt-call --out=json \\
    --pillar-root=../salt-pillars-openqa --local slsutil.renderer \\
    '$PWD/monitoring/grafana/alerting-dashboard-WD.yaml.template' \\
    default_renderer=jinja worker=openqaworker14 host_interface=eth0 \\
  | jq -r '.local' > /etc/grafana/provisioning/alerting/test-alert.yaml"
```

Checkout the section "Testing specific template rendering locally" above for
further details.

In any case you need to restart Grafana (e.g.
`sudo systemctl restart grafana-server.service`) for any changes to have effect.

### Removing stale provisioned alerts
These steps show how to remove a stale provisioned alert for the example
alert with the rule UID `salt-master_service_alert`.

1. Check whether the alert is actually not provisioned anymore, e.g. run:
   ```
   grep -R 'salt-master_service_alert' /etc/grafana/provisioning/alerting
   ```
2. Ensure that `grafana-server.service` has been restarted after the provisioning
   file was removed.
3. If it is really a stale alert, remove it manually from the database:
   ```
   RULE_UID=salt-master_service_alert
   sudo -u grafana sqlite3 /var/lib/grafana/grafana.db "
     delete from alert_rule where uid = '${RULE_UID}';
     delete from alert_rule_version where rule_uid = '${RULE_UID}';
     delete from provenance_type where record_key = '${RULE_UID}';
     delete from annotation where text like '%${RULE_UID}%';
    "
   ```
4. Check whether the alert is gone for good:
   ```
   sudo -u grafana sqlite3 /var/lib/grafana/grafana.db '.dump' | grep 'salt-master_service_alert'`
   ```

#### Further remarks
To delete a bunch of alerts in one go it can be useful to use a regex. For
instance, to delete all alerts for hosts with names like `d160`, `d161`, … one
could use:

```
sudo -u grafana sqlite3 /var/lib/grafana/grafana.db "
  select uid from alert_rule where uid regexp '.*_alert_d\d\d\d';"
```

```
sudo -u grafana sqlite3 /var/lib/grafana/grafana.db "
  delete from alert_rule where uid regexp '.*_alert_d\d\d\d';
  delete from alert_rule_version where rule_uid regexp '.*_alert_d\d\d\d';
  delete from provenance_type where record_key regexp '.*_alert_d\d\d\d';
  delete from annotation where text regexp '.*_d\d\d\d';
 "
```

The first `select` is for checking whether the regex matches only intended rows.

## Multi-machine test setup
All worker hosts are configured according to the
[networking documentation](https://github.com/os-autoinst/openQA/blob/master/docs/Networking.asciidoc)
of openQA. Only hosts that have the worker class `tap` and share common
`location-*` worker classes are interconnected via GRE-tunnels, though.

That means you can run test jobs using tap-based networking to verify a
newly-setup worker by using a worker class like `tap_pooXXX`. You only need to
avoid scheduling test jobs across multiple workers (but also don't have to worry
about impacting the production GRE-network yet).

## Wireguard
There are wireguard states prepared to connect machines to other zones. This
was prepared in particular to connect secured machines from
non-common-criteria-compliant machines to a common-criteria-compliant. By
default this is not applied to any machines.

The required package and SSH key for Eng-Infra to connect are configured
automatically on relevant hosts. Checkout `wireguard/init.sls` for details. The
first line in that file can be modified to change the definition of "relevant
hosts".

Not all Wireguard-related configuration is contained by this Salt repository.
Checkout the
[Wiki page](https://gitlab.suse.de/suse/wiki/-/blob/main/qe_infrastructure.md#wireguard)
about our internal infrastructure for details.

## Communication

If you have questions, visit us on Matrix in https://matrix.to/#/#openqa:opensuse.org


## Contribute

Feel free to add issues in the project or send pull requests.


### Rules for commits

* For git commit messages use the rules stated on
  [How to Write a Git Commit Message](http://chris.beams.io/posts/git-commit/) as
  a reference

If this is too much hassle for you feel free to provide incomplete pull
requests for consideration or create an issue with a code change proposal.

## License

This project is licensed under the MIT license, see LICENSE file for details.
