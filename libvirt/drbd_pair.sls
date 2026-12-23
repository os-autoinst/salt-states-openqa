include:
  - libvirt

drbd_packages:
  pkg.installed:
    - refresh: false
    - pkgs:
        - drbd
        - drbd-kmp-default
        - drbd-utils

/etc/drbd.d/global_common.conf:
  file.managed:
    - source: salt://libvirt/drbd/global_common.conf
    - mode: "0644"
    - require:
        - pkg: drbd_packages

/etc/drbd.d/qsf-cluster.res:
  file.managed:
    - source: salt://libvirt/drbd/qsf-cluster.res
    - template: jinja
    - mode: "0644"
    - require:
        - pkg: drbd_packages

# Clean up stale test-mode temp files if present
/etc/drbd.d/qsf-cluster.res.salttest:
  file.absent

# Mask unmanaged drbd.service as promote and mounts are managed by the cluster
drbd.service:
  service.masked:
    - require:
        - pkg: drbd_packages
