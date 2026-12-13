"""Rules for "talk" sentences: the short warm opener or closer around a verified answer.

A talk sentence has no citation, so it must be unable to carry a medical claim or advice. The
check is a closed vocabulary rather than a search for bad words. Every word has to be one of

- a function word (the stop-word list: "to", "you", "about", "more", ...),
- a word from LEXICON, a small hand-audited list of social words with no medical meaning, or
- an echo word, a word the person themselves used in this question or earlier questions.

Anything else is a term the model brought in from somewhere. If that term appears in the
retrieved passages it is a fact being smuggled out of a source without its citation; otherwise
it is outside knowledge. Either way the sentence is dropped. Four more rules close the gaps a
closed vocabulary leaves, because a sentence made only of allowed words can still give advice
("You can stop statin.", "No need to be worried.", "Do it once."):

- No modals or negations at all (can, should, will, not, no, never, ...). Advice and reassurance
  need one of them; a warm opener or closer does not.
- An echo word may appear only in one contiguous run that opens right after a topic
  preposition (about, on, regarding, with, of, for), so "Great question about dengue in
  children!" passes and "Stop statin." does not. At most two echo words.
- Words that name a frequency or an action to stop (once, twice, daily, every, each, always,
  often, stop) are rejected even when they are stop words.
- LEXICON holds no action or reassurance words (need, keep, go, start, easy, worried, scary).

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
    clear clearer plain words terms detail details understand
    understood understanding sense follow feel free anything something else let know tell share
    say talk chat topic curious wonder wondering interested please like want wanted
    come back anytime next another other part bit little lot step ready together
    along kind way thing things learn learning read
    one everyone anyone someone really quite pretty much many few here there again okay ok""".split()
)
# Action, reassurance and difficulty words are not social words; a closer has no use for them.
LEXICON = LEXICON - {
    "need",
    "keep",
    "going",
    "go",
    "continue",
    "start",
    "begin",
    "make",
    "makes",
    "made",
    "worried",
    "scary",
    "nervous",
    "stressful",
    "confusing",
    "overwhelming",
    "tricky",
    "tough",
    "hard",
    "easy",
    "easier",
    "simple",
    "simpler",
    "simply",
}
# The one place "make" is fine: "Does that make sense?"
ALLOWED_PAIRS = frozenset({("make", "sense"), ("makes", "sense"), ("made", "sense")})
# Words that turn a sentence into advice or reassurance (modals, negations).
MODALS_AND_NEGATIONS = frozenset(
    """can could will would may might must should shall cannot not no never nor don doesn didn
    isn aren wasn weren won couldn wouldn shouldn""".split()
)
# Frequency and "stop" words, rejected even where the stop-word list would let them through.
FORBIDDEN = frozenset(
    """once twice thrice daily weekly hourly every each always often stop stops stopped
    stopping""".split()
)
# Words that open a run of echo words, and the connectors that may continue it.
TOPIC_PREPOSITIONS = frozenset({"about", "on", "regarding", "with", "of", "for"})
RUN_CONNECTORS = frozenset({"in", "and", "or", "during", "for", "with", "of"})
# Words that only read as small talk next to "question".
EVALUATIVE = frozenset("good great nice interesting fair thoughtful lovely smart common".split())
EVALUATIVE_NEXT = frozenset({"question", "questions", "one"})
# "helps" is a fine closer ("I hope that helps") but a claim next to a topic word.
NO_ECHO_LEXICON = frozenset("help helps helped helpful".split())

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
    if any(w in MODALS_AND_NEGATIONS or w in FORBIDDEN for w in words):
        return "talk_claim"
    echoes = 0
    run = "none"  # none -> open (after a topic preposition) -> inside -> closed
    gap = 0  # plain words between the preposition and the first echo word ("about the ...")
    for i, w in enumerate(words):
        nxt = words[i + 1] if i + 1 < len(words) else ""
        if w in EVALUATIVE:
            if nxt not in EVALUATIVE_NEXT:
                return "talk_vocab"
            run = "closed" if run == "inside" else run
            continue
        if (w, nxt) in ALLOWED_PAIRS:
            continue
        if w in STOPWORDS or w in LEXICON or w in NO_ECHO_LEXICON:
            if run == "inside" and w not in RUN_CONNECTORS:
                run = "closed"
            elif run == "open":
                gap += 1
                run = "closed" if gap > 1 else run
            if run == "none" and w in TOPIC_PREPOSITIONS:
                run = "open"
            continue
        stem = _light_stem(w)
        if stem in echo:
            if run not in ("open", "inside"):
                return "talk_claim"
            run = "inside"
            echoes += 1
            continue
        return "talk_smuggled" if stem in passage_terms else "talk_vocab"
    if echoes > MAX_ECHO:
        return "talk_claim"
    if echoes and any(w in NO_ECHO_LEXICON for w in words):
        return "talk_claim"
    return None
