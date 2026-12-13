"""NeMo Guardrails: an LLM-judged second layer on top of the deterministic guards.

Enabled with GUARDRAILS_PROVIDER=nemo (needs `uv sync --extra rails` and an OpenAI or Gemini
key or a fallback). Rails and prompts live in backend/guardrails/ (config.yml, prompts.yml):

- input rail  ("self check input"):  runs after app/guards allowed a message, before retrieval.
- output rail ("self check output"): runs on the verified answer, before the user sees it.

The deterministic guards always run first, so crisis and emergency handling never depend on
an LLM. The judge is the first of OpenAI, Gemini, Cloudflare, OpenRouter and COMPAT_* that has a key,
and the others back it up: a quota error on one retries on the next. If every judge fails or
the call exceeds GUARDRAILS_TIMEOUT_SECONDS the message passes (fail open, counted in
askmedi_rail_checks_total{outcome="error"} and logged at WARNING) unless
GUARDRAILS_FAIL_CLOSED=true.
"""

from __future__ import annotations

import asyncio
import logging
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from app.core.config import Settings
from app.core.metrics import RAIL_CHECKS

logger = logging.getLogger("askmedi.rails")
GEMINI_OPENAI_URL = "https://generativelanguage.googleapis.com/v1beta/openai/"
MIN_JUDGE_TIMEOUT = 3.0


@dataclass(frozen=True)
class RailVerdict:
    blocked: bool
    rail: str | None = None
    error: str | None = None


class Rails:
    """Interface the pipeline uses; NemoRails is the real one, tests use fakes."""

    async def check_input(self, text: str) -> RailVerdict:  # pragma: no cover - interface
        raise NotImplementedError

    async def check_output(self, question: str, answer: str) -> RailVerdict:  # pragma: no cover
        raise NotImplementedError


def _warn_on_error(model: str) -> Any:
    """Callback that logs a judge's failure (model and error type only, no content)."""
    from langchain_core.callbacks import BaseCallbackHandler

    class Warn(BaseCallbackHandler):
        def on_llm_error(self, error: BaseException, **kwargs: Any) -> None:
            logger.warning(
                "NeMo rails judge %s failed (%s); trying the next", model, type(error).__name__
            )

    return Warn()


def _judges(settings: Settings) -> list[Any]:
    """Judge models in order: OpenAI, Gemini, then the fallbacks (Cloudflare, OpenRouter, COMPAT_*).

    GUARDRAILS_MODEL names a model of the first judge only; a fallback judge on another vendor
    would reject it, so it uses its own model (COMPAT_GUARDRAILS_MODEL for compat).
    """
    from langchain_openai import ChatOpenAI

    # No SDK retry: it would honour a 429's Retry-After (up to 60s) and eat the whole rail
    # budget before the next judge is tried. Each judge gets an equal share of that budget.
    # Ollama is local on purpose: never send its rail text to a hosted fallback.
    fallbacks = [] if settings.llm_provider == "ollama" else settings.fallbacks
    count = bool(settings.openai_api_key) + bool(settings.gemini_api_key) + len(fallbacks)
    per_judge = max(MIN_JUDGE_TIMEOUT, settings.guardrails_timeout_seconds / max(count, 1))
    common: dict[str, Any] = {"temperature": 0, "max_retries": 0, "timeout": per_judge}

    def judge(model: str, **kwargs: Any) -> Any:
        return ChatOpenAI(model=model, callbacks=[_warn_on_error(model)], **common, **kwargs)

    judges: list[Any] = []
    if settings.openai_api_key:
        model = settings.guardrails_model or settings.openai_model
        judges.append(judge(model, api_key=settings.openai_api_key))
    if settings.gemini_api_key:
        override = settings.guardrails_model if not judges else None
        judges.append(
            judge(
                override or settings.gemini_model,
                base_url=GEMINI_OPENAI_URL,
                api_key=settings.gemini_api_key,
            )
        )
    for f in fallbacks:
        judges.append(
            judge(
                f.judge_model,
                base_url=f.base_url,
                api_key=f.api_key,
                extra_body=dict(f.extra_body) or None,
            )
        )
    return judges


def _with_fallbacks(judges: list[Any]) -> Any:
    """First judge, retried on the next ones when it errors (a 429 must not fail the rail open)."""
    if not judges:
        raise ValueError(
            "GUARDRAILS_PROVIDER=nemo needs OPENAI_API_KEY, GEMINI_API_KEY or a fallback "
            "(CLOUDFLARE_*, OPENROUTER_API_KEY, COMPAT_*)"
        )
    first, *rest = judges
    return first.with_fallbacks(rest) if rest else first


def _judge_llm(settings: Settings) -> Any:
    return _with_fallbacks(_judges(settings))


class NemoRails(Rails):
    def __init__(self, settings: Settings) -> None:
        from nemoguardrails import LLMRails, RailsConfig

        config_dir = Path(settings.guardrails_config_dir)
        self._rails = LLMRails(RailsConfig.from_path(str(config_dir)), llm=_judge_llm(settings))
        self._timeout = settings.guardrails_timeout_seconds
        self._fail_closed = settings.guardrails_fail_closed

    async def _check(self, kind: str, messages: list[dict[str, str]]) -> RailVerdict:
        from nemoguardrails.rails.llm.options import RailStatus, RailType

        rail_type = RailType.INPUT if kind == "input" else RailType.OUTPUT
        try:
            res = await asyncio.wait_for(
                self._rails.check_async(messages, rail_types=[rail_type]), self._timeout
            )
        except Exception as exc:  # noqa: BLE001 - timeouts and provider errors alike
            RAIL_CHECKS.labels(kind, "error").inc()
            cause = f" (caused by {type(exc.__cause__).__name__})" if exc.__cause__ else ""
            logger.warning("NeMo %s rail failed: %s%s", kind, type(exc).__name__, cause)
            return RailVerdict(self._fail_closed, None, type(exc).__name__)
        blocked = res.status == RailStatus.BLOCKED
        RAIL_CHECKS.labels(kind, "blocked" if blocked else "passed").inc()
        return RailVerdict(blocked, res.rail)

    async def check_input(self, text: str) -> RailVerdict:
        return await self._check("input", [{"role": "user", "content": text}])

    async def check_output(self, question: str, answer: str) -> RailVerdict:
        return await self._check(
            "output",
            [{"role": "user", "content": question}, {"role": "assistant", "content": answer}],
        )


def build_rails(settings: Settings) -> Rails | None:
    if settings.guardrails_provider != "nemo":
        return None
    return NemoRails(settings)
