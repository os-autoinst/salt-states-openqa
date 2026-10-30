from pathlib import Path
from typing import Any

MAINTENANCE_FILE = "/etc/salt/maintenance"


def _is_truthy(val: Any) -> bool:
    if isinstance(val, str):
        return val.strip().lower() not in ("false", "0", "no", "off", "")
    return bool(val)


def maintenance(maintenance_file: str = MAINTENANCE_FILE) -> dict[str, bool]:
    """Return maintenance grain if marker file exists or grain was preconfigured."""
    if Path(maintenance_file).exists():
        return {"maintenance": True}

    try:
        if _is_truthy(__grains__.get("maintenance")):  # type: ignore[name-defined]
            return {"maintenance": True}
    except NameError:
        pass

    return {}
