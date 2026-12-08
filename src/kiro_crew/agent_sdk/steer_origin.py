"""Who wrote a mid-turn steer, and how kiro's ``_session/steer`` is told.

KAS frames a ``_session/steer`` text as "[LIVE STEERING - New message from user]"
unless the request names another ``origin``. A steer the session's person or a
peer wrote is ``STEER_ORIGIN_USER``; Crew's own automation, such as a work-ledger
wake, is ``STEER_ORIGIN_AUTOMATION``, which KAS frames as from the host
application. A KAS without the field ignores it, and every other steer transport
ignores the origin.
"""

from __future__ import annotations

STEER_ORIGIN_USER = "user"
STEER_ORIGIN_AUTOMATION = "automation"


#: The prefix a KAS ``_session/steer`` message carries to be kept as a notification
#: rather than as the person's message. KAS (measured on 2.37.1) ignores the
#: ``origin`` field and classifies a steer by its text: one that starts with
#: ``[notification/<severity>]`` gets a ``notify-<id>`` row and the "[WORKFLOW
#: NOTIFICATION]" frame; anything else gets a ``steer-<id>`` row framed as "New
#: message from user". A workspace hook that reads the chat record (AWS AI-DLC's
#: Kiro adapter) takes every ``steer-<id>`` row as a message the person typed, so a
#: host notice sent without the prefix was recorded as the person's turn.
KAS_NOTIFICATION_PREFIX = "[notification/warning] "


def steer_params(
    session_id: str, wrapped: str, origin: str, backend: str = ""
) -> dict[str, str]:
    """The params of a kiro ``_session/steer`` for *wrapped* text written by *origin*.

    A user's steer keeps the params it always had; any other origin is named.
    On KAS (*backend* ``"kas"``) a non-user steer is also prefixed with
    :data:`KAS_NOTIFICATION_PREFIX`, the one signal that KAS version reads, so it
    is never stored or framed as the person's message.
    """
    message = wrapped
    if origin != STEER_ORIGIN_USER and backend == "kas" and not wrapped.startswith(
        KAS_NOTIFICATION_PREFIX
    ):
        message = KAS_NOTIFICATION_PREFIX + wrapped
    params = {"sessionId": session_id, "message": message}
    if origin != STEER_ORIGIN_USER:
        params["origin"] = origin
    return params
