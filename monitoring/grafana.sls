{% import_yaml 'monitoring/grafana/webui_services.yaml' as webui_services %}
{% import_yaml 'monitoring/grafana/saltmaster_services.yaml' as saltmaster_services %}

{% set dashboard_template_folder = '/var/lib/grafana/dashboards' %}


{% set workernames_list = salt['mine.get']('roles:worker', 'nodename', tgt_type='grain').values()|list %} #list of all worker names (no fqdn, just the name)
{% set workernames = workernames_list|reject('match', '^d[0-9]+')|list %} # remove any worker with hostname in format d100, d200 etc
{% set worker_dashboardnames = (workernames | map('regex_replace', '^(.*)$', 'worker-\\1.json'))|list %} #we name our dashboards "worker-$nodename.json"
{% set templated_dashboardnames = ['webui.services.json', 'certificates.json'] %}
{% set manual_dashboardnames = ['webui.dashboard.json', 'failed_systemd_services.json', 'automatic_actions.json', 'job_age.json', 'openqa_jobs.json', 'status_overview.json', 'monitoring.json', 'maintenance_update_queue.json', 'agile.dashboard.json', 'sap_perf_gitlab_commits.json', 'sleperf_metrics.json', 'deploy_runtime.json', 'iam_metrics.json', 'binary_coverage.json'] %}
{% set genericnames = salt['mine.get']('not G@roles:webui and not G@roles:worker', 'nodename', tgt_type='compound').values()|list %} #list names of all generic hosts
{% set generic_dashboardnames = (genericnames | map('regex_replace', '^(.*)$', 'generic-\\1.json'))|list %} #we name our dashboards for generic hosts "generic-$nodename.json"
{% set saltmasternames_list = salt['mine.get']('G@roles:salt-master', 'nodename', tgt_type='compound').values()|list %} #names of all dedicated salt-master hosts
{% set saltmaster_dashboardnames = (saltmasternames_list | map('regex_replace', '^(.*)$', 'saltmaster-\\1.json'))|list %} #we name our dashboards "saltmaster-$nodename.json"
{% set grafana_plugins = ['grafana-image-renderer', 'blackmirror1-singlestat-math-panel'] %}
{% set preserved_dashboards = worker_dashboardnames + generic_dashboardnames + saltmaster_dashboardnames + templated_dashboardnames + manual_dashboardnames %}
{% set services_for_templated_dashboards = webui_services.keys() | join(' ') %}
{% set services_for_saltmaster_dashboards = saltmaster_services.keys() | join(' ') %}
{% set provisioned_alerts = ['stacked-backlog-no-data.yaml', 'dashboard-automatic-actions.yaml', 'failed-systemd-services.yaml', 'dashboard-job-age.yaml', 'dashboard-monitoring.yaml', 'dashboard-openqa-jobs-test.yaml', 'dashboard-WebuiDb.yaml', 'inodes.yaml', 'http_response_codes.yaml', 'network-availability.yaml', 'deployment-run-time.yaml', 'bot-ng.yaml', 'salt-minions.yaml'] %}

grafana:
  pkg.installed:
    - refresh: False
    - retry:  # some packages can change rapidly in our repos needing a retry as zypper does not do that
        attempts: 5

/etc/tmpfiles.d/grafana.conf:
  file.managed:
    - contents:
      - 'd      /run/grafana            0770 root grafana -'

adjust_tmpfiles:
  cmd.run:
    - name: 'systemd-tmpfiles --create'
    - onchanges:
      - file: /etc/tmpfiles.d/grafana.conf

/usr/local/bin/reload-grafana.sh:
  file.managed:
    - source: salt://monitoring/grafana/reload_grafana.sh
    - mode: "0755"

grafana-cleanup-deps:
  pkg.installed:
    - refresh: False
    - pkgs:
      - curl
      - jq

