"""aidlc-edition: a host notice steered into a KAS turn is kept as a notification.

KAS (measured on 2.37.1) ignores ``_session/steer``'s ``origin`` and stores a steer
as the person's message (a ``steer-<id>`` row framed "New message from user")
unless its text starts with ``[notification/<severity>]``. A workspace hook that
reads the chat record (AWS AI-DLC's Kiro adapter) then records Crew's own notice
as a human turn.
"""

import re

from kiro_crew.agent_sdk.steer_origin import (
    KAS_NOTIFICATION_PREFIX,
    STEER_ORIGIN_AUTOMATION,
    STEER_ORIGIN_USER,
    steer_params,
)
from kiro_crew.dashboard.steer_settle import settle_consumed_steers

#: KAS's own test for a notification steer (``yOe`` in its acp-server bundle).
KAS_NOTIFICATION_RE = re.compile(r"^\s*\[notification\/(info|success|warning|error)\]")
WRAPPED = "<user_message>\nThe tool call was blocked.\n</user_message>"


def test_a_host_notice_on_kas_is_sent_as_a_notification():
    params = steer_params("sess", WRAPPED, STEER_ORIGIN_AUTOMATION, "kas")
    assert KAS_NOTIFICATION_RE.match(params["message"])
    assert params["message"].endswith(WRAPPED)
    assert params["origin"] == STEER_ORIGIN_AUTOMATION


def test_a_persons_steer_on_kas_is_unchanged():
    params = steer_params("sess", WRAPPED, STEER_ORIGIN_USER, "kas")
    assert params == {"sessionId": "sess", "message": WRAPPED}


def test_other_backends_are_unchanged():
    for backend in ("kiro", "", "codex"):
        params = steer_params("sess", WRAPPED, STEER_ORIGIN_AUTOMATION, backend)
        assert params["message"] == WRAPPED


def test_the_prefix_is_added_once():
    params = steer_params("sess", KAS_NOTIFICATION_PREFIX + WRAPPED, STEER_ORIGIN_AUTOMATION, "kas")
    assert params["message"].count(KAS_NOTIFICATION_PREFIX.strip()) == 1


def test_the_kas_echo_still_settles_the_notice():
    params = steer_params("sess", WRAPPED, STEER_ORIGIN_AUTOMATION, "kas")
    # KAS echoes the stored content verbatim; the wrapped block inside still settles it.
    assert settle_consumed_steers(["The tool call was blocked."], params["message"]) == []
