salt-master:
  pkg.installed:
    - refresh: false
    - retry:
        attempts: 5

salt-master-deploy-deps:
  pkg.installed:
    - refresh: false
    - retry:
        attempts: 5
    - pkgs:
      - ack # deploy.yml uses ack on the master to detect Traceback output

salt-keys-check-deps:
  pkg.installed:
    - refresh: false
    - retry:
        attempts: 5
    - resolve_capabilities: true
    - pkgs:
      - python3-requests # imported by the salt-keys-check script below

# see https://build.opensuse.org/package/view_file/openSUSE:Leap:15.1/salt/use-adler32-algorithm-to-compute-string-checksums.patch
/etc/salt/master:
  file.replace:
    - pattern: '^(server_id_use_crc: )(.*)$'
    - repl: 'server_id_use_crc: adler32'
    - append_if_not_found: true

# Prevent slow machines to run into timeout in their response
# https://progress.opensuse.org/issues/58956
# also enable:
#  - ext_pillar
#  - ipv6
master_config:
  file.serialize:
    - name: /etc/salt/master
    - serializer: yaml
    - merge_if_exists: true
    - dataset:
        interface: "::"
        ipv6: true
        timeout: 120
        ext_pillar:
          - file_tree:
              root_dir: /srv/pillar
          - nodegroups:
              pillar_name: 'nodegroups'
        nodegroups:
          all: '*'
        # Reference: https://progress.opensuse.org/issues/58956
        # Provide detailed statistics of internal Salt calls
        # Documentation can be found here:
        # https://docs.saltproject.io/en/latest/ref/configuration/master.html#master-stats
        master_stats: true
        # Reduce noisy events
        # https://www.uyuni-project.org/uyuni-docs/en/uyuni/specialized-guides/large-deployments/tuning.html#auth-events
        auth_events: false
        # https://www.uyuni-project.org/uyuni-docs/en/uyuni/specialized-guides/large-deployments/tuning.html#minion-data-cache-events
        minion_data_cache_events: false
        # https://progress.opensuse.org/issues/200012
        rotate_aes_key: true
        ping_on_rotate: true
        # hide information for successful states by default
        state_verbose: false
        state_output: changes

# salt-keys-check
/usr/local/bin/salt-keys-check:
  file.managed:
    - source: salt://salt/salt-keys-check.py
    - user: root
    - group: root
    - mode: "0755"
    - require:
      - pkg: salt-keys-check-deps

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

{%- if not grains.get('noservices', False) %}
salt-master.service:
  service.running:
    - enable: True
    - watch:
      - file: /etc/salt/master

salt-keys-check.timer:
  service.running:
    - enable: True
{%- endif %}