/usr/local/bin/cleanup-stale-grafana.sh:
  file.managed:
    - source: salt://monitoring/grafana/cleanup_stale_alerts.sh
    - mode: "0755"
    - require:
      - pkg: grafana-cleanup-deps

{%- if not grains.get('noservices', False) and grains.get('virtual', '') != 'container' %}
{% for grafana_overwrite in ['00-enable-reload', '01-service-fail-mail'] %}
/etc/systemd/system/grafana-server.service.d/{{ grafana_overwrite }}.conf:
  file.managed:
    - source: salt://monitoring/grafana/{{ grafana_overwrite }}.conf
    - template: jinja
    - mode: "0644"
    - makedirs: True
  module.run:
    - name: service.systemctl_reload
    - onchanges:
      - file: /etc/systemd/system/grafana-server.service.d/{{ grafana_overwrite }}.conf
{% endfor %}

error_mail_service:
  file.managed:
    - name: /etc/systemd/system/grafana-error-mail.service
    - source: salt://monitoring/grafana/grafana-error-mail.service
    - mode: "0644"
  module.run:
    - name: service.systemctl_reload
    - onchanges:
      - file: error_mail_service
{%- endif %}

include:
 - monitoring.nginx

reverse-proxy-group:
  group.present:
  - addusers:
    - nginx
  - require:
    - nginx

/etc/grafana/grafana.ini:
  ini.options_present:
    - separator: '='
    - strict: true
    - sections:
        server:
          protocol: socket
          domain: 'monitor.qa.suse.de'
          root_url: 'https://monitor.qa.suse.de'
          socket: '/var/run/grafana/grafana.socket'
        analytics:
          reporting_enabled: false
          check_for_updates: false
        snapshots:
          external_enabled: false
        dashboards:
          versions_to_keep: 40
        users:
          allow_sign_up: false
          allow_org_create: false
        auth.anonymous:
          enabled: true
          org_name: 'SUSE'
          org_role: 'Viewer'
        auth.ldap:
          enabled: false
        auth.generic_oauth:
          enabled: true
          name: 'SUSEID'
          allow_sign_up: true
          auto_login: true
          signout_redirect_url: '/'
          client_id: {{ pillar['credentials']['grafana']['oauth2']['client_id'] }}
          client_secret: {{ pillar['credentials']['grafana']['oauth2']['client_secret'] }}
          scopes: 'openid profile email'
          auth_url: 'https://id.suse.com/application/o/authorize/'
          token_url: 'https://id.suse.com/application/o/token/'
          api_url: 'https://id.suse.com/application/o/userinfo/'
          login_attribute_path: 'sub'
          name_attribute_path: 'name'
          email_attribute_path: 'email'
          skip_org_role_sync: true
        smtp:
          enabled: true
          host: 'localhost:25'
          from_address: 'osd-admins@suse.de'
          from_name: 'Grafana'
        security:
          allow_embedding: true
        panels:
          disable_sanitize_html: true
        unified_alerting:
          enabled: true
        date_formats:
          default_timezone: 'UTC'
        feature_toggles:
          enable: panelTitleSearch

/etc/grafana/ldap.toml:
  file.absent

/etc/grafana/provisioning/dashboards/salt.yaml:
  file.managed:
    - source: salt://monitoring/grafana/salt.yaml

{% for provisioned_alert in provisioned_alerts %}
/etc/grafana/provisioning/alerting/{{ provisioned_alert }}:
  file.managed:
    - makedirs: true
    - mode: "0644"
    - source: salt://monitoring/grafana/alerting/{{ provisioned_alert }}
{% endfor %}

{% for plugin in grafana_plugins %}
install_{{ plugin }}:
  cmd.run:
    - name: /usr/sbin/grafana-cli plugins install {{ plugin }}
    - runas: grafana
    - creates: /var/lib/grafana/plugins/{{ plugin }}
{% endfor %}

