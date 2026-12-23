include:
  - libvirt
  - libvirt.drbd_mounts

drbd_packages:
  pkg.installed:
    - name: drbd-utils

# Mask legacy SysV wrapper drbd.service to prevent boot-time errors on Leap 16
drbd.service:
  service.masked
