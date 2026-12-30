"""Session 1 assessment content, transcribed from the Assessor Question Reference
Guide (Protocol v2.1). Do not edit questions, passages or expected answers here
without an updated protocol.

Item ids are the protocol ids where the guide gives one (HW_*, R_*, RAN_*);
phonological items use PA_<age group>_S01_Q<n> following the guide's numbering.
"""

AGE_GROUPS = ("5-7", "8-10", "11-13", "14-15")
SESSION_1 = "S01"

# Phonological item types.
MULTIPLE_CHOICE = "multiple_choice"
OPEN = "open"

SCRIPTS = {
    "handwriting_intro": "You will now complete some writing tasks. "
    "Please work as you normally do.",
    "copying": "Please copy the text exactly as it is written. Take the time you need "
    "and use your usual handwriting.",
    "dictation": "A sentence will be read aloud to you. Please listen carefully and write it down.",
    "dictation_note": "The assessor may repeat the sentence as many times as needed.",
    "reading": "Please read this passage aloud. Try to read it naturally.",
    "ran": "Look at the items and name them from left to right as quickly and "
    "accurately as you can.",
    "ran_go": "Ready? Go.",
    "memory_forward": "I will say some numbers. Say them back to me in the same order.",
}

# RAN grid cells: "symbol" is what the child sees when present (pictures, colours);
# otherwise the label itself is shown (numbers, letters, words).
_BALL = {"label": "ball", "symbol": "⚽"}
_APPLE = {"label": "apple", "symbol": "🍎"}
_DOG = {"label": "dog", "symbol": "🐶"}
_CAT = {"label": "cat", "symbol": "🐱"}
_SUN = {"label": "sun", "symbol": "☀️"}
_RED = {"label": "Red", "symbol": "🔴"}
_BLUE = {"label": "Blue", "symbol": "🔵"}


def _t(label: str) -> dict:
    return {"label": label}


def _mc(number: int, question: str, options: list[str], expected: str) -> dict:
    keys = "ABCD"
    return {
        "number": number,
        "type": MULTIPLE_CHOICE,
        "question": question,
        "options": [{"key": keys[i], "text": text} for i, text in enumerate(options)],
        "expected": expected,
    }


def _open(number: int, question: str, expected: str, note: str | None = None) -> dict:
    item = {"number": number, "type": OPEN, "question": question, "expected": expected}
    if note:
        item["note"] = note
    return item


_VERBATIM = "Verbatim protocol response"

