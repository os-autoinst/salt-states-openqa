"""Take a minion out of production without deleting its salt key."""

import pathlib

MAINTENANCE_FILE = "/etc/salt/maintenance"
GRAIN = "maintenance"
REASON_GRAIN = "maintenance_reason"


def _marker():
    return pathlib.Path(MAINTENANCE_FILE)


def enable(reason=None):
    """Exclude the minion from automated deployment while keeping it in salt."""
    __salt__["grains.setval"](GRAIN, True)
    if reason:
        __salt__["grains.setval"](REASON_GRAIN, reason)
    else:
        __salt__["grains.delval"](REASON_GRAIN, destructive=True)
    _marker().touch()
    return {"maintenance": True, "reason": reason}


def disable():
    """Return the minion to production, clearing grain, reason and marker file."""
    for grain in (GRAIN, REASON_GRAIN):
        __salt__["grains.delval"](grain, destructive=True)
    _marker().unlink(missing_ok=True)
    return {"maintenance": False}


def _is_truthy(val):
    """Same rule as _grains/maintenance.py, which cannot be imported here.

    Execution modules and grains loaders are synced and loaded from separate
    trees, so the predicate is duplicated to keep both views of the grain equal.
    """
    if isinstance(val, str):
        return val.strip().lower() not in ("false", "0", "no", "off", "")
    return bool(val)


def status():
    """Report whether the minion is in maintenance, why and which mechanism holds it."""
    return {
        "maintenance": _is_truthy(__grains__.get(GRAIN)) or _marker().exists(),
        "reason": __grains__.get(REASON_GRAIN),
        "marker_file": _marker().exists(),
    }
