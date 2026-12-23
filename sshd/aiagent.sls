include:
  - sudo

# Unprivileged account for AI agents investigating hosts: no sudo, read access
# to the system journal, allowed keys come from pillar aiagent:pub_ssh_keys.
# The home directory belongs to root so the account cannot replace its own
# authorized_keys and lift the "restrict" option.

# usually created by systemd, ensure it for containers
systemd-journal:
  group.present:
    - system: True

aiagent:
  user.present:
    - fullname: AI agent for read-only host investigation
    - shell: /bin/bash
    - home: /home/aiagent
    - createhome: False
    # optional so that test=True passes before the group is created
    - optional_groups:
      - systemd-journal
    - require:
      - group: systemd-journal

aiagent_home:
  file.directory:
    - names:
      - /home/aiagent
      - /home/aiagent/.ssh
    - user: root
    - group: root
    - mode: "0755"
    - require:
      - user: aiagent

/home/aiagent/.ssh/authorized_keys:
  file.managed:
    - user: root
    - group: root
    - mode: "0644"
    - contents: |
        # Managed by salt (sshd/aiagent), keys from pillar aiagent:pub_ssh_keys
        {%- for pub_ssh_key in salt['pillar.get']('aiagent:pub_ssh_keys', []) %}
        restrict {{ pub_ssh_key }}
        {%- endfor %}
    - require:
      - file: aiagent_home

# overrides the openSUSE default "ALL ALL=(ALL) ALL" rule which would allow
# sudo with the root password
/etc/sudoers.d/aiagent:
  file.managed:
    - mode: "0600"
    - contents:
      - 'aiagent ALL=(ALL) !ALL'
    - require:
      - sudo
