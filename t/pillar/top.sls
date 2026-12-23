base:
  '*':
    - sshd.users
    - salt.mine
    - disks.descriptions
    - openqa.commonconf
    - network.sysconfig
  'G@roles:webui':
    - openqa.server
    - certificates.hosts
  'G@roles:monitor':
    - certificates.hosts
    - openqa.monitoring
  'G@roles:worker':
    - openqa.workerconf
  'G@roles:jenkins':
    - jenkins.osc
  'G@drbd_cluster:True':
    - libvirt.drbd_cluster
