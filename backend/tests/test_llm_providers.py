"""Provider selection (auto: OpenAI, Gemini, Claude by available key), Gemini client, the
fallback chain, and the extractive fallback when every model fails."""

import json

import httpx
import pytest

from app.core.config import Settings
from app.core.container import build_generator, llm_chain
from app.rag.generate import Draft, ExtractiveGenerator, ResilientGenerator
from app.rag.llm import ChatResult, FallbackChat, GeminiChat, LLMError
from app.rag.types import Retrieved


def settings(**kw) -> Settings:
    return Settings(_env_file=None, env="test", **kw)


def test_auto_without_keys_is_free_extractive_mode():
    assert isinstance(build_generator(settings()), ExtractiveGenerator)


def test_auto_prefers_openai_then_gemini():
    gem_only = llm_chain(settings(gemini_api_key="g"))
    assert [m.name for m in gem_only] == ["gemini-3.1-flash-lite"]
    both = llm_chain(settings(gemini_api_key="g", openai_api_key="o"))
    assert [m.name for m in both] == ["gpt-4o-mini", "gemini-3.1-flash-lite"]
    assert isinstance(
        build_generator(settings(gemini_api_key="g", openai_api_key="o")), ResilientGenerator
    )


def test_explicit_gemini_goes_first_and_requires_a_key():
    chain = llm_chain(settings(llm_provider="gemini", gemini_api_key="g", openai_api_key="o"))
    assert [m.name for m in chain] == ["gemini-3.1-flash-lite", "gpt-4o-mini"]
    with pytest.raises(ValueError, match="GEMINI_API_KEY"):
        settings(llm_provider="gemini")


def _gemini(handler) -> GeminiChat:
    chat = GeminiChat("key", "gemini-3.1-flash-lite")
    chat._client = httpx.AsyncClient(
        transport=httpx.MockTransport(handler), base_url="https://x/v1beta"
    )
    return chat


async def test_gemini_request_and_response_shape():
    seen = {}

    def handler(req: httpx.Request) -> httpx.Response:
        seen["path"] = req.url.path
        seen["body"] = json.loads(req.content)
        return httpx.Response(
            200,
            json={
                "candidates": [
                    {"content": {"parts": [{"text": '{"insufficient": false, "sentences": []}'}]}}
                ],
                "usageMetadata": {"promptTokenCount": 12, "candidatesTokenCount": 7},
            },
        )

    res = await _gemini(handler).complete("system rules", "user question")
    assert seen["path"].endswith("/models/gemini-3.1-flash-lite:generateContent")
    assert seen["body"]["system_instruction"]["parts"][0]["text"] == "system rules"
    assert seen["body"]["contents"][0]["parts"][0]["text"] == "user question"
    assert seen["body"]["generationConfig"]["responseMimeType"] == "application/json"
    assert (res.tokens_in, res.tokens_out) == (12, 7)


@pytest.mark.parametrize(
    "response",
    [
        httpx.Response(429, json={"error": {"message": "quota"}}),
        httpx.Response(200, json={"promptFeedback": {"blockReason": "SAFETY"}}),
        httpx.Response(200, json={"candidates": [{"content": {"parts": []}}]}),
    ],
)
async def test_gemini_failures_raise_llm_error(response):
    with pytest.raises(LLMError):
        await _gemini(lambda req: response).complete("s", "u")


class Fake:
    def __init__(self, name, fail=False):
        self.name, self.fail, self.calls = name, fail, 0

    async def complete(self, system, user, *, json_mode=True):
        self.calls += 1
        if self.fail:
            raise LLMError("down")
        return ChatResult("{}", self.name)


async def test_fallback_chain_tries_each_model_in_order():
    a, b, c = Fake("a", fail=True), Fake("b", fail=True), Fake("c")
    assert (await FallbackChat(a, b, c).complete("s", "u")).model == "c"
    assert (a.calls, b.calls, c.calls) == (1, 1, 1)
    with pytest.raises(LLMError):
        await FallbackChat(Fake("x", fail=True)).complete("s", "u")


