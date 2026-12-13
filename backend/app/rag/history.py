"""Conversation history for the pipeline: the last few answered exchanges as typed turns.

Only exchanges the assistant actually answered are kept. A refusal, crisis card, emergency
card, or medicine-check step is dropped together with the question that caused it, so a
refused request never becomes the "topic" of a later "tell me more", and boilerplate is never
shown to the model as if it were an answer.
"""

from __future__ import annotations

import re
from collections.abc import Iterable
from typing import Protocol

from app.guards.pii import redact
from app.rag.types import Turn

MAX_EXCHANGES = 3
_MARKS = re.compile(r"\s*\[\d+\]")


class StoredMessage(Protocol):
    role: str
    content: str
    status: object
    model: object


def recent_turns(messages: Iterable[StoredMessage]) -> list[Turn]:
    """Pair each user message with the assistant message after it; keep the answered pairs."""
    turns: list[Turn] = []
    pending: StoredMessage | None = None
    for m in messages:
        if m.role == "user":
            pending = m
        elif m.role == "assistant" and pending is not None:
            answered = str(m.status) == "complete" and m.model != "medicine-check"
            if answered and pending.content and m.content:
                turns.append(Turn("user", redact(pending.content).text))
                turns.append(Turn("assistant", redact(_MARKS.sub("", m.content)).text.strip()))
            pending = None
    return turns[-2 * MAX_EXCHANGES :]
