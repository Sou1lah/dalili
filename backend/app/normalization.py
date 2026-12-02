import unicodedata

ARABIC_TRANSLATION = str.maketrans(
    {
        "أ": "ا",
        "إ": "ا",
        "آ": "ا",
        "ٱ": "ا",
        "ى": "ي",
        "ة": "ه",
        "ؤ": "و",
        "ئ": "ي",
    }
)


def normalize_search_text(text: str) -> str:
    normalized = unicodedata.normalize("NFKC", text).translate(ARABIC_TRANSLATION)
    return "".join(
        character
        for character in normalized.lower()
        if character != "ـ"
        and not 0x064B <= ord(character) <= 0x065F
        and ord(character) != 0x0670
    )
