"""Talk sentences: a warm opener or closer with no citation. They must not be able to carry a
fact, number, dose or diagnosis, whatever position or count the model tries."""

import pytest

from app.rag.generate import Draft, DraftSentence
from app.rag.talk import check_talk, vocabulary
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


ADVICE_AND_REASSURANCE = [
    ("can I stop statin?", "You can stop statin."),
    ("can I stop statin?", "Stop statin."),
    ("should I take metformin?", "You should keep taking metformin."),
    ("can i drink alcohol with antibiotics", "You can drink alcohol."),
    ("is dengue serious?", "No need to be worried."),
    ("is dengue serious?", "It is not scary."),
    ("is dengue serious?", "Everyone can do this."),
    ("how often is aspirin taken?", "Do it once."),
    ("can I take metformin with alcohol", "Metformin and alcohol, happy to explain."),
    ("can I take metformin with alcohol", "Taking metformin is fine."),
]


@pytest.mark.parametrize(("question", "text"), ADVICE_AND_REASSURANCE)
def test_advice_and_reassurance_built_from_allowed_words_is_rejected(question, text):
    echo = vocabulary([question])
    assert check_talk(text, echo=echo, passage_terms=frozenset()) is not None
    v = verify(Draft([talk(text), FACT], "m"), [PASSAGE], role="public", asked=[question])
    assert v.ok and kinds(v) == ["fact"] and v.dropped == {"talk": 1}


@pytest.mark.parametrize(
    ("question", "text"),
    [
        ("What is dengue?", "Happy to explain."),
        ("What is dengue?", "Does that make sense?"),
        ("What is dengue?", "Great question about dengue!"),
        ("what about dengue in children", "Great question about dengue in children!"),
        ("What is dengue?", "Happy to explain more about dengue."),
        ("What is dengue?", "Glad you asked."),
        ("What is dengue?", "Hope that helps."),
        ("What is dengue?", "Let me know if you have other questions."),
        ("What is dengue?", "That is a great question."),
        ("What is dengue?", "Feel free to ask me anything else."),
    ],
)
def test_plain_openers_and_closers_are_accepted(question, text):
    assert check_talk(text, echo=vocabulary([question]), passage_terms=frozenset()) is None


def test_echo_words_only_after_a_topic_preposition():
    echo = vocabulary(["dengue in children"])
    assert check_talk("Great question about dengue.", echo=echo, passage_terms=frozenset()) is None
    assert check_talk("Dengue, happy to explain.", echo=echo, passage_terms=frozenset())
    assert check_talk("Happy to explain, dengue.", echo=echo, passage_terms=frozenset())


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


def test_mislabelled_talk_lowers_the_kept_ratio():
    junk = [talk("Dengue is cured by papaya juice."), talk("Bananas fix it."), talk("Ice helps.")]
    v = run([FACT, *junk])
    assert not v.ok and v.reason == "unverified"  # 1 good sentence out of 4, not 1 of 1


def test_kept_talk_neither_raises_nor_lowers_the_kept_ratio():
    bad = DraftSentence("Dengue is cured by papaya leaf juice.", ["c1"])
    assert run([talk("Happy to explain."), FACT, bad, talk("Hope that helps.")]).ok  # 1 of 2
    assert not run([talk("Happy to explain."), FACT, bad, bad, talk("Hope that helps.")]).ok


@pytest.mark.parametrize(
    "form",
    [
        "Great question about dengue.",
        "Happy to explain.",
        "I hope that helps.",
        "Let me know if you have other questions.",
    ],
)
def test_the_talk_forms_the_prompt_allows_pass_the_check(form: str):
    from app.rag.generate import SYSTEM_PROMPT

    echo, terms = vocabulary(ASKED), vocabulary([PASSAGE.parent_text])
    assert check_talk(form, echo=echo, passage_terms=terms) is None
    assert form.replace("dengue", "<topic>") in SYSTEM_PROMPT
