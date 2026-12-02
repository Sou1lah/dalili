"""Fixed answer templates.

The LLM only fills the body of a "found" answer, in a fixed layout. Everything
else (refusal, verification note, unverified-source warning) is fixed text, so
the student sees the same wording every time and the model cannot drop it.
"""

# The model replies with this marker alone when the evidence does not answer.
NOT_FOUND_MARKER = "NOT_FOUND"

_FOUND_LAYOUT = {
    "fr": (
        "**Réponse :** une ou deux phrases.\n\n"
        "**Étapes :**\n1. ...\n2. ...\n\n"
        "**Documents à fournir :** liste courte (omettre la section si les extraits n'en citent aucun)."
    ),
    "ar": (
        "**الجواب:** جملة أو جملتان.\n\n"
        "**الخطوات:**\n1. ...\n2. ...\n\n"
        "**الوثائق المطلوبة:** قائمة قصيرة (احذف هذا القسم إذا لم تذكر المقتطفات أي وثيقة)."
    ),
    "en": (
        "**Answer:** one or two sentences.\n\n"
        "**Steps:**\n1. ...\n2. ...\n\n"
        "**Documents to bring:** short list (omit the section if the excerpts name none)."
    ),
}

_NOT_FOUND = {
    "fr": (
        "Je n'ai pas trouvé de réponse à cette question dans les documents officiels indexés.\n\n"
        "**Que faire :**\n"
        "1. Adressez-vous au service de scolarité de votre faculté.\n"
        "2. Consultez les affichages et le site de l'Université Badji Mokhtar.\n"
        "3. Reformulez la question avec le nom de la procédure (inscription, bourse, relevé de notes...)."
    ),
    "ar": (
        "لم أجد جوابًا لهذا السؤال في الوثائق الرسمية المفهرسة.\n\n"
        "**ماذا تفعل:**\n"
        "1. توجّه إلى مصلحة التمدرس في كليتك.\n"
        "2. اطّلع على الإعلانات وموقع جامعة باجي مختار.\n"
        "3. أعد صياغة السؤال مع ذكر اسم الإجراء (تسجيل، منحة، كشف النقاط...)."
    ),
    "en": (
        "I could not find an answer to this question in the indexed official documents.\n\n"
        "**What to do:**\n"
        "1. Ask the student affairs office (scolarité) of your faculty.\n"
        "2. Check the notices and the Badji Mokhtar University website.\n"
        "3. Rephrase the question with the name of the procedure (registration, scholarship, transcript...)."
    ),
}

_VERIFY = {
    "fr": "Vérifiez auprès de l'administration avant toute démarche.",
    "ar": "تحقّق من الإدارة قبل القيام بأي إجراء.",
    "en": "Check with the administration before you act on this.",
}

_UNVERIFIED = {
    "fr": "Certaines sources de cette réponse n'ont pas encore été vérifiées comme officielles.",
    "ar": "بعض مصادر هذا الجواب لم يتم التحقق من طابعها الرسمي بعد.",
    "en": "Some sources for this answer have not been verified as official yet.",
}


def _lang(language: str) -> str:
    return "ar" if language.startswith("ar") else language if language in _VERIFY else "fr"


def found_layout(language: str) -> str:
    return _FOUND_LAYOUT[_lang(language)]


def not_found_text(language: str) -> str:
    return _NOT_FOUND[_lang(language)]


def found_footer(language: str, has_unverified: bool) -> str:
    lang = _lang(language)
    lines = [_VERIFY[lang]]
    if has_unverified:
        lines.append(_UNVERIFIED[lang])
    return "\n\n" + "\n".join(f"> {line}" for line in lines)
