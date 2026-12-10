{%- set worker_packages = [
  'openQA-worker',
  'xterm-console',
  'samba',
  'os-autoinst-openvswitch',
  'x3270',
  'icewm-lite',
  'xorg-x11-Xvnc',
  'xdotool',
  'e2fsprogs',
  'ipmitool',
  'net-snmp',
  'libcap-progs',
  'bridge-utils',
] %}
{%- if salt['pkg.version_cmp'](grains['osrelease'], '15.6') <= 0 %}
{#- For VP9 support in os-autoinst; Leap <=15.6 has no newer ffmpeg #}
{%- set worker_packages = worker_packages + ['ffmpeg-4'] %}
{%- else %}
{#- For VP9/AV-1 support in os-autoinst; bump explicitly once newer OS drops ffmpeg-7 #}
{%- set worker_packages = worker_packages + ['ffmpeg-7'] %}
{%- endif %}
{%- set worker_packages = worker_packages + ['qemu'] %}
{%- if grains['osarch'] == 'x86_64' %}
{#- qemu-ovmf-x86_64: for UEFI #}
{%- set worker_packages = worker_packages + ['qemu-x86', 'qemu-ovmf-x86_64'] %}
{%- endif %}
{%- set worker_packages = worker_packages + ['os-autoinst-swtpm'] %}
{#- allow to emulate ppc on x86_64 as well, https://progress.opensuse.org/issues/163451 #}
{%- if grains['osarch'] == 'ppc64le' or grains['osarch'] == 'x86_64' %}
{%- set worker_packages = worker_packages + ['qemu-ppc', 'qemu-ipxe', 'qemu-vgabios'] %}
{%- endif %}
{%- if grains['osarch'] == 'aarch64' %}
{#- qemu-uefi-aarch64: replaces ovmf from linaro #}
{%- set worker_packages = worker_packages + ['qemu-arm', 'qemu-uefi-aarch64'] %}
{%- endif %}
{%- set worker_packages = worker_packages + ['os-autoinst-distri-opensuse-deps'] %}
{%- set worker_package_versions = {'qemu': '>=2.3'} %}