_SESSION_1 = {
    "5-7": {
        "copy": "The little bird sat on a tree.",
        "dictation": "The boy has a red ball.",
        "reading_title": "The Little Cat",
        "passage": "Mia has a little cat. The cat is white and soft. It likes to play "
        "with a red ball.",
        "phonological": [
            ("Rhyme Recognition", [
                _mc(1, "Which word rhymes with cat?", ["Sun", "Hat", "Dog", "Pen"], "Hat"),
                _mc(2, "Which word rhymes with cake?", ["Ball", "Make", "Fish", "Run"], "Make"),
            ]),
            ("Beginning Sound", [
                _mc(3, "Which word starts with the same sound as ball?",
                    ["Boy", "Cat", "Sun", "Fish"], "Boy"),
                _open(4, "What is the first sound in sun?", "/s/"),
            ]),
            ("Sound Blending", [
                _open(5, "Say: /c/ + /a/ + /t/", "cat"),
                _open(6, "Say: /d/ + /o/ + /g/", "dog"),
            ]),
            ("Phoneme Identification", [
                _open(7, "What is the last sound in map?", "/p/"),
                _open(8, "What sound do fish and fan have at the beginning?", "/f/"),
            ]),
        ],
        "ran_id": "RAN_5-7_S01_OBJECTS_5x3_V2",
        "ran_rows": [
            [_BALL, _APPLE, _DOG, _CAT, _SUN],
            [_DOG, _CAT, _SUN, _APPLE, _BALL],
            [_APPLE, _SUN, _BALL, _DOG, _CAT],
        ],
        "memory_levels": [
            ("Level 1 (2 digits)", [[4, 7], [2, 8], [5, 1]]),
            ("Level 2 (3 digits)", [[3, 6, 2], [7, 4, 9], [5, 2, 8]]),
            ("Level 3 (4 digits)", [[4, 1, 7, 3], [8, 2, 5, 9]]),
        ],
    },
    "8-10": {
        "copy": "On Saturday morning, Rahul went to the park with his sister. They saw "
        "many birds near the pond and played under a large tree.",
        "dictation": "The boy helped his teacher clean the classroom along with his "
        "friends.",
        "reading_title": "The School Garden",
        "passage": "Our school has a small garden. The students water the plants every "
        "morning. There are roses, sunflowers, and tomato plants. Everyone was excited.",
        "phonological": [
            ("Rhyme", [
                _mc(1, "Which word rhymes with light?", ["Late", "Night", "Lot", "Let"],
                    "Night"),
                _mc(2, "Which pair rhymes?",
                    ["Book – Back", "Train – Brain", "Cat – Cup", "Fish – Fan"],
                    "Train – Brain"),
            ]),
            ("Phoneme Blending", [
                _open(3, "/sh/ + /i/ + /p/", "SHIP"),
                _open(4, "/b/ + /l/ + /a/ + /k/", "BLACK"),
            ]),
            ("Phoneme Deletion", [
                _open(5, "Say cat without /k/.", "at"),
                _open(6, "Say plane without /p/.", "lane"),
            ]),
            ("Sound Substitution", [
                _open(7, "Change /m/ in mat to /s/.", "sat"),
                _open(8, "Change /c/ in cat to /h/.", "hat"),
            ]),
        ],
        "ran_id": "RAN_8-10_S01_NUMBERS_5x3_V2",
        "ran_rows": [
            [_t("9"), _t("4"), _t("2"), _t("6"), _t("7")],
            [_t("6"), _t("9"), _t("4"), _t("7"), _t("2")],
            [_t("7"), _t("2"), _t("9"), _t("4"), _t("6")],
        ],
        "memory_levels": [
            ("3 digits", [[4, 8, 2], [7, 1, 5], [3, 9, 6]]),
            ("4 digits", [[5, 2, 8, 4], [7, 3, 1, 9], [6, 4, 9, 2]]),
            ("5 digits", [[3, 8, 1, 6, 4], [9, 2, 5, 7, 3]]),
            ("6 digits", [[4, 7, 2, 9, 1, 5], [8, 3, 6, 1, 4, 7]]),
        ],
    },
    "11-13": {
        "copy": "Technology has changed the way people communicate, learn, and work. "
        "Although digital devices are useful, strong reading and writing skills remain "
        "important because they help people express ideas clearly and understand "
        "information effectively.",
        "dictation": "The children visited the museum during their school trip.",
        "reading_title": "Reading",
        "passage": "Reading helps us learn new things and understand different ideas. It "
        "can improve our vocabulary and help us express our thoughts clearly. Reading "
        "regularly also makes it easier to understand difficult texts and unfamiliar "
        "words.",
        "phonological": [
            ("Deletion", [
                _open(1, "smile without /s/", "mile"),
                _open(2, "plant without /p/", "lant", note=_VERBATIM),
            ]),
            ("Substitution", [
                _open(3, "Change /k/ in coat to /g/.", "goat"),
                _open(4, "Change /t/ in time to /d/.", "dime"),
            ]),
            ("Addition", [
                _open(5, "Add /s/ to the beginning of lip.", "slip"),
                _open(6, "Add /t/ to the beginning of rip.", "trip"),
            ]),
            ("Syllable Awareness", [
                _open(7, "How many syllables are in computer?", "3"),
                _open(8, "How many syllables are in elephant?", "3"),
            ]),
            ("Advanced Blending", [
                _open(9, "/c/ + /o/ + /m/ + /p/ + /l/ + /e/ + /t/", "complete"),
            ]),
        ],
        "ran_id": "RAN_11-13_S01_MIXED_5x5_V2",
        "ran_rows": [
            [_t("B"), _CAT, _t("4"), _SUN, _APPLE],
            [_CAT, _t("B"), _APPLE, _t("4"), _SUN],
            [_t("4"), _SUN, _t("B"), _APPLE, _CAT],
            [_APPLE, _t("4"), _SUN, _CAT, _t("B")],
            [_SUN, _APPLE, _CAT, _t("B"), _t("4")],
        ],
        "memory_levels": [
            ("3 digits", [[7, 2, 9], [4, 8, 3]]),
            ("4 digits", [[6, 1, 9, 4], [3, 7, 2, 8]]),
            ("5 digits", [[8, 4, 1, 6, 3], [2, 9, 5, 7, 4]]),
            ("6 digits", [[7, 3, 9, 1, 5, 2], [4, 8, 2, 6, 9, 3]]),
        ],
    },
    "14-15": {
        "copy": "People increasingly depend on digital technology for communication, "
        "education, and access to information. However, the ability to organize ideas "
        "and communicate clearly through writing remains an important academic and "
        "practical skill.",
        "dictation": "Effective communication requires people to organize their "
        "thoughts clearly and express them accurately.",
        "reading_title": "Technology",
        "passage": "Technology has changed the way students learn. Online resources "
        "provide quick access to information, but students must learn to identify "
        "reliable sources. Using technology effectively requires both curiosity and the "
        "ability to manage distractions.",
        "phonological": [
            ("Complex Phoneme Deletion", [
                _open(1, "street without /s/", "treat"),
                _open(2, "spring without /s/", "pring", note=_VERBATIM),
            ]),
            ("Substitution", [
                _open(3, "Change /p/ in pride to /b/.", "bride"),
                _open(4, "Change /k/ in clash to /f/.", "flash"),
            ]),
            ("Addition", [
                _open(5, "Add /s/ to beginning of park.", "spark"),
                _open(6, "Add /t/ to beginning of rip.", "trip"),
            ]),
            ("Segmentation", [
                _open(7, "Break: strength", "/s/ /t/ /r/ /e/ /ŋ/ /θ/"),
            ]),
            ("Complex Blending", [
                _open(8, "/k/ /ə/ /n/ /s/ /t/ /r/ /ʌ/ /k/ /t/", "construct"),
            ]),
            ("Manipulation", [
                _open(9, "Replace first sound of glow with /f/.", "flow"),
                _open(10, "Remove first sound from bright.", "right"),
            ]),
        ],
        "ran_id": "RAN_14-15_S01_MIXED_5x5_V2",
        "ran_rows": [
            [_RED, _t("A"), _BLUE, _t("7"), _t("2")],
            [_t("A"), _t("2"), _RED, _BLUE, _t("7")],
            [_BLUE, _RED, _t("7"), _t("2"), _t("A")],
            [_t("2"), _t("7"), _t("A"), _RED, _BLUE],
            [_t("7"), _BLUE, _t("2"), _t("A"), _RED],
        ],
        "memory_levels": [
            ("3 digits", [[7, 2, 9], [4, 8, 3]]),
            ("4 digits", [[6, 1, 9, 4], [3, 7, 2, 8]]),
            ("5 digits", [[8, 4, 1, 6, 3], [2, 9, 5, 7, 4]]),
            ("6 digits", [[7, 3, 9, 1, 5, 2], [4, 8, 2, 6, 9, 3]]),
        ],
    },
}


