{%- set creds = pillar.get('jenkins_osc_credentials', {}) %}
{%- if creds %}
/var/lib/jenkins/.config/osc:
  file.directory:
    - user: jenkins
    - group: jenkins
    - mode: "0700"
    - makedirs: True
    - require:
      - pkg: jenkins.repo

/var/lib/jenkins/.config/osc/oscrc:
  file.managed:
    - user: jenkins
    - group: jenkins
    - mode: "0600"
    - require:
      - file: /var/lib/jenkins/.config/osc
    - contents: |
        [general]
        apiurl = https://api.opensuse.org
        su-wrapper = sudo

        [https://api.opensuse.org]
        user = {{ creds.get('user', '') }}
        pass = {{ creds.get('pass', '') }}

        [https://api.suse.de]
        user = {{ creds.get('user', '') }}
        pass = {{ creds.get('pass', '') }}
{%- endif %}
