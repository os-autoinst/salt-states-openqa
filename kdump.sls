kdump:
  pkg.installed:
    - refresh: False
    - retry:  # some packages can change rapidly in our repos needing a retry as zypper does not do that
        attempts: 5

python3-augeas:
  pkg.installed:
    # python3 is now a capability provided by a minor version package
    - resolve_capabilities: True
    - refresh: False
    - retry:
        attempts: 5

{%- set salt_manages = 'Tumbleweed' not in grains['oscodename'] and grains['osmajorrelease']|int < 16 %}
{%- set crashkernel = ('crashkernel=307M,high crashkernel=72M,low' if grains['osarch'] == 'x86_64' else 'crashkernel=307M') if salt_manages else '' %}
# salt's own "+=" lines from earlier runs reserve nothing because a base
# assignment written later in the file wins when it is sourced. The XEN base
# assignment is left alone: no minion installs xen-kernel, and mania and
# openqaw5-xen carry a tuned crashkernel=<size>\<limit range there.
/etc/default/grub:
  file.replace:
    - pattern: '^GRUB_CMDLINE_(?:LINUX|XEN)_DEFAULT\+=" crashkernel=[^"]*"\n'
    - repl: ''
    - ignore_if_missing: True  # not all roles install grub, e.g. the CI test containers
{%- if salt_manages %}
grub-crashkernel:
  file.replace:
    - name: /etc/default/grub
    # a base assignment that already carries a crashkernel token keeps it: on
    # openqaw5-xen that is crashkernel=113M,high crashkernel=72M,low, sized for
    # its 3G RAM where salt's 307M would reserve a tenth of it
    - pattern: '^GRUB_CMDLINE_LINUX_DEFAULT="((?:(?!crashkernel=).)*)"$'
    - repl: 'GRUB_CMDLINE_LINUX_DEFAULT="\1 {{ crashkernel }}"'
    - ignore_if_missing: True  # not all roles install grub, e.g. the CI test containers
{%- else %}
# the kdump package owns the parameter here: kdumptool writes the vendor sizes
# into the bootloader, so salt writes none and lets the tool run after every
# grub2-mkconfig, including the one from openqa/worker.sls
kdumptool-commandline-update:
  cmd.run:
    - name: 'kdumptool commandline -c -U'
    - require:
      - cmd: update grub config with crashkernel setting
    - order: last
    - unless: 'kdumptool commandline -c'
{%- endif %}

update grub config with crashkernel setting:
  cmd.run:
    - name: 'grub2-mkconfig -o /boot/grub2/grub.cfg'
    - onchanges:
      - file: /etc/default/grub
{%- if salt_manages %}
      - file: grub-crashkernel
{%- endif %}
    - onlyif: grub2-probe /boot

/etc/systemd/system/check-for-kernel-crash.service:
  file.managed:
    - mode: "0644"
    - source: salt://openqa/check-for-kernel-crash.service

kdump-conf:
  augeas.change:
    - require:
      - pkg: python3-augeas
    - lens: Shellvars.lns
    - context: /files/etc/sysconfig/kdump
    - changes:
      - set KDUMP_SMTP_SERVER '"localhost"'
      - set KDUMP_NOTIFICATION_TO '"osd-admins@suse.de"'

{%- if not grains.get('noservices', False) %}
# as kdump needs reserved memory which is only made effective by a reboot we
# must not start the service but only enable it to be started on bootup
kdump-service:
  service.enabled:
    - name: kdump.service

check-for-kernel-crash:
  service.enabled
{%- endif %}
