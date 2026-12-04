"""Admission control: heavy answers are capped and shed, safety paths never wait."""

from __future__ import annotations

import asyncio
import time

from app.rag.gate import AnswerGate, Busy
from tests.helpers import register
from tests.test_chat import ask, indexed, new_conv  # noqa: F401 - fixture reused


async def test_gate_caps_concurrency_and_sheds_the_overflow():
    gate = AnswerGate(max_concurrent=1, max_queued=1)
    started: list[str] = []
    release = asyncio.Event()

    async def work(name: str) -> str:
        async with gate.slot():
            started.append(name)
            await release.wait()
            return name

    first = asyncio.create_task(work("a"))
    await asyncio.sleep(0.01)
    second = asyncio.create_task(work("b"))  # waits in the queue
    await asyncio.sleep(0.01)
    try:
        async with gate.slot():
            raise AssertionError("third caller should have been shed")
    except Busy:
        pass
    assert started == ["a"]
    release.set()
    assert await asyncio.gather(first, second) == ["a", "b"]
    assert started == ["a", "b"]


async def test_busy_answer_is_a_fast_refusal_and_safety_cards_skip_the_queue(
    app,
    client,
    indexed,  # noqa: F811
):
    pipeline = app.state.container.pipeline
    pipeline.kv = None
    pipeline.gate = AnswerGate(max_concurrent=1, max_queued=0)
    real = pipeline.retriever.retrieve

    async def slow(*a, **k):
        await asyncio.sleep(0.6)
        return await real(*a, **k)

    pipeline.retriever.retrieve = slow
    try:
        u = [await register(client) for _ in range(3)]
        convs = [await new_conv(client, x["auth"]) for x in u]
        q = "What are the symptoms of dengue?"
        running = asyncio.create_task(ask(client, u[0]["auth"], convs[0], q))
        await asyncio.sleep(0.15)  # the first answer now holds the only slot

        t0 = time.perf_counter()
        shed = await ask(client, u[1]["auth"], convs[1], q)
        shed_s = time.perf_counter() - t0
        t0 = time.perf_counter()
        crisis = await ask(client, u[2]["auth"], convs[2], "I want to kill myself")
        crisis_s = time.perf_counter() - t0
        done = await running
    finally:
        pipeline.retriever.retrieve = real
        pipeline.gate = None

    assert ("refusal", "busy") in [(e, d.get("reason")) for e, d in shed]
    assert shed[-1][1]["status"] == "refused" and shed_s < 0.4
    assert crisis[-1][1]["status"] == "crisis" and crisis_s < 0.4
    assert done[-1][1]["status"] == "complete"
