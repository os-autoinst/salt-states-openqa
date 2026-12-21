cronie:
  pkg.installed:
    - refresh: False
    - retry:
        attempts: 5

/etc/systemd/system/nfs-server.service.d/require-mount.conf:
  file.managed:
    - mode: "0644"
    - makedirs: true
    - contents: |
        # Prevent NFS server to serve the unmounted empty directory in case of
        # temporary disablement of mount entries in /etc/fstab
        [Unit]
        ConditionPathIsMountPoint=/var/lib/openqa/share

{%- if not grains.get('noservices', False) %}
nfs-server:
  service.running:
    - enable: True
    - restart: True
    - watch:
      - file: /etc/systemd/system/nfs-server.service.d/require-mount.conf
      - file: /etc/exports
{%- endif %}

/etc/logrotate.d/postgresql:
  file.managed:
    - source: salt://etc/webui/logrotate.d/postgresql
/etc/logrotate.d/openqa:
  file.managed:
    - source: salt://etc/webui/logrotate.d/openqa
/etc/cron.d/SLES.CRON:
  file.managed:
    - source: salt://etc/webui/cron.d/SLES.CRON
/etc/cron.hourly/logrotate:
  file.absent
/etc/exports:
  file.managed:
    - source: salt://etc/webui/exports
/etc/tmpfiles.d/fs-tmp.conf:
  file.managed:
    - source: salt://etc/webui/tmpfiles.d/fs-tmp.conf
/etc/tmpfiles.d/fs-var-tmp.conf:
  file.managed:
    - source: salt://etc/webui/tmpfiles.d/fs-var-tmp.conf
/etc/tmpfiles.d/openqa-staging.conf:
  file.managed:
    - source: salt://etc/webui/tmpfiles.d/openqa-staging.conf

/etc/security/limits.d/90-user-filesize.conf:
  file.managed:
    - source: salt://etc/webui/limits.d/90-user-filesize.conf
    - makedirs: True

/etc/security/limits.d/91-geekotest-filesize.conf:
  file.managed:
    - source: salt://etc/webui/limits.d/91-geekotest-filesize.conf
    - makedirs: True
