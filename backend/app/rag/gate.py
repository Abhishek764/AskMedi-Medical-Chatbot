"""Admission control for the heavy part of an answer (retrieval, rerank, generation).

One worker has a fixed amount of CPU. Without a cap, a burst puts every answer in flight at
once, each one slows down, and requests that need no retrieval at all (crisis and emergency
cards, refusals) queue behind them. The gate runs a few answers at a time, lets a short line
wait, and turns the rest away at once so the client can retry, instead of timing out after a
minute. Deterministic safety paths never enter it.
"""

from __future__ import annotations

import asyncio
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager


class Busy(Exception):
    """Too many answers in flight and the waiting line is full."""


class AnswerGate:
    def __init__(self, max_concurrent: int, max_queued: int) -> None:
        self._sem = asyncio.Semaphore(max_concurrent)
        self._max_queued = max_queued
        self._waiting = 0

    @asynccontextmanager
    async def slot(self) -> AsyncIterator[None]:
        if self._sem.locked() and self._waiting >= self._max_queued:
            raise Busy
        self._waiting += 1
        try:
            await self._sem.acquire()
        finally:
            self._waiting -= 1
        try:
            yield
        finally:
            self._sem.release()
