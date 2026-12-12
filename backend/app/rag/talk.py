"""Rules for "talk" sentences: the short warm opener or closer around a verified answer.

A talk sentence has no citation, so it must be unable to carry a medical claim. The check is a
closed vocabulary rather than a search for bad words. Every word has to be one of

- a function word (the stop-word list: "to", "you", "about", "more", ...),
- a word from LEXICON, a small hand-audited list of social words with no medical meaning, or
- an echo word, a word the person themselves used in this question or earlier questions.

Anything else is a term the model brought in from somewhere. If that term appears in the
retrieved passages it is a fact being smuggled out of a source without its citation; otherwise
it is outside knowledge. Either way the sentence is dropped. The echo allowance is what lets
"Great question about dengue!" through, so it is fenced in: at most two echo words, and an echo
word may not be followed by a copula, modal or negation ("dengue is not contagious").
Evaluative words ("good", "great") are only allowed in front of "question".
"""

from __future__ import annotations

import re
from collections.abc import Collection

from app.rag.bm25 import STOPWORDS, _light_stem, tokenize

MAX_WORDS = 25
MAX_ECHO = 2

LEXICON = frozenset(
    """glad happy pleased hope hoping wish thanks thank welcome sorry hear heard
    question questions ask asked asking answer answers explain explained explaining explanation
    simple simpler simply clear clearer easy easier plain words terms detail details understand
    understood understanding sense follow feel free anything something else let know tell share
    say talk chat topic curious wonder wondering interested please like want wanted need
    worried scary nervous stressful confusing overwhelming tricky tough hard
    come back anytime next another other part bit little lot step start begin ready together
    along keep going go continue make makes made kind way thing things learn learning read
    one everyone anyone someone really quite pretty much many few here there again okay ok
    yes sure""".split()
)
# "yes" and "sure" assert something ("yes, it is safe"), so they are removed again:
LEXICON = LEXICON - {"yes", "sure"}
# Words that only read as small talk next to "question".
EVALUATIVE = frozenset("good great nice interesting fair thoughtful lovely smart common".split())
EVALUATIVE_NEXT = frozenset({"question", "questions", "one"})
# "helps" is a fine closer ("I hope that helps") but a claim next to a topic word.
NO_ECHO_LEXICON = frozenset("help helps helped helpful".split())
# What turns a topic word into a statement about it.
ASSERTIVE = frozenset(
    """is are was were am be been being not no never nor cannot can could will would may might
    must should shall do does did has have had don doesn didn isn aren wasn weren won couldn
    wouldn shouldn can't""".split()
)

_WORD = re.compile(r"[a-z]+")
_FRAGMENTS = frozenset({"s", "t", "re", "ll", "ve", "d", "m"})  # pieces of you're, that's, ...


def _words(text: str) -> list[str]:
    return [w for w in _WORD.findall(text.lower().replace("’", "'")) if w not in _FRAGMENTS]


def vocabulary(texts: Collection[str]) -> frozenset[str]:
    """Stemmed content words of some texts (the person's own words, or the passages)."""
    return frozenset(t for text in texts for t in tokenize(text))


def check_talk(text: str, *, echo: frozenset[str], passage_terms: frozenset[str]) -> str | None:
    """None when the sentence is plain talk, else the reason it is not.

    `echo` is the vocabulary of the person's own turns; `passage_terms` the vocabulary of the
    retrieved passages."""
    if any(c.isdigit() for c in text):
        return "talk_digits"
    words = _words(text)
    if not words or len(text.split()) > MAX_WORDS:
        return "talk_length"
    echoes = 0
    for i, w in enumerate(words):
        nxt = words[i + 1] if i + 1 < len(words) else ""
        if w in EVALUATIVE:
            if nxt not in EVALUATIVE_NEXT:
                return "talk_vocab"
            continue
        if w in STOPWORDS or w in ASSERTIVE or w in LEXICON or w in NO_ECHO_LEXICON:
            continue
        stem = _light_stem(w)
        if stem in echo:
            echoes += 1
            if nxt in ASSERTIVE:
                return "talk_claim"
            continue
        return "talk_smuggled" if stem in passage_terms else "talk_vocab"
    if echoes > MAX_ECHO:
        return "talk_claim"
    if echoes and any(w in NO_ECHO_LEXICON for w in words):
        return "talk_claim"
    return None
