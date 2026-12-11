#!/bin/bash -ex

# Packages (bash glob patterns) which must never be removed by an unattended
# update. If zypper would remove any of them auto-update fails before changing
# the system so that the conflict can be resolved manually.
protected_packages=(
    openQA
    openQA-worker
    os-autoinst
    os-autoinst-openvswitch
    os-autoinst-distri-opensuse-deps
    qemu
    qemu-x86
    qemu-arm
    qemu-ppc
    'postgresql*-server'
    apache2
    nginx
    salt-minion
    openssh-server
)

zypper_args=(-n --no-refresh --non-interactive-include-reboot-patches patch --replacefiles --auto-agree-with-licenses --download-in-advance)

# Run zypper patch with the given extra arguments after a dry-run confirmed
# that no protected package would be removed
zypper_patch_checked() {
    local ret=0 removed pkg pattern
    local -a blocked=()
    removed=$(zypper --xmlout "${zypper_args[@]}" "$@" --dry-run | sed -n '/<to-remove>/,/<\/to-remove>/s/^<solvable type="package" name="\([^"]*\)".*/\1/p'; exit "${PIPESTATUS[0]}") || ret=$?
    # A failing dry-run (e.g. 4 on conflicts) means the real call would fail
    # the same way, informational exit codes (>= 100) are fine
    if [[ $ret != 0 && $ret -lt 100 ]]; then
        return "$ret"
    fi
    for pkg in $removed; do
        for pattern in "${protected_packages[@]}"; do
            # shellcheck disable=SC2053
            if [[ $pkg == $pattern ]]; then
                blocked+=("$pkg")
                break
            fi
        done
    done
    if [[ ${#blocked[@]} -gt 0 ]]; then
        echo "ERROR: zypper patch${*:+ $*} would remove protected packages: ${blocked[*]} - not applying patches, resolve manually" >&2
        exit 1
    fi
    zypper "${zypper_args[@]}" "$@"
}

zypper_patch() {
    local ret=0
    zypper_patch_checked || ret=$?
    # In case of conflicting patches try to force a resolution which could be
    # dangerous if non-official repositories are not available but here we
    # "only" call it on official patches
    # See https://progress.opensuse.org/issues/166313
    if [[ $ret == 4 ]]; then
        set +e
        zypper_patch_checked --force-resolution
        ret=$?
        set -e
    fi
    # Forgive Zypper informational exit codes (>= 100):
    # - 102: ZYPPER_EXIT_INF_REBOOT_NEEDED (a system reboot is suggested)
    # - 103: ZYPPER_EXIT_INF_RESTART_NEEDED (zypp itself updated; next loop iteration will continue updates)
    # - 107: ZYPPER_EXIT_INF_RPM_SCRIPT_FAILED (post-install scriptlet failed but packages are unpacked/installed)
    [[ $ret == 102 || $ret == 103 || $ret == 107 ]] && ret=0
    return $ret
}

# Repositories are usually mid-publish (OBS/devel:openQA) rather than dead, so
# give the refresh a ~42 min window to settle. A skipped repo (106) leaves the
# solver pool incomplete, so patching must not run and the unit keeps failing.
retry -r 8 -s 10 -e zypper -n --gpg-auto-import-keys ref
for i in {1..2} ; do
    # 1st patch call will update zypp, 2nd will update the system
    if ! zypper_patch ; then
        # update patch locks
        echo "zypper patch failed - trying again with updated patch locks"
        # remove old patch locks
        zypper ll | grep 'AUTO-UPDATE CONFLICTING PATCH' | awk '{print $3}' | while read lock ; do
            zypper rl "$lock"
        done

        # regenerate patch locks for current package locks
        zypper ll | grep '|\spackage\s|' | awk '{print $3}' | while read pkg ; do
            echo "Checking for conflicting patches for $pkg"
            zypper --no-refresh se --conflicts-pkg "$pkg" | grep -P '^!\s.*?\|' | awk '{print $3}' | while read patch ; do
                zypper al -tpatch -m "AUTO-UPDATE CONFLICTING PATCH: patch would conflict with $pkg" "$patch"
            done
        done

        zypper_patch
    fi
done

needs-restarting --reboothint >/dev/null || (command -v rebootmgrctl >/dev/null && rebootmgrctl reboot ||:)
