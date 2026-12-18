{%- set roles = grains.get('roles', []) or [] %}
{%- if roles is string %}
  {%- set roles = roles.replace(',', ' ').split() %}
{%- endif %}

telegraf.packages:
  pkg.installed:
    - refresh: False
    - retry:
        attempts: 5
    - pkgs:
      - telegraf # to collect metrics
      - iputils # ping for telegraf

/etc/telegraf/telegraf.conf:
  file.managed:
    - template: jinja
    - source: salt://monitoring/telegraf/telegraf-common.conf
    - user: root
    - group: root
    - mode: "0600"
    - require:
      - pkg: telegraf.packages

{%- if 'salt-master' in roles %}
telegraf-salt-master-deps:
  pkg.installed:
    - refresh: False
    - pkgs:
      - jq # for the salt minion reachability telegraf collector

/etc/telegraf/scripts/salt_minions_up.sh:
  file.managed:
    - source: salt://monitoring/telegraf/scripts/salt_minions_up.sh
    - user: root
    - group: root
    - mode: "0755"
    - makedirs: True
    - require:
      - pkg: telegraf-salt-master-deps

/etc/telegraf/scripts/salt_minions_up.jq:
  file.managed:
    - source: salt://monitoring/telegraf/scripts/salt_minions_up.jq
    - user: root
    - group: root
    - mode: "0644"
    - makedirs: True
    - require:
      - pkg: telegraf-salt-master-deps

/etc/telegraf/telegraf.d/telegraf-salt-master.conf:
  file.managed:
    - template: jinja
    - source: salt://monitoring/telegraf/telegraf-salt-master.conf
    - user: root
    - group: root
    - mode: "0600"
    - makedirs: True
    - require:
      - pkg: telegraf.packages
      - file: /etc/telegraf/scripts/salt_minions_up.sh
      - file: /etc/telegraf/scripts/salt_minions_up.jq
{%- endif %}

/etc/systemd/system/telegraf.service:
  file.managed:
    - source: salt://monitoring/telegraf/telegraf.service
    - require:
      - pkg: telegraf.packages

{%- if not grains.get('noservices', False) %}
telegraf:
  service.running:
    - enable: true
    - watch:
      - file: /etc/telegraf/telegraf.conf
    {%- if 'webui' in roles or 'worker' in roles or 'salt-master' in roles %}
      - file: /etc/telegraf/telegraf.d/*
    {%- endif %}
{%- endif %}

/etc/telegraf/scripts/telegraf_config_check.sh:
  file.managed:
    - source: salt://monitoring/telegraf/scripts/telegraf_config_check.sh
    - user: root
    - group: root
    - mode: "0700"
    - makedirs: true
    - require:
      - pkg: telegraf.packages

{% for unit in ['telegraf-config-check.service', 'telegraf-config-check.path', 'telegraf-config-check.timer'] %}
/etc/systemd/system/{{ unit }}:
  file.managed:
    - source: salt://monitoring/telegraf/{{ unit }}
    - require:
      - pkg: telegraf.packages
{%- if not grains.get('noservices', False) %}
  module.run:
    - name: service.systemctl_reload
    - onchanges:
      - file: /etc/systemd/system/{{ unit }}
{%- endif %}
{% endfor %}

{%- if not grains.get('noservices', False) %}
telegraf-config-check.path:
  service.running:
    - enable: true
    - require:
      - file: /etc/systemd/system/telegraf-config-check.path

telegraf-config-check.timer:
  service.running:
    - enable: true
    - require:
      - file: /etc/systemd/system/telegraf-config-check.timer
{%- endif %}

/etc/telegraf/scripts/systemd_list_service_by_state_for_telegraf.sh:
  file.managed:
    - source: salt://monitoring/telegraf/scripts/systemd_list_service_by_state_for_telegraf.sh
    - user: root
    - group: root
    - mode: "0700"
    - makedirs: true
    - require:
      - pkg: telegraf.packages