async def test_all_models_down_falls_back_to_extractive():
    passage = Retrieved(
        "c", "p", "d", "Dengue causes high fever.", 0.9, {}, "Dengue causes high fever and rash."
    )

    class Broken:
        name = "broken"

        async def generate(self, question, passages, *, role):
            return Draft([], "broken", insufficient=True, notes=["llm_error"])

    draft = await ResilientGenerator(Broken(), ExtractiveGenerator()).generate(
        "dengue fever", [passage], role="public"
    )
    assert draft.sentences and "fell_back_to_extractive" in draft.notes


async def test_genuine_no_answer_is_not_overridden():
    class Honest:
        name = "honest"

        async def generate(self, question, passages, *, role):
            return Draft([], "honest", insufficient=True)

    draft = await ResilientGenerator(Honest(), ExtractiveGenerator()).generate(
        "x", [], role="public"
    )
    assert draft.insufficient and draft.model == "honest"


# --- OpenAI-compatible fallback (Groq, Cloudflare, xAI, ...) --------------------------------

COMPAT = {
    "compat_base_url": "https://compat.example/openai/v1",
    "compat_api_key": "ck",
    "compat_model": "compat-70b",
}


def _mock(chat, handler) -> None:
    chat._client = httpx.AsyncClient(
        transport=httpx.MockTransport(handler),
        base_url=str(chat._client.base_url),
        headers=chat._client.headers,
    )


async def test_gemini_429_answers_from_compat_not_extractive():
    seen: list[httpx.Request] = []
    answer = '{"insufficient": false, "sentences": [{"text": "Dengue causes fever.", "citations": ["c1"]}]}'

    def gemini(req):
        return httpx.Response(429, json={"error": {"message": "quota"}})

    def compat(req):
        seen.append(req)
        return httpx.Response(200, json={"choices": [{"message": {"content": answer}}]})

    gen = build_generator(settings(llm_provider="gemini", gemini_api_key="g", **COMPAT))
    gemini_chat, compat_chat = gen.primary.chat.models
    _mock(gemini_chat, gemini)
    _mock(compat_chat, compat)
    passage = Retrieved("c1", "p", "d", "Dengue causes fever.", 0.9, {}, "Dengue causes fever.")

    draft = await gen.generate("dengue", [passage], role="public")

    assert draft.notes == []  # no llm_error, no fell_back_to_extractive
    assert len(seen) == 1
    assert [s.text for s in draft.sentences] == ["Dengue causes fever."]
    assert str(seen[0].url) == "https://compat.example/openai/v1/chat/completions"
    assert seen[0].headers["authorization"] == "Bearer ck"
    assert json.loads(seen[0].content)["model"] == "compat-70b"


def test_compat_is_last_for_every_hosted_provider_and_first_when_chosen():
    keys = {"openai_api_key": "o", "gemini_api_key": "g", "anthropic_api_key": "a", **COMPAT}
    for provider in ("auto", "openai", "gemini", "anthropic"):
        chain = llm_chain(settings(llm_provider=provider, **keys))
        assert [m.name for m in chain][-1] == "compat-70b"
    chosen = llm_chain(settings(llm_provider="compat", **keys))
    assert chosen[0].name == "compat-70b"


def test_ollama_stays_local_even_with_compat_configured():
    chain = llm_chain(settings(llm_provider="ollama", **COMPAT))
    assert [type(m).__name__ for m in chain] == ["OllamaChat"]


def test_without_compat_settings_the_chain_is_unchanged():
    assert [m.name for m in llm_chain(settings(gemini_api_key="g", openai_api_key="o"))] == [
        "gpt-4o-mini",
        "gemini-3.1-flash-lite",
    ]
    partial = settings(gemini_api_key="g", compat_api_key="ck")  # no base URL or model
    assert [m.name for m in llm_chain(partial)] == ["gemini-3.1-flash-lite"]
    assert isinstance(build_generator(partial).primary.chat, GeminiChat)


@pytest.mark.parametrize("missing", ["compat_base_url", "compat_api_key", "compat_model"])
def test_llm_provider_compat_requires_all_three_settings(missing):
    with pytest.raises(ValueError, match="COMPAT_BASE_URL"):
        settings(llm_provider="compat", **{k: v for k, v in COMPAT.items() if k != missing})
    assert settings(llm_provider="compat", **COMPAT).llm_provider == "compat"
