"""Output verification: citations, groundedness, role filter.

A sentence survives only if it cites passages we actually retrieved, its content words are
supported by those passages, and every number in it appears in them (numbers are where
medical hallucinations hurt most). Public users never get dosing or diagnosis sentences.

A `talk` sentence (a warm opener or closer) has no citation, so it is held to the strict rules
in `rag/talk.py` instead: first or last position only, no digits, no dosing or diagnosis
wording for any role, nothing but social words and words the person used. Kept talk does not
raise the kept ratio, dropped talk lowers it, and an answer made only of talk is not an answer.
"""

from __future__ import annotations

import re
from collections.abc import Collection
from dataclasses import dataclass, field

from app.rag.bm25 import tokenize
from app.rag.generate import Draft, SentenceKind, ref
from app.rag.talk import check_talk, vocabulary
from app.rag.types import Retrieved

_NUM = re.compile(r"\d+(?:\.\d+)?")
_DOSING = re.compile(
    r"\b\d+(\.\d+)? ?(mg|mcg|µg|ml|g|iu|units?|tablets?|puffs?|drops?)\b"
    r"|\b(take|give|use)\b.{0,30}\b(times|every|daily|twice|once)\b"
    r"|\b(dose|dosage)\b",
    re.I,
)
_DIAGNOSIS = re.compile(
    r"\byou (have|are suffering from|probably have|likely have|may have)\b", re.I
)


@dataclass
class VerifiedSentence:
    text: str
    citations: list[int]  # indexes into passages; empty for talk
    kind: SentenceKind = "fact"


@dataclass
class Verification:
    sentences: list[VerifiedSentence]
    ok: bool
    reason: str | None = None
    dropped: dict[str, int] = field(default_factory=dict)
    support: float = 0.0

    @property
    def text(self) -> str:
        return " ".join(s.text for s in self.sentences)


def support_score(sentence: str, sources: list[str]) -> float:
    toks = set(tokenize(sentence))
    if not toks:
        return 0.0
    src = set()
    for s in sources:
        src |= set(tokenize(s))
    return len(toks & src) / len(toks)


def numbers_supported(sentence: str, sources: list[str]) -> bool:
    joined = " ".join(sources)
    src_nums = set(_NUM.findall(joined))
    return all(n in src_nums for n in _NUM.findall(sentence))


def _nonzero(counts: dict[str, int]) -> dict[str, int]:
    return {k: v for k, v in counts.items() if v}


def verify(
    draft: Draft,
    passages: list[Retrieved],
    *,
    role: str,
    threshold: float = 0.5,
    min_kept_ratio: float = 0.5,
    medical: bool = True,
    asked: Collection[str] = (),
) -> Verification:
    """`medical=False` (insurance documents) keeps citation, support and number checks but
    skips the dosing and diagnosis filters, which would misfire on policy wording. `asked` is
    what the person has typed in this conversation; talk sentences may echo its words."""
    if draft.insufficient or not draft.sentences:
        return Verification([], ok=False, reason="no_sources")
    ids = {ref(i): i for i in range(len(passages))}
    kept: list[VerifiedSentence] = []
    dropped = {"citation": 0, "unsupported": 0, "number": 0, "role_filter": 0, "talk": 0}
    scores: list[float] = []
    echo = vocabulary(asked)
    passage_terms = vocabulary([p.parent_text for p in passages])
    last = len(draft.sentences) - 1
    for i, s in enumerate(draft.sentences):
        if s.kind == "talk":
            ok = (
                i in (0, last)
                and check_talk(s.text, echo=echo, passage_terms=passage_terms) is None
                and not _DOSING.search(s.text)
                and not _DIAGNOSIS.search(s.text)
            )
            if ok:
                kept.append(VerifiedSentence(s.text, [], "talk"))
            else:
                dropped["talk"] += 1
            continue
        cites = [ids[c] for c in dict.fromkeys(s.refs) if c in ids]
        if not cites:
            dropped["citation"] += 1
            continue
        sources = [passages[i].parent_text for i in cites]
        score = support_score(s.text, sources)
        if score < threshold:
            dropped["unsupported"] += 1
            continue
        if not numbers_supported(s.text, sources):
            dropped["number"] += 1
            continue
        if (
            medical
            and role not in ("provider", "admin")
            and (_DOSING.search(s.text) or _DIAGNOSIS.search(s.text))
        ):
            dropped["role_filter"] += 1
            continue
        if medical and _DIAGNOSIS.search(s.text):
            dropped["role_filter"] += 1
            continue
        scores.append(score)
        kept.append(VerifiedSentence(s.text, cites))
    kept_facts = [s for s in kept if s.kind == "fact"]
    if not kept_facts:
        return Verification(
            [], ok=False, reason="unverified", dropped=_nonzero(dropped), support=0.0
        )
    # Kept talk counts neither way; dropped talk counts against the answer, so a model cannot
    # raise the ratio by labelling its weak sentences "fact" or "talk" as it likes.
    ratio = len(kept_facts) / (len(draft.sentences) - (len(kept) - len(kept_facts)))
    support = sum(scores) / len(scores) if scores else 0.0
    dropped = _nonzero(dropped)
    if ratio < min_kept_ratio:
        return Verification([], ok=False, reason="unverified", dropped=dropped, support=support)
    return Verification(kept, ok=True, dropped=dropped, support=support)
