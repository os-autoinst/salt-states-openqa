include:
  - openqa.repos
  - jenkins.osc

{% set latest_java = salt['cmd.run']("zypper --xmlout --no-refresh --non-interactive search --provides java-openjdk-headless | grep -oE 'name=\"java-[0-9]+-openjdk-headless\"' | cut -d'\"' -f2 | sort -V | tail -n 1", python_shell=True, ignore_retcode=True) | trim %}

{% if not latest_java %}
java_determination_failed:
  test.fail_without_changes:
    - name: "Failed to determine the latest java-openjdk-headless package via zypper."
    - failhard: True
{% endif %}

{#- jspawnhelper of the JDK Jenkins runs on via /usr/bin/java, falling back to the one of latest_java before java is installed #}
{%- set java_bin = salt['cmd.run']("readlink -f /usr/bin/java", python_shell=False, ignore_retcode=True) | trim %}
{%- if java_bin.startswith('/usr/lib64/jvm/') and java_bin.endswith('/bin/java') %}
{%- set jspawnhelper = java_bin.rsplit('/bin/java', 1)[0] ~ '/lib/jspawnhelper' %}
{%- else %}
{%- set java_version = latest_java.split('-')[1] if latest_java else '' %}
{%- set jspawnhelper = '/usr/lib64/jvm/java-' ~ java_version ~ '-openjdk-' ~ java_version ~ '/lib/jspawnhelper' %}
{%- endif %}

jenkins.repo:
  pkgrepo.managed:
    - humanname: Jenkins CI
    - baseurl: https://pkg.origin.jenkins.io/opensuse-stable/
    - gpgautoimport: True
    - refresh: True
    - priority: 105
    - retry:
        attempts: 5
    - require_in:
      - pkg: jenkins

  pkg.installed:
    - name: jenkins
    - refresh: False

jenkins_java_pkg:
  pkg.installed:
    - name: {{ latest_java | tojson }}
    - refresh: False

jenkins_workflow_packages:
  pkg.installed:
    - refresh: False
    - retry:
        attempts: 5
    - pkgs:
        - os-autoinst-scripts-deps

/opt/os-autoinst-scripts:
  git.latest:
    - name: https://github.com/os-autoinst/os-autoinst-scripts.git
    - target: /opt/os-autoinst-scripts
    - depth: 1
    - rev: master
    - branch: master
    - force_reset: True
    - force_fetch: True

/usr/local/bin/update-jenkins-plugins:
  file.managed:
    - source: salt://jenkins/update-jenkins-plugins
    - mode: "0755"

{%- if not grains.get('noservices', False) %}

jenkins.service:
  service.running:
    - enable: True
    - require:
      - pkg: jenkins.repo
      - pkg: jenkins_java_pkg
    - watch:
      - pkg: jenkins.repo
      - pkg: jenkins_java_pkg

{% for type in ['service', 'timer'] %}
jenkins_plugins_update_{{ type }}:
  file.managed:
    - name: /etc/systemd/system/jenkins-plugins-update.{{ type }}
    - source: salt://jenkins/jenkins-plugins-update.{{ type }}
  module.run:
    - name: service.systemctl_reload
    - onchanges:
      - file: jenkins_plugins_update_{{ type }}
{% endfor %}

jenkins-plugins-update.timer:
  service.running:
    - enable: True
    - require:
      - jenkins_plugins_update_timer
{%- endif %}

{#- Package updates outside of salt, e.g. auto-upgrade, replace the JDK under the
running Jenkins and break process spawning, see
https://progress.opensuse.org/issues/210939 #}
{% for type in ['service', 'path'] %}
jenkins_restart_on_jdk_update_{{ type }}:
  file.managed:
    - name: /etc/systemd/system/jenkins-restart-on-jdk-update.{{ type }}
    - source: salt://jenkins/jenkins-restart-on-jdk-update.{{ type }}
    - template: jinja
    - context:
        jspawnhelper: {{ jspawnhelper | tojson }}
{%- if not grains.get('noservices', False) %}
  module.run:
    - name: service.systemctl_reload
    - onchanges:
      - file: jenkins_restart_on_jdk_update_{{ type }}
{%- endif %}
{% endfor %}

{%- if not grains.get('noservices', False) %}
jenkins-restart-on-jdk-update.path:
  service.running:
    - enable: True
    - require:
      - pkg: jenkins_java_pkg
      - jenkins_restart_on_jdk_update_service
    - watch:
      - jenkins_restart_on_jdk_update_path
{%- endif %}
