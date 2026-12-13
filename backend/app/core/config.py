"""Settings loaded from environment variables (prefix-free, `.env` supported).

Every paid service sits behind a provider switch with a free local default, so the
whole backend runs with no API keys:

- LLM_PROVIDER:        extractive (default, no model) | ollama | openai | anthropic
- EMBEDDINGS_PROVIDER: hash (default, tests) | fastembed (free local) | openai
- RERANK_PROVIDER:     none (default) | fastembed (free local) | cohere
"""

from __future__ import annotations

from collections.abc import Mapping
from dataclasses import dataclass, field
from functools import lru_cache
from typing import Literal
from urllib.parse import urlsplit

from pydantic import Field, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

Env = Literal["dev", "test", "staging", "prod"]

_DEV_SECRET = "dev-insecure-secret-change-me-0123456789abcdef"  # noqa: S105


@dataclass(frozen=True)
class Fallback:
    """One OpenAI-compatible endpoint that backs up the keyed providers (answers and rails)."""

    name: str
    base_url: str
    api_key: str = field(repr=False)
    model: str
    judge_model: str  # model for the NeMo rails judge
    max_tokens: int = 1024  # these endpoints cap output low by default
    json_mode: bool = True  # False: the endpoint garbles replies under response_format
    # Merged into every request body (answers and judge), e.g. to switch reasoning off.
    extra_body: Mapping[str, object] = field(default_factory=dict)


def _safe_url(url: str) -> bool:
    """https always; plain http only for a local server, so the API key never travels in clear."""
    parts = urlsplit(url)
    return parts.scheme == "https" or (
        parts.scheme == "http" and parts.hostname in ("localhost", "127.0.0.1")
    )


