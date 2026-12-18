include:
 - systemd_reload
 - openqa.repos
 - openqa.journal
 - logrotate
 - ca-certificates

server.packages:
  pkg.installed:
    - resolve_capabilities: True
    - refresh: False
    - retry:
        attempts: 5
    - pkgs:
      - openQA
      - openQA-mcp
      - apache2
      - nginx
      - perl-Mojo-RabbitMQ-Client
      - perl-IPC-System-Simple
      - vsftpd
      - samba
      - postfix
      - cron
      - os-autoinst-scripts-deps  # for https://github.com/os-autoinst/os-autoinst-scripts
      # dependencies of /opt/git-sha-verify/checkout_last_signed_commit.py
      - git-core
      - gpg2
      - openssh-clients
      - python3-GitPython
      - python3-requests
      - python3-python-gnupg
      - rsync  # for rsyncd
      - logwarn
      - ripgrep # for https://github.com/os-autoinst/openqa-logwarn
      - jq # for the salt minion reachability telegraf collector

osd_fstab:
  file.managed:
    - name: /etc/fstab
    - source: salt://etc/fstab/osd_fstab
    - user: root
    - group: root

{%- if not grains.get('noservices', False) %}
'mount -a':
  cmd.run:
    - onchanges:
      - file: /etc/fstab

'mount -o remount /tmp':
  cmd.run:
    - onlyif: mountpoint -q /tmp
    - onchanges:
      - file: /etc/fstab
{%- endif %}

{%- if not grains.get('noservices', False) %}
/var/lib/openqa/share/staging:
  file.directory:
    - user: geekotest
    - group: nogroup
    - mode: "1777"
    - makedirs: True
    - require:
      - user: geekotest
{%- endif %}

/etc/motd:
  file.managed:
    - contents: |
        This host runs the production openQA instance
        {{ grains.get('primary_webui_domain', grains.get('fqdn')) }}
        and is managed by
        https://gitlab.suse.de/openqa/salt-states-openqa.

        Be careful with manual administrative actions!


/etc/openqa/openqa.ini.d:
  file.directory:
    - user: geekotest

/etc/openqa/openqa.ini.d/openqa-salt.ini:
  file.managed:
    - source: salt://openqa/openqa-salt.ini
    - template: jinja
    - mode: "0644"
    - require:
      - pkg: server.packages

/etc/openqa/openqa.ini.d/suseid-oauth2.ini:
  file.managed:
    - source: salt://openqa/suseid-oauth2.ini
    - template: jinja
    - mode: "0644"

/etc/systemd/system/openqa-webui.service.d/10-unit-ordering.conf:
  file.managed:
    - mode: "0644"
    - source: salt://openqa/openqa-webui-unit-ordering.conf
    - makedirs: true

/etc/systemd/system/openqa-gru.service.d/30-openqa-hook-timeout.conf:
  file.managed:
    - name: /etc/systemd/system/openqa-gru.service.d/30-openqa-hook-timeout.conf
    - mode: "0644"
    - source: salt://openqa/openqa-hook-timeout.conf
    - makedirs: true
    - require:
      - pkg: server.packages

{%- if not grains.get('noservices', False) %}
openqa-webui:
  service.running:
    - enable: True
    - reload: True
    - watch:
      - file: /etc/openqa/openqa.ini.d/openqa-salt.ini

openqa-gru:
  service.running:
    - enable: True
    - watch:
      - file: /etc/systemd/system/openqa-gru.service.d/30-openqa-hook-timeout.conf
      - file: /etc/openqa/openqa.ini.d/openqa-salt.ini

{% for task in ('audit-event-cleanup', 'scheduled-product-cleanup', 'git-auto-update') %}
openqa-enqueue-{{ task }}.timer:
  service.running:
    - enable: True
{% endfor %}
{%- endif %}

/etc/apache2/conf.d/server-status.conf:
  file.managed:
    - source: salt://apache2/conf.d/server-status.conf
    - user: root
    - group: root
    - require:
      - pkg: server.packages

