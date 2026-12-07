#!/usr/bin/env python

import importlib.util
import sys
from os.path import dirname
from pathlib import Path

import pytest

sys.path.append(dirname(__file__) + "/../_modules")

import maintenance


class Grains:
    def __init__(self):
        self.data = {}

    def setval(self, key, value):
        self.data[key] = value
        return {key: value}

    def delval(self, key, destructive=False):
        self.data.pop(key, None)
        return {}


@pytest.fixture
def minion(tmp_path, monkeypatch):
    grains = Grains()
    monkeypatch.setattr(maintenance, "MAINTENANCE_FILE", str(tmp_path / "maintenance"))
    monkeypatch.setattr(
        maintenance,
        "__salt__",
        {"grains.setval": grains.setval, "grains.delval": grains.delval},
        raising=False,
    )
    monkeypatch.setattr(maintenance, "__grains__", grains.data, raising=False)
    return grains


def marker():
    return Path(maintenance.MAINTENANCE_FILE)


def test_enable_sets_grain_reason_and_marker_file(minion):
    assert maintenance.enable("poo#211083") == {"maintenance": True, "reason": "poo#211083"}
    assert minion.data == {"maintenance": True, "maintenance_reason": "poo#211083"}
    assert marker().exists()


def test_enable_without_reason_sets_only_maintenance_grain(minion):
    maintenance.enable()
    assert minion.data == {"maintenance": True}


def test_enable_without_reason_clears_previous_reason(minion):
    maintenance.enable("poo#211083")
    maintenance.enable()
    assert minion.data == {"maintenance": True}
    assert maintenance.status()["reason"] is None


def test_disable_clears_grain_reason_and_marker_file(minion):
    maintenance.enable("poo#211083")
    assert maintenance.disable() == {"maintenance": False}
    assert minion.data == {}
    assert not marker().exists()


def test_disable_removes_marker_file_left_by_manual_setting(minion):
    marker().touch()
    maintenance.disable()
    assert not marker().exists()


def test_status_reports_maintenance_with_reason(minion):
    maintenance.enable("poo#211083")
    assert maintenance.status() == {
        "maintenance": True,
        "reason": "poo#211083",
        "marker_file": True,
    }


def test_status_reports_no_maintenance_by_default(minion):
    assert maintenance.status() == {"maintenance": False, "reason": None, "marker_file": False}


def load_module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


grains_loader = load_module(Path(__file__).parent.parent / "_grains/maintenance.py", "maintenance_grain")


@pytest.mark.parametrize("value", [True, False, 1, 0, "True", "False", "no", "off", "", "0", None])
def test_truthiness_matches_grains_loader(value):
    assert maintenance._is_truthy(value) == grains_loader._is_truthy(value)


def test_marker_file_matches_grains_loader():
    assert maintenance.MAINTENANCE_FILE == grains_loader.MAINTENANCE_FILE


def test_status_treats_false_string_grain_as_no_maintenance(minion):
    minion.data[maintenance.GRAIN] = "False"
    assert maintenance.status()["maintenance"] is False


def test_status_honours_marker_file_without_grain(minion):
    marker().touch()
    assert maintenance.status()["maintenance"] is True