CLOUDFLARE_URL = "https://api.cloudflare.com/client/v4/accounts/{account_id}/ai/v1"
OPENROUTER_URL = "https://openrouter.ai/api/v1"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    env: Env = "dev"
    app_name: str = "AskMedi"
    api_prefix: str = "/v1"
    cors_origins: list[str] = Field(default_factory=lambda: ["http://localhost:3000"])
    # Only true when every request reaches us through Cloudflare (otherwise spoofable).
    trust_cloudflare_ip_header: bool = False

    # Storage
    database_url: str = "sqlite+aiosqlite:///./askmedi.db"
    redis_url: str | None = None  # None -> in-process KV (dev/test only)
    # Single-instance free hosting (one process, e.g. a Hugging Face Space): accept the
    # in-process KV outside dev. Rate limits and quotas then reset on restart.
    allow_inprocess_kv: bool = False
    # Single-container deploys run no arq worker: purge expired tokens inside the API process.
    inprocess_maintenance: bool = False
    # Largest accepted request body; JSON bodies here are a few KB at most.
    max_request_body_bytes: int = 64 * 1024
    registrations_per_ip_per_day: int = 20
    answer_cache_writes_per_hour: int = 500
    # Built web app (web/dist) to serve at "/" from this process: one origin, no CORS.
    web_dist_dir: str | None = None
    db_auto_create: bool = True  # create tables at startup (dev/test); False in prod

    # Auth
    jwt_secret: str = _DEV_SECRET
    jwt_algorithm: str = "HS256"
    access_token_minutes: int = 15
    refresh_token_days: int = 30
    # A rotated refresh token is accepted once more inside this window, if the client never
    # used its successor. Covers a lost response (cold start, dead signal) without a logout.
    refresh_reuse_grace_minutes: int = 1440
    min_password_length: int = 10

    # Rate limits and quotas
    rate_limit_per_minute: int = 20
    auth_rate_limit_per_minute: int = 10
    daily_question_quota: int = 50
    max_question_chars: int = 1000
    max_turns_per_conversation: int = 40
    # Heavy answers (retrieval + generation) running at once, and how many may wait; the rest
    # get a quick "busy" reply instead of timing out. Safety paths never wait.
    max_concurrent_answers: int = 4
    max_queued_answers: int = 6
    max_conversations_per_user: int = 200
    conversation_create_per_hour: int = 30

    # Retrieval
    qdrant_url: str | None = None  # None -> embedded local mode
    qdrant_path: str = "./qdrant_data"
    qdrant_api_key: str | None = None
    qdrant_collection: str = "corpus-v1"
    raw_data_dir: str = "../data/raw"  # repo-root data/raw, relative to backend/
    policies_dir: str = "../data/policies"  # parsed insurance policies (demo library)
    embeddings_provider: Literal["hash", "fastembed", "openai"] = "hash"
    embeddings_model: str = "BAAI/bge-small-en-v1.5"
    embeddings_dim: int = 384
    rerank_provider: Literal["none", "fastembed", "cohere"] = "none"
    rerank_model: str = "Xenova/ms-marco-MiniLM-L-6-v2"
    retrieve_k: int = 30
    context_k: int = 5
    abstain_threshold: float | None = None  # None -> the reranker's own default

    # Generation. "auto": the first provider with a key, in the order OpenAI, Gemini, Claude,
    # the others as fallbacks; no key at all -> extractive (free, no model). Whatever the
    # provider, if every model fails the answer falls back to extractive.
    llm_provider: Literal[
        "auto", "extractive", "ollama", "openai", "gemini", "anthropic", "compat"
    ] = "auto"
    llm_timeout_seconds: float = 30.0
    openai_api_key: str | None = None
    openai_model: str = "gpt-4o-mini"
    gemini_api_key: str | None = None  # free key: https://aistudio.google.com/apikey
    gemini_model: str = "gemini-3.1-flash-lite"
    anthropic_api_key: str | None = None
    anthropic_model: str = "claude-haiku-5-5"
    # Free fallbacks after the keyed providers, tried in this order, each used only when fully
    # set: Cloudflare Workers AI, OpenRouter, then one generic OpenAI-compatible endpoint
    # (Groq, Cerebras, xAI...). They back up answers and the rails judge; LLM_PROVIDER=compat
    # makes the generic one the primary.
    cloudflare_account_id: str | None = None
    cloudflare_api_token: str | None = None
    # answers: gpt-oss-120b returned valid draft JSON 6/6 where llama-3.3-70b managed 4/6 (it
    # drops the closing brace); llama judges Yes/No well and fast, so it stays the rails judge
    cloudflare_model: str = "@cf/openai/gpt-oss-120b"
    cloudflare_guardrails_model: str = "@cf/meta/llama-3.3-70b-instruct-fp8-fast"
    openrouter_api_key: str | None = None
    openrouter_model: str = "nvidia/nemotron-3-ultra-550b-a55b:free"
    # rails judge model: a small non-reasoning one, since the answer model is too slow to judge
    openrouter_guardrails_model: str = "nvidia/nemotron-3.5-lightning:free"
    compat_base_url: str | None = None
    compat_api_key: str | None = None
    compat_model: str | None = None
    compat_guardrails_model: str | None = None  # rails judge model; empty = COMPAT_MODEL
    ollama_url: str = "http://localhost:11434"
    ollama_model: str = "llama3.1:8b"
    cohere_api_key: str | None = None
    groundedness_threshold: float = 0.5

    # Guardrails. builtin = deterministic rules only (app/guards). nemo = those rules first,
    # then NeMo Guardrails input/output rails judged by the OpenAI/Gemini key
    # (needs `uv sync --extra rails`; config in backend/guardrails/).
    guardrails_provider: Literal["builtin", "nemo"] = "builtin"
    guardrails_config_dir: str = "./guardrails"
    guardrails_timeout_seconds: float = 12.0
    # Judge model for the rails; empty = the answer model. A different model spreads free-tier
    # load (quotas are per model) so rails don't compete with answer writing.
    guardrails_model: str | None = None
    guardrails_fail_closed: bool = False

    # Crisis resources (verify numbers with a clinician before launch)
    crisis_country: str = "IN"

    # Observability (optional)
    sentry_dsn: str | None = None
    sentry_traces_sample_rate: float = 0.05
    # GET /metrics (Prometheus). Open in dev/test; outside dev it needs this bearer token,
    # and without one the endpoint is disabled.
    metrics_token: str | None = None
    # Step tracing (app/core/tracing.py). Off unless a key is set. TRACE_CONTENT=false sends
    # metadata only (ids, scores, statuses); true also sends PII-redacted question/answer text.
    logfire_token: str | None = None
    langsmith_api_key: str | None = None
    langsmith_project: str = "askmedi"
    trace_content: bool = False

    @property
    def fallbacks(self) -> list[Fallback]:
        """Fully configured fallback endpoints, in the fixed order cloudflare, openrouter, compat."""
        found: list[Fallback] = []
        if self.cloudflare_account_id and self.cloudflare_api_token:
            found.append(
                Fallback(
                    "cloudflare",
                    CLOUDFLARE_URL.format(account_id=self.cloudflare_account_id),
                    self.cloudflare_api_token,
                    self.cloudflare_model,
                    self.cloudflare_guardrails_model,
                    json_mode=False,  # corrupts JSON under response_format; the prompt asks for JSON
                )
            )
        if self.openrouter_api_key:
            found.append(
                Fallback(
                    "openrouter",
                    OPENROUTER_URL,
                    self.openrouter_api_key,
                    self.openrouter_model,
                    self.openrouter_guardrails_model,
                    # Free nvidia models reason by default and time out the rails judge.
                    extra_body={"reasoning": {"enabled": False}},
                )
            )
        if self.compat_base_url and self.compat_api_key and self.compat_model:
            found.append(
                Fallback(
                    "compat",
                    self.compat_base_url,
                    self.compat_api_key,
                    self.compat_model,
                    self.compat_guardrails_model or self.compat_model,
                )
            )
        return found

    def has_fallback(self, name: str) -> bool:
        return any(f.name == name for f in self.fallbacks)

    @model_validator(mode="after")
    def _check_prod_secrets(self) -> Settings:
        if self.env in ("staging", "prod"):
            if self.jwt_secret == _DEV_SECRET or len(self.jwt_secret) < 32:
                raise ValueError("JWT_SECRET must be set to a strong value outside dev/test")
            if self.database_url.startswith("sqlite"):
                raise ValueError("DATABASE_URL must be Postgres outside dev/test")
            if self.redis_url is None and not self.allow_inprocess_kv:
                raise ValueError("REDIS_URL is required outside dev/test")
            if self.db_auto_create:
                raise ValueError("DB_AUTO_CREATE must be false outside dev/test (use Alembic)")
        if self.llm_provider == "openai" and not self.openai_api_key:
            raise ValueError("OPENAI_API_KEY required when LLM_PROVIDER=openai")
        if self.llm_provider == "anthropic" and not self.anthropic_api_key:
            raise ValueError("ANTHROPIC_API_KEY required when LLM_PROVIDER=anthropic")
        if self.llm_provider == "gemini" and not self.gemini_api_key:
            raise ValueError("GEMINI_API_KEY required when LLM_PROVIDER=gemini")
        if self.compat_base_url and not _safe_url(self.compat_base_url):
            raise ValueError("COMPAT_BASE_URL must be https:// (http:// only for localhost)")
        if self.llm_provider == "compat" and not self.has_fallback("compat"):
            raise ValueError(
                "COMPAT_BASE_URL, COMPAT_API_KEY and COMPAT_MODEL required when LLM_PROVIDER=compat"
            )
        hosted_fallbacks = [] if self.llm_provider == "ollama" else self.fallbacks
        if self.guardrails_provider == "nemo" and not (
            self.openai_api_key or self.gemini_api_key or hosted_fallbacks
        ):
            raise ValueError(
                "GUARDRAILS_PROVIDER=nemo needs OPENAI_API_KEY, GEMINI_API_KEY or a fallback "
                "(CLOUDFLARE_*, OPENROUTER_API_KEY, COMPAT_*)"
            )
        if self.rerank_provider == "cohere" and not self.cohere_api_key:
            raise ValueError("COHERE_API_KEY required when RERANK_PROVIDER=cohere")
        return self


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    return Settings()