/etc/apache2/vhosts.d/openqa.conf:
  file.managed:
    - source: salt://apache2/vhosts.d/openqa.conf
    - template: jinja
    - user: root
    - group: root
    - require:
      - pkg: server.packages

webserver_grain:
  grains.present:
    - name: webserver
    - value: nginx

/etc/nginx/nginx.conf:
  file.managed:
    - source: salt://nginx/nginx.conf
    - user: root
    - group: root
    - mode: "0644"
    - require:
      - pkg: server.packages

/etc/nginx/vhosts.d/openqa.conf:
  file.managed:
    - source: salt://nginx/openqa.conf
    - user: root
    - group: root
    - mode: "0644"
    - require:
      - pkg: server.packages

/etc/nginx/vhosts.d/openqa-locations.inc:
  file.managed:
    - template: jinja
    - source: salt://nginx/openqa-locations.inc
    - user: root
    - group: root
    - mode: "0644"
    - require:
      - pkg: server.packages

/etc/nginx/conf.d/dehydrated.inc:
  file.managed:
    - source: salt://nginx/dehydrated.inc
    - user: root
    - group: root
    - mode: "0644"
    - require:
      - pkg: server.packages

/etc/nginx/conf.d/openqa-asset-config.inc:
  file.managed:
    - template: jinja
    - source: salt://nginx/openqa-asset-config.inc
    - user: root
    - group: root
    - mode: "0644"
    - require:
      - pkg: server.packages

/etc/nginx/vhosts.d/openqa-external-locations.inc:
  file.managed:
    - template: jinja
    - source: salt://nginx/openqa-external-locations.inc
    - user: root
    - group: root
    - mode: "0644"
    - require:
      - pkg: server.packages

# ext_pillar is not available with master-less mode so using "noservices"
# check as workaround to disable the following in our test environment
{%- if not grains.get('noservices', False) %}
/etc/apache2/vhosts.d/openqa-ssl.conf:
  file.keyvalue:
    - key_values:
        SSLCertificateFile: /etc/dehydrated/certs/{{ grains['fqdn'] }}/cert.pem
        SSLCertificateKeyFile: /etc/dehydrated/certs/{{ grains['fqdn'] }}/privkey.pem
        SSLCertificateChainFile: /etc/dehydrated/certs/{{ grains['fqdn'] }}/fullchain.pem
    - separator: ' '
    - uncomment: '#'

# ssh key files and config for needle pushing and salt deployements.
# https://progress.opensuse.org/issues/67804
# https://progress.opensuse.org/issues/204651
# Generated with
# ``ssh-keygen -t ed25519 -N '' -C 'geekotest@openqa.suse.de, openqa-pusher needle pushing to gitlab' -f id_ed25519.gitlab`
openqa_user_ssh:
  file.managed:
    - mode: "0644"
    - user: geekotest
    - group: nogroup
    - makedirs: True
    - names:
      - /var/lib/openqa/.ssh/id_ed25519.gitlab:
        - mode: "0600"
        - contents_pillar: id_ed25519.gitlab
      - /var/lib/openqa/.ssh/id_ed25519.gitlab.pub:
        - contents_pillar: id_ed25519.gitlab.pub
      - /var/lib/openqa/.ssh/id_rsa:
        - mode: "0600"
        - contents_pillar: id_rsa
      - /var/lib/openqa/.ssh/id_rsa.pub:
        - contents_pillar: id_rsa.pub
      - /var/lib/openqa/.ssh/config:
        - contents: |
            Host gitlab.suse.de
              User gitlab
              IdentityFile ~/.ssh/id_ed25519.gitlab
              IdentitiesOnly yes

            Host github.com
              User git
              IdentityFile ~/.ssh/id_rsa
              IdentitiesOnly yes
              StrictHostKeyChecking accept-new

{%- endif %}

# this relies on presence of devices and mounted partitions which are only
# available in a real system and also when we have "services" so we must
# exclude it when we are without
{%- if not grains.get('noservices', False) %}
/space-slow/archive:
  file.directory:
    - user: geekotest
    - require:
      - file: /etc/fstab

