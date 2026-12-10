/etc/zypp/zypp.conf:
  ini.options_present:
    - sections:
        main:
          # We keep proper priorities on our repositories so we can rely on sensible,
          # automatic choices for vendor changes
          solver.dupAllowVendorChange: true

          # We have fast enough network - so no need to sactifice CPU
          download.use_deltarpm: false

# Packages libzypp must keep installed on every solver run.
{%- from 'openqa/worker_packages.sls' import worker_packages with context %}
{%- set roles = grains.get('roles', []) %}
{%- if roles is string %}{% set roles = [roles] %}{% endif %}
/etc/zypp/systemCheck.d/50-salt-states-openqa.check:
  file.managed:
    - makedirs: True
    - contents: |
        # Managed by salt (etc/zypper)
        requires:salt-minion
        requires:zypper
        requires:openssh-server
        {%- if 'worker' in roles %}
        {%- for pkg in worker_packages %}
        requires:{{ pkg }}
        {%- endfor %}
        {%- endif %}