#remove all dashboards which are not preserved (see manual_dashboardnames above)
#and that do not appear in the mine anymore (e.g. decommissioned workers)
dashboard-cleanup:
{% if preserved_dashboards|length > 0 %}
  cmd.run: #this find statement only works if we have at least one dashboard to preserve
    - cwd: {{ dashboard_template_folder }}
    - name: find -type f ! -name {{ preserved_dashboards|join(' ! -name ') }} -delete
{% else %}
  file.directory: #if we have absolutely no node, just purge the folder
    - name: {{ dashboard_template_folder }}
    - clean: true
{% endif %}

#create dashboards manually defined but managed by salt
{% for manual_dashboardname in manual_dashboardnames %}
{{ "/".join([dashboard_template_folder, manual_dashboardname]) }}: #works even if variables already contain slashes
  file.managed:
    - source: salt://monitoring/grafana/{{ manual_dashboardname }}
{% endfor %}

#create templated dashboards
{% for templated_dashboardname in templated_dashboardnames %}
{{ "/".join([dashboard_template_folder, templated_dashboardname]) }}: #works even if variables already contain slashes
  file.managed:
    - source: salt://monitoring/grafana/{{ templated_dashboardname }}.template
    - template: jinja
    - services: {{ services_for_templated_dashboards }}
    - service_panel_ids: {{ webui_services | tojson }}
    - host: openqa
    - dashboard_uid: webuiSyS
    - dashboard_title: Webui Systemd Services
    - rule_uid_prefix: ''
    - rule_uid_suffix: '_service_alert'

{% set provisioned_alert = templated_dashboardname | replace(".json", ".yaml") %}
/etc/grafana/provisioning/alerting/dashboard-{{ provisioned_alert }}:
  file.managed:
    - source: salt://monitoring/grafana/alerting/templates/{{ provisioned_alert }}.template
    - template: jinja
    - services: {{ services_for_templated_dashboards }}
    - service_panel_ids: {{ webui_services | tojson }}
    - host: openqa
    - dashboard_uid: webuiSyS
    - dashboard_title: Webui Systemd Services
    - rule_uid_prefix: ''
    - rule_uid_suffix: '_service_alert'
{% do provisioned_alerts.append('dashboard-' + provisioned_alert) %}
{% endfor %}

#create dashboards and alerts for each worker contained in the mine
#iterating over worker_dashboardnames would be cleaner but we need the workername itself for the template
{% for workername in workernames -%}
{% set host_interface = salt['mine.get']("nodename:" + workername, 'network.interfaces', 'grain').keys()|first|default() %}
{{ "/".join([dashboard_template_folder, "worker-" + workername + ".json"]) }}: #same as for manual dashboards too
  file.managed:
    - source: salt://monitoring/grafana/worker.json.template
    - mode: "0644"
    - template: jinja
    - worker: {{ workername }}
    - host_interface: {{ host_interface }}

/etc/grafana/provisioning/alerting/dashboard-WD{{ workername }}.yaml:
  file.managed:
    - source: salt://monitoring/grafana/alerting/templates/worker-alerts.yaml.template
    - mode: "0644"
    - template: jinja
    - worker: {{ workername }}
    - host_interface: {{ host_interface }}
{% do provisioned_alerts.append('dashboard-WD' + workername + '.yaml') %}
{% endfor %}

#create dashboards for each generic host contained in the mine
{% for genericname in genericnames -%}
{% set host_interface = salt['mine.get']("nodename:" + genericname, 'network.interfaces', 'grain').keys()|first|default() %}
{{ "/".join([dashboard_template_folder, "generic-" + genericname + ".json"]) }}: #same as for manual dashboards too
  file.managed:
    - source: salt://monitoring/grafana/generic.json.template
    - mode: "0644"
    - template: jinja
    - generic_host: {{ genericname }}
    - host_interface: {{ host_interface }}

