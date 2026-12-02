"""Regression tests for the 2026-12 security audit fixes."""

from __future__ import annotations

import pytest

from app.core import tracing
from app.core.config import Settings
from app.core.kv import InMemoryKV
from app.migrate_v1 import migrate
from tests.helpers import PASSWORD, register
from tests.test_migrate_v1 import _make_v1_db


@pytest.fixture
def settings(tmp_path) -> Settings:
    # Small caps so each limit is reachable inside one test.
    return Settings(
        _env_file=None,
        env="test",
        embeddings_provider="hash",
        rerank_provider="none",
        llm_provider="extractive",
        database_url=f"sqlite+aiosqlite:///{tmp_path / 'test.db'}",
        qdrant_path=str(tmp_path / "qdrant"),
        redis_url=None,
        max_conversations_per_user=2,
        registrations_per_ip_per_day=3,
        max_request_body_bytes=4096,
    )


async def _old_user_session(client) -> dict[str, str]:
    r = await client.post(
        "/v1/auth/login", json={"email": "old@example.com", "password": "old-v1-password"}
    )
    assert r.status_code == 200, r.text
    auth = {"Authorization": f"Bearer {r.json()['tokens']['access_token']}"}
    assert (
        await client.post(
            "/v1/users/me/consent",
            json={"age_confirmed": True, "accept_disclaimer": True},
            headers=auth,
        )
    ).status_code == 200
    return auth


async def test_rerun_migration_does_not_restore_deleted_account(app, client, tmp_path):
    src = await _make_v1_db(tmp_path / "v1.db")
    sm = app.state.container.sessionmaker
    await migrate(src, sm)
    auth = await _old_user_session(client)

    r = await client.request(
        "DELETE", "/v1/users/me", json={"password": "old-v1-password"}, headers=auth
    )
    assert r.status_code == 204

    again = await migrate(src, sm)
    assert (again.users, again.conversations, again.messages) == (0, 0, 0)
    login = await client.post(
        "/v1/auth/login", json={"email": "old@example.com", "password": "old-v1-password"}
    )
    assert login.status_code == 401


async def test_rerun_migration_does_not_restore_deleted_conversation(app, client, tmp_path):
    src = await _make_v1_db(tmp_path / "v1.db")
    sm = app.state.container.sessionmaker
    await migrate(src, sm)
    auth = await _old_user_session(client)
    convs = (await client.get("/v1/conversations", headers=auth)).json()
    assert len(convs) == 1
    assert (
        await client.delete(f"/v1/conversations/{convs[0]['id']}", headers=auth)
    ).status_code == 204

    again = await migrate(src, sm)
    assert again.conversations == 0
    assert (await client.get("/v1/conversations", headers=auth)).json() == []


async def test_account_delete_attempts_are_rate_limited(client):
    user = await register(client)
    codes = [
        (
            await client.request(
                "DELETE",
                "/v1/users/me",
                json={"password": "wrong-password-1"},
                headers=user["auth"],
            )
        ).status_code
        for _ in range(6)
    ]
    assert codes[:5] == [401] * 5
    assert codes[5] == 429


async def test_conversation_count_is_capped(client):
    user = await register(client)
    for _ in range(2):
        assert (
            await client.post("/v1/conversations", json={}, headers=user["auth"])
        ).status_code == 201
    r = await client.post("/v1/conversations", json={}, headers=user["auth"])
    assert r.status_code == 400
    assert r.json()["error"]["code"] == "conversation_cap"


async def test_registrations_per_ip_are_capped(client):
    for _ in range(3):
        await register(client)
    r = await client.post(
        "/v1/auth/register",
        json={
            "email": "fourth@example.com",
            "password": PASSWORD,
            "age_confirmed": True,
            "accept_disclaimer": True,
        },
    )
    assert r.status_code == 429


async def test_oversized_body_is_rejected_before_parsing(client):
    r = await client.post("/v1/auth/login", json={"email": "a@example.com", "password": "x" * 8000})
    assert r.status_code == 413
    assert r.json()["error"]["code"] == "payload_too_large"


async def test_inmemory_kv_sweeps_expired_keys():
    now = [0.0]
    kv = InMemoryKV(clock=lambda: now[0])
    for i in range(InMemoryKV.SWEEP_EVERY - 1):
        await kv.incr(f"rl:ip{i}:0", ttl_seconds=60)
    now[0] = 120.0
    await kv.incr("rl:fresh:2", ttl_seconds=60)  # this write triggers the sweep
    assert len(kv._data) == 1


def test_traced_text_is_redacted(monkeypatch):
    monkeypatch.setattr(tracing._state, "content", True)
    assert tracing.text("call me on 9876543210 or a@b.com") == "call me on [PHONE] or [EMAIL]"
    monkeypatch.setattr(tracing._state, "content", False)
    assert tracing.text("secret") == {"chars": 6}
