{%- set fence = salt['pillar.get']('libvirt:fence_ipmi', {}) or {} %}
{%- set fence_password = fence.get('password', '') %}
{%- set domains = salt['pillar.get']('libvirt:drbd_cluster:domains', []) %}

include:
  - libvirt.drbd_pair

cluster_packages:
  pkg.installed:
    - refresh: false
    - pkgs:
      - corosync
      - crmsh
      - fence-agents-ipmilan
      - pacemaker

/etc/pacemaker/fence-ipmi.sh:
  file.managed:
    - source: salt://libvirt/drbd/fence-ipmi.sh
    - template: jinja
    - user: root
    - group: root
    - mode: "0700"
    - show_changes: false
    - context:
        password: {{ fence_password }}
    - require:
        - pkg: cluster_packages

/etc/pacemaker/cluster.cib:
  file.managed:
    - source: salt://libvirt/drbd/cluster.cib
    - template: jinja
    - user: root
    - group: haclient
    - mode: "0640"
    - require:
        - pkg: cluster_packages

/etc/corosync/corosync.conf:
  file.managed:
    - source: salt://libvirt/drbd/corosync.conf
    - template: jinja
    - mode: "0644"
    - require:
        - pkg: cluster_packages

# corosync runs without crypto and an authkey, so no secret is managed here.
# Enabling crypto needs a shared key on both nodes and a coordinated restart.
corosync:
  service.running:
    - enable: true
    - require:
        - pkg: cluster_packages
        - file: /etc/corosync/corosync.conf

pacemaker:
  service.running:
    - enable: true
    - require:
        - service: corosync

# One owner of promote and mounts: the cluster, never systemd. Guests are shut
# down in the window, so nothing is lost while this hands the device over.
remove_systemd_drbd_mounts:
  file.absent:
    - names:
        - /etc/systemd/system/var-lib-libvirt-images.mount
        - /etc/systemd/system/etc-libvirt.mount
  cmd.run:
    - name: systemctl daemon-reload
    - onchanges:
        - file: remove_systemd_drbd_mounts

release_systemd_drbd_path:
  service.dead:
    - names:
        - drbd-promote@r0.service
        - drbd@r0.target
    - enable: false
    - require:
        - service: pacemaker
        - file: remove_systemd_drbd_mounts

# A running domain missing from the pillar would not fail over. Fail instead
# of silently leaving part of the workload out of the cluster.
check_managed_domains:
  cmd.run:
    - name: |
        running=$(virsh -c qemu:///system list --name) || exit 1
        for d in $running; do
          case " {{ domains | join(' ') }} " in
            *" $d "*) ;;
            *) echo "Running domain '$d' is not in libvirt:drbd_cluster:domains"; exit 1 ;;
          esac
        done
    - unless: |
        running=$(virsh -c qemu:///system list --name) || exit 1
        for d in $running; do
          case " {{ domains | join(' ') }} " in
            *" $d "*) ;;
            *) exit 1 ;;
          esac
        done
    - onlyif: mountpoint -q /etc/libvirt

# Reapplied only when the rendered CIB changes, so an admin's crm resource stop
# is not overridden by every highstate
load_cluster_cib:
  cmd.run:
    - name: crm configure load update /etc/pacemaker/cluster.cib
    - onchanges:
        - file: /etc/pacemaker/cluster.cib
    - retry:
        attempts: 12
        interval: 5
    - require:
        - file: /etc/pacemaker/cluster.cib
        - file: /etc/pacemaker/fence-ipmi.sh
        - service: pacemaker
        - service: release_systemd_drbd_path