def session_1_content(age_group: str) -> dict:
    """Content of Session 1 for one age group, in the shape the app renders."""
    source = _SESSION_1[age_group]
    return {
        "age_group": age_group,
        "session": SESSION_1,
        "handwriting": {
            "intro_script": SCRIPTS["handwriting_intro"],
            "copy": {
                "id": f"HW_{age_group}_S01_COPY",
                "script": SCRIPTS["copying"],
                "text": source["copy"],
            },
            "dictation": {
                "id": f"HW_{age_group}_S01_DICT",
                "script": SCRIPTS["dictation"],
                "note": SCRIPTS["dictation_note"],
                "text": source["dictation"],
            },
        },
        "reading": {
            "id": f"R_{age_group}_S01",
            "script": SCRIPTS["reading"],
            "title": source["reading_title"],
            "passage": source["passage"],
        },
        "phonological": {
            "sections": [
                {
                    "title": title,
                    "items": [
                        {**item, "id": f"PA_{age_group}_S01_Q{item['number']}"}
                        for item in items
                    ],
                }
                for title, items in source["phonological"]
            ],
        },
        "ran": {
            "id": source["ran_id"],
            "script": SCRIPTS["ran"],
            "go_script": SCRIPTS["ran_go"],
            "rows": source["ran_rows"],
        },
        "memory": {
            "condition": "FORWARD",
            "script": SCRIPTS["memory_forward"],
            "levels": [
                {"label": label, "trials": trials}
                for label, trials in source["memory_levels"]
            ],
        },
    }


def phonological_items(age_group: str) -> dict[str, dict]:
    content = session_1_content(age_group)
    return {
        item["id"]: item
        for section in content["phonological"]["sections"]
        for item in section["items"]
    }


def timed_item_ids(age_group: str) -> dict[str, str]:
    """Timed items (handwriting copy/dictation, RAN grid) -> their activity key."""
    content = session_1_content(age_group)
    return {
        content["handwriting"]["copy"]["id"]: "handwriting",
        content["handwriting"]["dictation"]["id"]: "handwriting",
        content["ran"]["id"]: "ran",
    }


# Activities whose completion requires an audio recording.
RECORDED_ACTIVITIES = ("reading", "ran", "memory")