/etc/grafana/provisioning/alerting/dashboard-GD{{ genericname }}.yaml:
  file.managed:
    - source: salt://monitoring/grafana/alerting/templates/generic-machine-alerts.yaml.template
    - mode: "0644"
    - template: jinja
    - generic_host: {{ genericname }}
    - host_interface: {{ host_interface }}
{% do provisioned_alerts.append('dashboard-GD' + genericname + '.yaml') %}
{% endfor %}

#create dashboards and alerts for each dedicated salt-master host contained in the mine
{% for saltmastername in saltmasternames_list %}
{% set saltmaster_dashboard_uid = ('SM' ~ saltmastername) if (('SM' ~ saltmastername) | length) <= 40 else (('SM' ~ saltmastername) | sha512)[:40] %}
{% set saltmaster_rule_uid_prefix = saltmaster_dashboard_uid ~ '-' %}
{{ "/".join([dashboard_template_folder, "saltmaster-" + saltmastername + ".json"]) }}: #same as for manual dashboards too
  file.managed:
    - source: salt://monitoring/grafana/webui.services.json.template
    - mode: "0644"
    - template: jinja
    - services: {{ services_for_saltmaster_dashboards }}
    - service_panel_ids: {{ saltmaster_services | tojson }}
    - host: {{ saltmastername }}
    - dashboard_uid: {{ saltmaster_dashboard_uid }}
    - dashboard_title: Salt Master Systemd Services for {{ saltmastername }}
    - rule_uid_prefix: {{ saltmaster_rule_uid_prefix }}
    - rule_uid_suffix: '_alert'

/etc/grafana/provisioning/alerting/dashboard-{{ saltmaster_dashboard_uid }}.yaml:
  file.managed:
    - source: salt://monitoring/grafana/alerting/templates/webui.services.yaml.template
    - mode: "0644"
    - template: jinja
    - services: {{ services_for_saltmaster_dashboards }}
    - service_panel_ids: {{ saltmaster_services | tojson }}
    - host: {{ saltmastername }}
    - dashboard_uid: {{ saltmaster_dashboard_uid }}
    - dashboard_title: Salt Master Systemd Services for {{ saltmastername }}
    - rule_uid_prefix: {{ saltmaster_rule_uid_prefix }}
    - rule_uid_suffix: '_alert'
{% do provisioned_alerts.append('dashboard-' + saltmaster_dashboard_uid + '.yaml') %}
{% endfor %}

# remove all alerts which are not provisioned anymore
alert-cleanup:
{% set provisioned_alerts_folder = '/etc/grafana/provisioning/alerting' %}
{% if provisioned_alerts | length > 0 %}
  cmd.run:
    - cwd: {{ provisioned_alerts_folder }}
    - name: find -type f ! -name {{ provisioned_alerts | join(' ! -name ') }} -delete
{% else %}
  file.directory:
    - name: {{ provisioned_alerts_folder }}
    - clean: true
{% endif %}

# remove alerts explicitly mentioned by a deletionRule
/etc/grafana/provisioning/alerting/alerts_to_delete.yaml:
  file.managed:
    - source: salt://monitoring/grafana/alerting/alerts_to_delete.yaml
    - mode: "0644"

{%- if not grains.get('noservices', False) and grains.get('virtual', '') != 'container' %}
grafana-server:
  service.running:
    - enable: true
    - reload: true
    - watch:
{% for plugin in grafana_plugins %}
      - cmd: install_{{ plugin }}
{% endfor %}
      - file: /etc/grafana/*
      - file: {{ dashboard_template_folder }}*

# remove stale alert rules from grafana's database (dashboards are handled by dashboard-cleanup)
cleanup-stale-grafana:
  cmd.run:
    - name: {{ ('/usr/local/bin/cleanup-stale-grafana.sh admin ' ~ (pillar['credentials']['grafana']['admin_password'] | quote)) | yaml_encode }}
    - require:
      - file: /usr/local/bin/cleanup-stale-grafana.sh
      - alert-cleanup
      - dashboard-cleanup
      - service: grafana-server
{%- endif %}