# requires the mount point as defined in "fstab"
/var/lib/openqa/archive/testresults:
  file.directory:
    - user: geekotest
{%- endif %}

/etc/telegraf/telegraf.d/telegraf-webui.conf:
  file.managed:
    - template: jinja
    - source: salt://monitoring/telegraf/telegraf-webui.conf
    - user: root
    - group: root
    - mode: "0600"
    - makedirs: True
    - require:
      - pkg: server.packages
      - file: /etc/telegraf/scripts/salt_minions_up.sh

/etc/telegraf/scripts/salt_minions_up.sh:
  file.managed:
    - source: salt://monitoring/telegraf/scripts/salt_minions_up.sh
    - user: root
    - group: root
    - mode: "0755"
    - makedirs: True
    - require:
      - pkg: server.packages
      - file: /etc/telegraf/scripts/salt_minions_up.jq

/etc/telegraf/scripts/salt_minions_up.jq:
  file.managed:
    - source: salt://monitoring/telegraf/scripts/salt_minions_up.jq
    - user: root
    - group: root
    - mode: "0644"
    - require:
      - pkg: server.packages

{%- if not grains.get('noservices', False) %}
telegraf_sql_queries:
  postgres_user.present:
    - name: telegraf
    - login: True

{% for table in ['jobs', 'job_groups', 'job_group_parents', 'job_dependencies', 'workers'] %}
telegraf_db_{{ table }}:
  postgres_privileges.present:
    - name: telegraf
    - object_name: {{ table }}
    - object_type: table
    - privileges:
      - SELECT
    - maintenance_db: openqa
{% endfor %}

readonly_db_access:
  postgres_user.present:
    - name: openqa

{% for table in ['jobs', 'job_settings', 'job_modules', 'job_dependencies', 'job_groups', 'job_group_parents', 'workers', 'audit_events'] %}
readonly_db_access_{{ table }}:
  postgres_privileges.present:
    - name: openqa
    - object_name: {{ table }}
    - object_type: table
    - privileges:
      - SELECT
    - maintenance_db: openqa
{% endfor %}
{%- endif %}

# Ensure postgresql reads from conf.d
{% set psql_user = 'postgres' if not grains.get('noservices', False) else 'root' %}
postgresql-include_dir:
  file.keyvalue:
    - name: /srv/PSQL/data/postgresql.conf
    - key: include_dir
    - value: "'/etc/postgresql/conf.d'"
    - separator: ' = '
    - uncomment: '#'

/etc/postgresql/conf.d:
  file.directory:
    - user: {{ psql_user }}
    - group: {{ psql_user }}
    - mode: "0755"
    - makedirs: True

/etc/postgresql/conf.d/50-openqa.conf:
  file.managed:
    - user: {{ psql_user }}
    - group: {{ psql_user }}
    - mode: "0644"
    - contents: |
        # allow access to postgres database from outside so far this does not ensure
        # that the configuration becomes effective which needs a server restart
        listen_addresses = '*'

        work_mem = 64MB

        # shared_buffers: Dedicated memory for caching PostgreSQL working dataset.
        # effective_cache_size: Planner hint about total available cache (OS + DB).
        # Note: effective_cache_size does not allocate memory.
        shared_buffers = {{ (grains['mem_total'] * 0.25) | int }}MB
        effective_cache_size = {{ (grains['mem_total'] * 0.75) | int }}MB
        maintenance_work_mem = {{ [((grains['mem_total'] * 0.0625) | int), 2048] | min }}MB
        max_worker_processes = {{ grains['num_cpus'] }}
        max_parallel_workers = {{ grains['num_cpus'] }}
        max_parallel_workers_per_gather = {{ [(grains['num_cpus'] / 4) | int, 2] | max }}

        # avoid errors during updates, see
        # https://github.com/os-autoinst/openQA/blob/master/docs/Installing.md#postgresql-updates
        shared_preload_libraries = 'plpgsql'


