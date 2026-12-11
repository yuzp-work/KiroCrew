"""The ``tool_input`` a call's PostToolUse hooks get, kept from its earlier frames.

kiro-cli hands a ``postToolUse`` hook the call's ``tool_input`` beside its
``tool_response``; a hook that records which file a write touched (AWS AI-DLC's
Kiro CLI ``audit-and-sensors``) reads the path from it. The result frame carries
no arguments, so the turn keeps the input its ``tool_call`` frame or permission
request carried, built exactly as the PreToolUse payload is
(:func:`kiro_crew.hooks.hook_tool_input`, so a PostToolUse hook never sees more
than the approval card shows), and pops it when the result fires the hooks.
"""

from __future__ import annotations

import json
from typing import Any

from kiro_crew.hooks import hook_tool_input


def note_pending_tool_input(turn: Any, event: Any, *, initial: bool) -> None:
    """Keep *event*'s ``tool_input`` for its call's PostToolUse hooks.

    *initial* is the call's ``tool_call`` frame: it replaces whatever a reused id
    kept, and an input it cannot build leaves none. A later permission request
    only replaces it with an input it can build, since it may carry the
    structured params the first frame lacked, and never erases one.
    """
    call_id = getattr(event, "tool_call_id", None)
    pending = getattr(turn, "_pending_tool_inputs", None)
    if not call_id or pending is None:
        return
    raw = getattr(event, "raw_tool_params", None)
    display = getattr(event, "tool_input", None)
    if not isinstance(raw, dict) and not _is_json_object(display):
        # An edit's display text is the card's diff, not its params: nothing to
        # keep, and no warning from hook_tool_input for a frame that never had any.
        display = None
    tool_input = hook_tool_input(raw, display) if isinstance(raw, dict) or display else None
    if tool_input is not None:
        pending[call_id] = tool_input
    elif initial:
        pending.pop(call_id, None)


def _is_json_object(text: object) -> bool:
    if not isinstance(text, str) or not text.lstrip().startswith("{"):
        return False
    try:
        return isinstance(json.loads(text), dict)
    except ValueError:
        return False


def pop_pending_tool_input(turn: Any, call_id: str | None) -> dict[str, Any] | None:
    """The kept ``tool_input`` for *call_id*, removed, or ``None``."""
    pending = getattr(turn, "_pending_tool_inputs", None)
    if not call_id or pending is None:
        return None
    return pending.pop(call_id, None)
