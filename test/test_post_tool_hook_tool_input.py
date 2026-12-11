"""A dashboard call's PostToolUse hooks get its ``tool_input``, as kiro-cli's do.

The result frame carries no arguments, so the turn keeps the input the call's
``tool_call`` frame or permission request carried (built as the PreToolUse
payload is) and hands it to the PostToolUse fire. AWS AI-DLC's Kiro CLI
``audit-and-sensors`` hook reads the written file's path from it.
"""

from __future__ import annotations

import inspect
from types import SimpleNamespace

from redaction_structured_cases import github_classic

from kiro_crew.dashboard.chat_turn import tool_results
from kiro_crew.dashboard.pending_tool_input import (
    note_pending_tool_input,
    pop_pending_tool_input,
)


def _turn() -> SimpleNamespace:
    return SimpleNamespace(_pending_tool_inputs={})


def _event(call_id="tc-1", raw=None, display=None) -> SimpleNamespace:
    return SimpleNamespace(tool_call_id=call_id, raw_tool_params=raw, tool_input=display)


def test_the_call_frames_params_reach_the_post_hook():
    turn = _turn()
    note_pending_tool_input(
        turn, _event(raw={"path": "/p/intent-statement.md", "text": "x"}), initial=True
    )
    assert pop_pending_tool_input(turn, "tc-1") == {"path": "/p/intent-statement.md", "text": "x"}
    assert pop_pending_tool_input(turn, "tc-1") is None


def test_a_json_display_input_is_kept_when_no_params_came():
    turn = _turn()
    note_pending_tool_input(turn, _event(display='{"command": "ls"}'), initial=True)
    assert pop_pending_tool_input(turn, "tc-1") == {"command": "ls"}


def test_an_edits_diff_display_text_keeps_nothing():
    turn = _turn()
    note_pending_tool_input(turn, _event(display="--- a\n+++ b\n@@ -1 +1 @@\n-x\n+y"), initial=True)
    assert pop_pending_tool_input(turn, "tc-1") is None


def test_a_credential_in_the_params_is_redacted_as_for_pre_tool_use():
    secret = github_classic(seed=47)
    turn = _turn()
    note_pending_tool_input(turn, _event(raw={"command": f"echo {secret}"}), initial=True)
    kept = pop_pending_tool_input(turn, "tc-1")
    assert kept is not None
    assert secret not in kept["command"]


def test_a_permission_request_fills_in_but_never_erases():
    turn = _turn()
    note_pending_tool_input(turn, _event(), initial=True)
    note_pending_tool_input(turn, _event(raw={"path": "/p/a.md"}), initial=False)
    assert turn._pending_tool_inputs["tc-1"] == {"path": "/p/a.md"}
    note_pending_tool_input(turn, _event(), initial=False)
    assert turn._pending_tool_inputs["tc-1"] == {"path": "/p/a.md"}


def test_a_reused_call_id_does_not_keep_an_earlier_calls_input():
    turn = _turn()
    note_pending_tool_input(turn, _event(raw={"path": "/p/old.md"}), initial=True)
    note_pending_tool_input(turn, _event(), initial=True)
    assert pop_pending_tool_input(turn, "tc-1") is None


def test_a_turn_without_the_map_or_a_call_without_an_id_is_left_alone():
    bare = SimpleNamespace()
    note_pending_tool_input(bare, _event(raw={"path": "/p/a.md"}), initial=True)
    assert pop_pending_tool_input(bare, "tc-1") is None
    turn = _turn()
    note_pending_tool_input(turn, _event(call_id="", raw={"path": "/p/a.md"}), initial=True)
    assert turn._pending_tool_inputs == {}


def test_the_result_handler_hands_the_kept_input_to_post_tool_use():
    source = inspect.getsource(tool_results._on_tool_result)
    assert "pop_pending_tool_input(turn, event.tool_call_id)" in source
    assert "tool_input=_post_input" in source