/srv/PSQL/data/pg_hba.conf:
  file.append:
    - text: |
        # Allow passwordless read-only access for openQA from SUSE internal subnets only
        host    all             openqa          10.0.0.0/8              trust
        host    all             openqa          137.65.0.0/16           trust
        host    all             openqa          2a07:de40::/32          trust
        host    all             openqa          127.0.0.1/32            trust
        host    all             openqa          ::1/128                 trust

{%- if not grains.get('noservices', False) %}
postgresql.service:
  service.running:
    - enable: True
    - reload: True
    - watch:
      - file: /srv/PSQL/data/postgresql.conf
      - file: /etc/postgresql/conf.d/50-openqa.conf
      - file: /srv/PSQL/data/pg_hba.conf
{%- endif %}

/etc/vsftpd.conf:
  file.managed:
    - source: salt://vsftpd/vsftpd.conf
    - user: root
    - group: root
    - mode: "0600"
    - require:
      - pkg: server.packages

{%- if not grains.get('noservices', False) %}
vsftpd:
  service.running:
    - enable: True
    - watch:
      - file: /etc/vsftpd.conf
{%- endif %}

{%- if not grains.get('noservices', False) %}
apache2:
  service.dead:
    - enable: False
    - watch:
      - file: /etc/apache2/vhosts.d/openqa.conf
{%- endif %}

{%- if not grains.get('noservices', False) %}
webserver_running:
  service.running:
    - name: nginx
    - enable: True
    - watch:
      - file: /etc/nginx/vhosts.d/openqa.conf
      - file: /etc/nginx/vhosts.d/openqa-locations.inc
      - file: /etc/nginx/conf.d/dehydrated.inc
      - file: /etc/nginx/conf.d/openqa-asset-config.inc
      - file: /etc/nginx/nginx.conf

{%- endif %}

{%- if not grains.get('noservices', False) %}
salt-master.service:
  service.running:
    - enable: True
    - watch:
      - file: /etc/salt/master
{%- endif %}

/opt/git-sha-verify/:
  file.directory:
    - user: geekotest

# workaround for salt not being able to find git in test environment
gitconfig:
  git.config_unset:
    - name: foo
    - global: True
    - all: False

# workaround for git.cloned not being able to clone into existing directory
# owned by correct user
# https://github.com/saltstack/salt/issues/55926
git-sha-verify:
  cmd.run:
    - name: git clone https://gitlab.suse.de/qe/git-sha-verify-filtered /opt/git-sha-verify/
    - runas: geekotest
    - creates: /opt/git-sha-verify/.git/
    - require:
      - pkg: ca-certificates-suse
      - pkg: server.packages

git-sha-verify-origin:
  git.config_set:
    - name: remote.origin.url
    - value: https://gitlab.suse.de/qe/git-sha-verify-filtered
    - repo: /opt/git-sha-verify
    - user: geekotest
    - require:
      - cmd: git-sha-verify

git-sha-verify-migrate:
  cmd.run:
    - name: git -C /opt/git-sha-verify fetch origin && git -C /opt/git-sha-verify checkout -B main origin/main
    - runas: geekotest
    - creates: /opt/git-sha-verify/checkout_last_signed_commit.py
    - require:
      - git: git-sha-verify-origin

/opt/os-autoinst-scripts/:
  file.directory:
    - user: geekotest

# used by /usr/bin/python3 /opt/git-sha-verify/checkout_last_signed_commit.py
/var/lib/openqa/.gnupg/:
  file.directory:
    - user: geekotest
    - mode: '0700'

# workaround for git.cloned not being able to clone into existing directory
# owned by correct user
# https://github.com/saltstack/salt/issues/55926
git-clone-os-autoinst-scripts:
  cmd.run:
    - name: /usr/bin/python3 /opt/git-sha-verify/checkout_last_signed_commit.py -t /opt/os-autoinst-scripts/ -u git@github.com:os-autoinst/os-autoinst-scripts.git -k ssh gpg -c
    - creates: /opt/os-autoinst-scripts/.git/
    - runas: geekotest
    - require:
      - cmd: git-sha-verify
      - cmd: git-sha-verify-migrate
      - pkg: server.packages

