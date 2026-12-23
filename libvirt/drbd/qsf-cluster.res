{%- set cluster = salt['pillar.get']('libvirt:drbd_cluster') -%}
{%- set nodes = cluster['nodes'] -%}
resource r0 {
    startup {
        wfc-timeout  30;
        degr-wfc-timeout 15;
        outdated-wfc-timeout 10;
    }
    net {
        verify-alg crc32c;
        after-sb-0pri discard-zero-changes;
        after-sb-1pri discard-secondary;
        after-sb-2pri disconnect;
        fencing resource-and-stonith;
    }
    handlers {
        fence-peer "/usr/lib/drbd/crm-fence-peer.9.sh";
        after-resync-target "/usr/lib/drbd/crm-unfence-peer.9.sh";
    }
{%- for node in nodes %}
    on {{ node['name'] }} {
        device    /dev/drbd0;
        disk      {{ cluster['disk'] }};
        address   {{ node['address'] }}:7789;
        meta-disk internal;
        node-id   {{ node['node_id'] }};
    }
{%- endfor %}
}
