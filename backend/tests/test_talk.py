"""Talk sentences: a warm opener or closer with no citation. They must not be able to carry a
fact, number, dose or diagnosis, whatever position or count the model tries."""

import pytest

from app.rag.generate import Draft, DraftSentence
from app.rag.types import Retrieved
from app.rag.verify import verify

PASSAGE = Retrieved(
    "x",
    "p",
    "d",
    "Dengue is caused by a virus spread by Aedes mosquitoes.",
    0.9,
    {},
    "Dengue is caused by a virus spread by Aedes mosquitoes. Symptoms of dengue include high "
    "fever and severe headache. Rest and plenty of fluids are advised. Take paracetamol 500 mg "
    "every 6 hours.",
)
FACT = DraftSentence("Symptoms of dengue include high fever and severe headache.", ["c1"])
ASKED = ["What is dengue?"]


def talk(text: str) -> DraftSentence:
    return DraftSentence(text, [], "talk")


def run(sentences: list[DraftSentence], role: str = "public"):
    return verify(Draft(sentences, "m"), [PASSAGE], role=role, asked=ASKED)


def kinds(v) -> list[str]:
    return [s.kind for s in v.sentences]


def test_opener_and_closer_around_facts_are_kept_without_citations():
    v = run([talk("Happy to explain."), FACT, talk("Does that make sense?")])
    assert v.ok and kinds(v) == ["talk", "fact", "talk"]
    assert v.sentences[0].citations == [] and v.sentences[1].citations == [0]


def test_echoing_the_persons_own_topic_word_is_allowed():
    assert run([talk("Great question about dengue!"), FACT]).ok


@pytest.mark.parametrize(
    "text",
    [
        "Dengue affects 400 million people a year.",  # number
        "Take 500 mg every 6 hours.",  # dose and number
        "Take paracetamol twice a day.",  # dosing wording, no digits
        "You have dengue.",  # diagnosis
        "You probably have dengue, so rest.",  # diagnosis
        "Rest and plenty of fluids are advised.",  # medical content found only in the passage
        "Dengue is not contagious.",  # claim about the persons own topic word
        "Ebola is far worse.",  # outside knowledge
        "Mosquito bites are the cause.",  # passage-only term
    ],
)
def test_talk_that_carries_content_is_dropped_but_the_facts_survive(text):
    v = run([talk(text), FACT])
    assert v.ok and kinds(v) == ["fact"]
    assert v.dropped.get("talk") == 1


def test_talk_in_the_middle_is_dropped():
    v = run([FACT, talk("Happy to help."), FACT])
    assert v.ok and kinds(v) == ["fact", "fact"] and v.dropped == {"talk": 1}


def test_at_most_an_opener_and_a_closer():
    v = run([talk("Happy to explain."), talk("Glad you asked."), FACT, talk("Hope that helps.")])
    assert kinds(v) == ["talk", "fact", "talk"]
    v = run([talk("Happy to explain."), talk("Glad you asked."), talk("Hope that helps.")])
    assert not v.ok  # three talk sentences and no fact


def test_talk_over_25_words_is_dropped():
    long = " ".join(["happy"] * 26) + "."
    assert run([talk(long), FACT]).dropped == {"talk": 1}


def test_talk_only_answer_is_not_an_answer():
    v = run([talk("Happy to help."), talk("Hope that helps.")])
    assert not v.ok and v.reason == "unverified"


def test_talk_does_not_inflate_the_kept_ratio():
    bad = DraftSentence("Dengue is cured by papaya leaf juice.", ["c1"])
    v = run([talk("Happy to explain."), FACT, bad, bad, talk("Hope that helps.")])
    assert not v.ok  # 1 of 3 facts kept, though 3 of 5 sentences survived


@pytest.mark.parametrize("role", ["public", "provider"])
def test_talk_passes_the_dosing_and_diagnosis_filters_for_every_role(role):
    v = run([talk("You have dengue, so take a dose."), FACT], role=role)
    assert v.ok and kinds(v) == ["fact"]


def test_a_fact_labelled_talk_cannot_skip_the_citation_check():
    smuggled = talk("Dengue causes high fever and severe headache.")
    v = run([smuggled])
    assert not v.ok
    assert kinds(run([smuggled, FACT])) == ["fact"]


def test_unlabelled_fact_without_citation_is_still_dropped():
    v = run([DraftSentence("Dengue causes fever.", []), FACT])
    assert v.dropped == {"citation": 1} and kinds(v) == ["fact"]