os-autoinst-scripts-allowed-signers:
  git.config_set:
    - name: gpg.ssh.allowedSignersFile
    - value: /opt/os-autoinst-scripts/.git/allowed_signers_file
    - repo: /opt/os-autoinst-scripts
    - user: geekotest
    - require:
      - cmd: git-clone-os-autoinst-scripts

openqa-logwarn:
  cmd.run:
    - name: /usr/bin/python3 /opt/git-sha-verify/checkout_last_signed_commit.py -t /opt/openqa-logwarn/ -u https://github.com/os-autoinst/openqa-logwarn.git -k ssh gpg -c
    - creates: /opt/openqa-logwarn/.git/
    - require:
      - cmd: git-sha-verify
      - cmd: git-sha-verify-migrate
      - pkg: server.packages

openqa-logwarn-allowed-signers:
  git.config_set:
    - name: gpg.ssh.allowedSignersFile
    - value: /opt/openqa-logwarn/.git/allowed_signers_file
    - repo: /opt/openqa-logwarn
    - require:
      - cmd: openqa-logwarn

# Reference: https://progress.opensuse.org/issues/191449
/etc/systemd/system/update-os-autoinst-scripts.service:
  file.managed:
    - contents: |
        [Unit]
        Description=Update os-autoinst-scripts git repository
        [Service]
        Type=exec
        User=geekotest
        WorkingDirectory=/opt
        ExecStart=/usr/bin/python3 /opt/git-sha-verify/checkout_last_signed_commit.py -t /opt/os-autoinst-scripts/ -u git@github.com:os-autoinst/os-autoinst-scripts.git -k ssh gpg -c
    - onchanges_in:
      - systemd_daemon_reload

/etc/systemd/system/update-os-autoinst-scripts.timer:
  file.managed:
    - contents: |
        [Unit]
        Description=Update os-autoinst-scripts git repository
        [Timer]
        OnBootSec=1min
        OnUnitInactiveSec=5min
        Persistent=true
        [Install]
        WantedBy=timers.target

{%- if not grains.get('noservices', False) %}
update-os-autoinst-scripts.timer:
  service.running:
    - enable: True

/etc/systemd/system/update-git-sha-verify.timer:
  file.managed:
    - contents: |
        [Unit]
        Description=Daily update of git-sha-verify
        [Timer]
        OnCalendar=00:42
        Persistent=true
        [Install]
        WantedBy=timers.target

/etc/systemd/system/update-git-sha-verify.service:
  file.managed:
    - contents: |
        [Unit]
        Description=Update git-sha-verify
        [Service]
        Type=exec
        User=geekotest
        ExecStart=/usr/bin/git -C /opt/git-sha-verify/ pull -q --rebase

update-git-sha-verify.timer:
  service.running:
    - enable: True

/etc/systemd/system/logwarn.timer:
  file.managed:
    - contents: |
        [Unit]
        Description=Run logwarn every 12 hours
        [Timer]
        OnCalendar=00,12:00:00
        Persistent=true
        [Install]
        WantedBy=timers.target

/etc/systemd/system/logwarn.service:
  file.managed:
    - contents: |
        [Unit]
        Description=Logwarn E-Mail job
        [Service]
        Type=oneshot
        Environment=REPORTTO=osd-admins@suse.de
        ExecStart=/usr/bin/python3 /opt/git-sha-verify/checkout_last_signed_commit.py -t /opt/openqa-logwarn/ -u https://github.com/os-autoinst/openqa-logwarn.git -k ssh gpg -c
        ExecStart=/opt/openqa-logwarn/pretty_logwarn logwarn_openqa_webui
        ExecStart=/opt/openqa-logwarn/pretty_logwarn logwarn_gru
    - onchanges_in:
      - systemd_daemon_reload

logwarn.timer:
  service.running:
    - enable: True

cron.service:
  service.running:
    - enable: True
{%- endif %}

