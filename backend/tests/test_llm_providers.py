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

        async def generate(self, question, passages, *, role, history):
            return Draft([], "broken", insufficient=True, notes=["llm_error"])

    draft = await ResilientGenerator(Broken(), ExtractiveGenerator()).generate(
        "dengue fever", [passage], role="public", history=[]
    )
    assert draft.sentences and "fell_back_to_extractive" in draft.notes


async def test_genuine_no_answer_is_not_overridden():
    class Honest:
        name = "honest"

        async def generate(self, question, passages, *, role, history):
            return Draft([], "honest", insufficient=True)

    draft = await ResilientGenerator(Honest(), ExtractiveGenerator()).generate(
        "x", [], role="public", history=[]
    )
    assert draft.insufficient and draft.model == "honest"


# --- Free OpenAI-compatible fallbacks: Cloudflare, OpenRouter, COMPAT_* ----------------------

CLOUDFLARE = {"cloudflare_account_id": "acct", "cloudflare_api_token": "cf-token"}
OPENROUTER = {"openrouter_api_key": "or-key"}
COMPAT = {
    "compat_base_url": "https://compat.example/openai/v1",
    "compat_api_key": "ck",
    "compat_model": "compat-70b",
}
CF_URL = "https://api.cloudflare.com/client/v4/accounts/acct/ai/v1/chat/completions"
OR_URL = "https://openrouter.ai/api/v1/chat/completions"
ANSWER = (
    '{"insufficient": false, "sentences": [{"text": "Dengue causes fever.", "citations": ["c1"]}]}'
)
PASSAGE = Retrieved("c1", "p", "d", "Dengue causes fever.", 0.9, {}, "Dengue causes fever.")


def _mock(chat, handler) -> None:
    chat._client = httpx.AsyncClient(
        transport=httpx.MockTransport(handler),
        base_url=str(chat._client.base_url),
        headers=chat._client.headers,
    )


def _quota(req):
    return httpx.Response(429, json={"error": {"message": "quota"}})


async def test_gemini_and_cloudflare_429_answer_from_openrouter():
    seen: list[httpx.Request] = []

    def openrouter(req):
        seen.append(req)
        return httpx.Response(200, json={"choices": [{"message": {"content": ANSWER}}]})

    gen = build_generator(
        settings(llm_provider="gemini", gemini_api_key="g", **CLOUDFLARE, **OPENROUTER, **COMPAT)
    )
    gemini_chat, cf_chat, or_chat, _compat = gen.primary.chat.models
    _mock(gemini_chat, _quota)
    _mock(cf_chat, _quota)
    _mock(or_chat, openrouter)

    draft = await gen.generate("dengue", [PASSAGE], role="public", history=[])

    assert draft.notes == []  # no llm_error, no fell_back_to_extractive
    assert [s.text for s in draft.sentences] == ["Dengue causes fever."]
    (req,) = seen
    assert str(req.url) == OR_URL
    assert req.headers["authorization"] == "Bearer or-key"
    assert json.loads(req.content)["model"] == "nvidia/nemotron-3-ultra-550b-a55b:free"


async def test_cloudflare_answers_before_openrouter_with_its_url_token_and_model():
    seen: list[httpx.Request] = []

    def cloudflare(req):
        seen.append(req)
        return httpx.Response(200, json={"choices": [{"message": {"content": ANSWER}}]})

    gen = build_generator(settings(gemini_api_key="g", **CLOUDFLARE, **OPENROUTER))
    gemini_chat, cf_chat, or_chat = gen.primary.chat.models
    _mock(gemini_chat, _quota)
    _mock(cf_chat, cloudflare)
    _mock(or_chat, lambda req: pytest.fail("openrouter must not be called"))

    draft = await gen.generate("dengue", [PASSAGE], role="public", history=[])

    assert draft.notes == []
    (req,) = seen
    assert str(req.url) == CF_URL
    assert req.headers["authorization"] == "Bearer cf-token"
    assert json.loads(req.content)["model"] == "@cf/openai/gpt-oss-120b"


async def test_gemini_429_answers_from_compat_not_extractive():
    seen: list[httpx.Request] = []

    def compat(req):
        seen.append(req)
        return httpx.Response(200, json={"choices": [{"message": {"content": ANSWER}}]})

    gen = build_generator(settings(llm_provider="gemini", gemini_api_key="g", **COMPAT))
    gemini_chat, compat_chat = gen.primary.chat.models
    _mock(gemini_chat, _quota)
    _mock(compat_chat, compat)

    draft = await gen.generate("dengue", [PASSAGE], role="public", history=[])

    assert draft.notes == []
    (req,) = seen
    assert str(req.url) == "https://compat.example/openai/v1/chat/completions"
    assert req.headers["authorization"] == "Bearer ck"
    assert json.loads(req.content)["model"] == "compat-70b"


def test_fallbacks_follow_the_keyed_providers_in_a_fixed_order():
    keys = {"openai_api_key": "o", "gemini_api_key": "g", "anthropic_api_key": "a"}
    keys |= CLOUDFLARE | OPENROUTER | COMPAT
    tail = ["@cf/openai/gpt-oss-120b", "nvidia/nemotron-3-ultra-550b-a55b:free"]
    tail.append("compat-70b")
    for provider in ("auto", "openai", "gemini", "anthropic"):
        chain = llm_chain(settings(llm_provider=provider, **keys))
        assert [m.name for m in chain][-3:] == tail
    chosen = llm_chain(settings(llm_provider="compat", **keys))
    assert [m.name for m in chosen][0] == "compat-70b"


@pytest.mark.parametrize(
    "partial",
    [
        {"cloudflare_api_token": "t"},  # no account id
        {"cloudflare_account_id": "acct"},  # no token
        {"compat_api_key": "ck"},  # no URL or model
    ],
)
def test_partially_configured_fallbacks_are_skipped(partial):
    chain = llm_chain(settings(gemini_api_key="g", **partial))
    assert [m.name for m in chain] == ["gemini-3.1-flash-lite"]
    assert isinstance(
        build_generator(settings(gemini_api_key="g", **partial)).primary.chat, GeminiChat
    )


def test_ollama_stays_local_even_with_fallbacks_configured():
    chain = llm_chain(settings(llm_provider="ollama", **COMPAT, **CLOUDFLARE, **OPENROUTER))
    assert [type(m).__name__ for m in chain] == ["OllamaChat"]


def test_without_fallback_settings_the_chain_is_unchanged():
    assert [m.name for m in llm_chain(settings(gemini_api_key="g", openai_api_key="o"))] == [
        "gpt-4o-mini",
        "gemini-3.1-flash-lite",
    ]


@pytest.mark.parametrize("missing", ["compat_base_url", "compat_api_key", "compat_model"])
def test_llm_provider_compat_requires_all_three_settings(missing):
    with pytest.raises(ValueError, match="COMPAT_BASE_URL"):
        settings(llm_provider="compat", **{k: v for k, v in COMPAT.items() if k != missing})
    assert settings(llm_provider="compat", **COMPAT).llm_provider == "compat"
