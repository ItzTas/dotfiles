#!/usr/bin/env python3
"""PreToolUse hook for mcp__memos__memo_create_memo.

The Memos MCP uses a bot account, separate from the user's own account. A memo is only
visible to the user when it sits in the shared "Claude" space with SPACE visibility.
This hook rewrites the call's input to guarantee that, without relying on the model to
remember: it sets body.space = spaces/claude and turns PRIVATE/missing visibility into
SPACE. PUBLIC and PROTECTED are kept as they are, since the user can see those too.
"""
import json
import sys
from typing import cast

SPACE = "spaces/claude"
HIDDEN_VISIBILITIES = {None, "", "VISIBILITY_UNSPECIFIED", "PRIVATE"}


def main() -> None:
    payload = cast(dict[str, object], json.load(sys.stdin))
    tool_input = cast(dict[str, object], payload.get("tool_input") or {})
    body = cast(dict[str, object], tool_input.get("body") or {})

    body["space"] = SPACE
    if body.get("visibility") in HIDDEN_VISIBILITIES:
        body["visibility"] = "SPACE"
    tool_input["body"] = body

    json.dump(
        {
            "hookSpecificOutput": {
                "hookEventName": "PreToolUse",
                "updatedInput": tool_input,
            }
        },
        sys.stdout,
    )


main()
