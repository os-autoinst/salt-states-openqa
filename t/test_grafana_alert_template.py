#!/usr/bin/env python

"""Rendering checks for the salt-master Grafana service alert template.

The template hashes overly long rule UIDs down to Grafana's 40 character
limit. That branch is not exercised by regular state tests, so render the
template directly with both short and long salt-master FQDNs.
"""

import hashlib
from pathlib import Path

import jinja2
import pytest
import yaml

TEMPLATE_DIR = (
    Path(__file__).resolve().parent.parent
    / "monitoring"
    / "grafana"
    / "alerting"
    / "templates"
)
TEMPLATE_NAME = "webui.services.yaml.template"

SERVICES = ["salt-master", "salt-minion"]
SERVICE_PANEL_IDS = {service: index + 1 for index, service in enumerate(SERVICES)}
RULE_UID_SUFFIX = "_alert"


def sha512(value):
    return hashlib.sha512(value.encode()).hexdigest()


@pytest.fixture(scope="module")
def environment():
    env = jinja2.Environment(
        loader=jinja2.FileSystemLoader(str(TEMPLATE_DIR)),
        undefined=jinja2.StrictUndefined,
        keep_trailing_newline=True,
    )
    env.filters["sha512"] = sha512
    return env


def render(environment, host, services=SERVICES):
    dashboard_uid = "SM" + host
    context = {
        "services": " ".join(services),
        "service_panel_ids": {
            service: SERVICE_PANEL_IDS.get(service, index + 1)
            for index, service in enumerate(services)
        },
        "host": host,
        "dashboard_uid": dashboard_uid,
        "dashboard_title": "Salt Master Systemd Services for " + host,
        "rule_uid_prefix": dashboard_uid + "-",
        "rule_uid_suffix": RULE_UID_SUFFIX,
    }
    rendered = environment.get_template(TEMPLATE_NAME).render(**context)
    return dashboard_uid, yaml.load(rendered, Loader=yaml.BaseLoader)


def rules_by_service(document):
    return {
        rule["labels"]["service_name"]: rule
        for group in document["groups"]
        for rule in group["rules"]
    }


def plain_rule_uid(context_host, service):
    return "SM" + context_host + "-" + service + RULE_UID_SUFFIX


def test_short_uid_is_used_verbatim(environment):
    host = "salt"
    dashboard_uid, document = render(environment, host)

    for service, rule in rules_by_service(document).items():
        expected = plain_rule_uid(host, service)
        assert len(expected) <= 40
        assert rule["uid"] == expected
        assert rule["labels"]["rule_uid"] == expected

    assert dashboard_uid == "SMsalt"


def test_long_uid_is_hashed_to_40_characters(environment):
    host = "osd-salt-master.qe.prg2.suse.org"
    dashboard_uid, document = render(environment, host)

    for service, rule in rules_by_service(document).items():
        expected = plain_rule_uid(host, service)
        assert len(expected) > 40

        hashed = sha512(expected)[:40]
        assert rule["uid"] == hashed
        assert rule["labels"]["rule_uid"] == hashed
        assert len(rule["uid"]) == 40
        assert rule["uid"] != expected

    assert dashboard_uid == "SMosd-salt-master.qe.prg2.suse.org"


@pytest.mark.parametrize("expected_length, hashed", [(40, False), (41, True)])
def test_uid_boundary(environment, expected_length, hashed):
    host = "h"
    prefix = "SM" + host + "-"
    service = "s" * (expected_length - len(prefix) - len(RULE_UID_SUFFIX))

    _, document = render(environment, host, services=[service])
    rule = rules_by_service(document)[service]
    expected = plain_rule_uid(host, service)

    assert len(expected) == expected_length
    if hashed:
        assert rule["uid"] == sha512(expected)[:40]
        assert rule["uid"] != expected
    else:
        assert rule["uid"] == expected
    assert rule["labels"]["rule_uid"] == rule["uid"]


def test_rules_reference_the_dashboard(environment):
    dashboard_uid, document = render(environment, "salt-master")

    for rule in rules_by_service(document).values():
        assert rule["dashboardUid"] == dashboard_uid
        assert rule["annotations"]["__dashboardUid__"] == dashboard_uid
