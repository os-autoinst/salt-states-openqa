base:
  '*':
    - etc.fstab
    - system.packages.locks
    - network
    - network.accept_ra
    - network.sysconfig
    - salt.minion
    - sshd
    - sshd.aiagent
    - sysctl
    - chrony
    - kdump
    - monitoring.telegraf
    - security_sensor
    - udev.disk_descriptions
    - utilities
    - logging
    - rebootmgr
    - etc.zypper
    - ca-certificates
    - timezone_utc
    - openqa.postfix
  'G@roles:salt-master':
    - salt.master
  'G@needs_wireguard:True':
    - wireguard
  'not G@roles:webui and not G@roles:worker and not G@roles:salt-master':
    - auto-upgrade
  'G@roles:webui':
    - etc.webui
    - openqa.server
    - openqa.links
    - openqa.openqa-trigger-from-ibs
    - certificates.dehydrated
    - certificates.uefi-cert-update
  'G@roles:suse_metrics':
    - monitoring.maintenance_queue
    - monitoring.submissions_queue
    - monitoring.binary_coverage
  'G@roles:worker':
    - openqa.repos
    - openqa.worker
    - openqa.nvme_store
    - openqa.scripts
    - openqa.iscsi
    - openqa.openvswitch
    - openqa.openvswitch_boo1181418
    - openqa.dbus
    - openqa.recover-nfs
  'G@roles:webui or G@roles:worker or G@roles:salt-master':
    - openqa.auto-update
  'openqaworker3.suse.de':
    - openqa.hacustombridges
  'G@roles:worker and G@osarch:aarch64':
    - haveged
  'G@roles:monitor':
    - monitoring.sap_perf
    - monitoring.sleperf
    - monitoring.slo
    - monitoring.yam
    - monitoring.monitoring-software-repo
    - monitoring.grafana
    - monitoring.loki
    - monitoring.influxdb
    - monitoring.certificates
    - monitoring.bot-ng
    - certificates.dehydrated
  'G@roles:storage':
    - backup.rsnapshot_openqa_data
  'G@roles:backup_prg2 or G@roles:backup_nue2':
    - backup.rsnapshot_generic
  'G@roles:backup_prg2':
    - backup.mount_netapp_nfs
  'G@roles:jenkins':
    - jenkins
  'G@roles:libvirt':
    - libvirt
  'G@roles:external_openqa_hypervisor':
    - openqa.kvm_firewall
    - openqa.nfs_share
    - openqa.recover-nfs
  'G@roles:libvirt_storage':
    - libvirt.storage
  'G@drbd_single_node:True':
    - libvirt.drbd_single_node
  'G@drbd_systemd:True':
    - libvirt.drbd_systemd
  'G@drbd_cluster:True':
    - libvirt.drbd_cluster
  'G@roles:libvirt_cleanup':
    - libvirt.cleanup
  'G@roles:netboot_server or G@roles:netboot_server_nue2':
    - openqa.nfs_share
    - openqa.recover-nfs
    - openqa.netboot_server
  'G@roles:gitlab_runner_vlan2242':
    - gitlab_runner_vlan2242
  'openqa-piworker.qe.nue2.suse.org':
    - raspberrypi
  'tumblesle.qe.nue2.suse.org':
    - tumblesle
  '*.nue2.suse.org':
    - network.nue2
