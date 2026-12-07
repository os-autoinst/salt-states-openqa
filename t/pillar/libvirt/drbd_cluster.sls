# Mock DRBD pair topology for rendering libvirt.drbd_cluster in CI
libvirt:
  fence_ipmi:
    login: ADMIN
    password: mock-fence-password
  drbd_cluster:
    disk: /dev/vg_test/lv_test
    nodes:
      - name: node1
        fqdn: node1.example.org
        address: 192.0.2.11
        node_id: 0
        fence_host: node1-bmc.example.org
      - name: node2
        fqdn: node2.example.org
        address: 192.0.2.12
        node_id: 1
        fence_host: node2-bmc.example.org
    domains:
      - testvm