/etc/systemd/journald.conf.d/journal_size.conf:
  file.managed:
    - makedirs: True
    - contents: |
        [Journal]
        SystemMaxUse=80G
        SystemKeepFree=16G
        SystemMaxFileSize=1G
        SystemMaxFiles=200

/etc/systemd/system/systemd-journal-flush.service.d/storage.conf:
  file.managed:
    - mode: "0644"
    - makedirs: true
    - contents: |
        [Unit]
        RequiresMountsFor=/srv

# Explicitly mention our required mount points to avoid a non-booting machine
# See https://progress.opensuse.org/issues/162356 for details
# The mount points backed by the slow /space-slow btrfs disk only require their
# automount units so the web UI can start before /space-slow is mounted (which
# can take minutes). Any access to them is delayed until the mount is complete.
/etc/systemd/system/openqa-webui.service.d/storage.conf:
  file.managed:
    - mode: "0644"
    - makedirs: true
    - contents: |
        [Unit]
        RequiresMountsFor=/var/lib/openqa /var/lib/openqa/share
        Requires=var-lib-openqa-archive.automount var-lib-openqa-share-factory-hdd-fixed.automount var-lib-openqa-share-factory-iso-fixed.automount
        After=var-lib-openqa-archive.automount var-lib-openqa-share-factory-hdd-fixed.automount var-lib-openqa-share-factory-iso-fixed.automount

/etc/systemd/system/auditd.service.d/storage.conf:
  file.managed:
    - mode: "0644"
    - makedirs: true
    - contents: |
        [Unit]
        RequiresMountsFor=/srv

/etc/rsyncd.conf:
  file.managed:
    - source: salt://rsyncd/rsyncd.conf
    - user: root
    - group: root
    - mode: "0644"
    - require:
      - pkg: server.packages

{%- if not grains.get('noservices', False) %}
rsyncd:
  service.running:
    - enable: True
    - watch:
      - file: /etc/rsyncd.conf

openqa-dump-db.timer:
  service.running:
    - enable: True

{% for type in ['service', 'timer'] %}
# Prevent server unresponsiveness due to TRIM which is also debatable anyway
# on virtual machines
# https://progress.opensuse.org/issues/164427
fstrim.{{ type }}:
  service.dead:
    - enable: False
{% endfor %}

# salt-keys-check
/usr/local/bin/salt-keys-check:
  file.managed:
    - source: salt://openqa/salt-keys-check.py
    - user: root
    - group: root
    - mode: "0755"

/etc/systemd/system/salt-keys-check.service:
  file.managed:
    - mode: "0644"
    - contents: |
        [Unit]
        Description=Salt keys check
        After=salt-master.service
        Wants=salt-master.service
        [Service]
        Type=oneshot
        ExecStart=/usr/local/bin/salt-keys-check

/etc/systemd/system/salt-keys-check.timer:
  file.managed:
    - mode: "0644"
    - contents: |
        [Unit]
        Description=Timer to enqueue salt keys check every day
        [Timer]
        OnCalendar=daily
        Persistent=true
        [Install]
        WantedBy=timers.target

salt-keys-check.timer:
  service.running:
    - enable: True
{%- endif %}

# Avoiding unintended connection failures with SO_REUSEPORT, see
# https://progress.opensuse.org/issues/181736#note-17
# Tuning for PostgreSQL and system performance, see
# https://progress.opensuse.org/issues/199847
{%- set sysctl_settings = {
    'net.ipv4.tcp_migrate_req': 1,
    'vm.swappiness': 1,
    'vm.vfs_cache_pressure': 200,
} %}
{%- if grains['kernelrelease'] is defined and salt['pkg.version_cmp'](grains['kernelrelease'], '6.16') >= 0 %}
{%-   set _ = sysctl_settings.update({'vm.vfs_cache_pressure_denom': 100}) %}
{%- endif %}
{% for sysctl, value in sysctl_settings.items() %}
{{ sysctl }}:
  sysctl.present:
    - value: {{ value }}
{% endfor %}
