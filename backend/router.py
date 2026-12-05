"""Greetings, thanks and "who are you" messages, answered with fixed text and no LLM call."""

import re
import unicodedata

GREETINGS = {
    "hi", "hello", "hey", "yo", "salut", "bonjour", "bonsoir", "coucou", "slt", "cc", "salam", "slm",
    "salem", "assalam", "assalamu", "alaykum", "alikoum", "aleykum", "alaikum", "marhaba", "ahlan",
    "sbah", "sba7", "lkhir", "lkher", "good", "morning", "evening", "afternoon",
    "سلام", "السلام", "عليكم", "مرحبا", "اهلا", "صباح", "مساء", "الخير", "النور",
}
THANKS = {
    "merci", "thanks", "thank", "thx", "ty", "saha", "sahit", "shukran", "choukran", "chokran",
    "يعطيك", "الصحه", "شكرا", "بارك", "جزاك",
}
FILLER = {"you", "u", "beaucoup", "bcp", "a", "all", "everyone", "there", "dalili", "ok", "okay", "lot", "so", "much",
          "تبارك", "الله", "فيك", "خويا", "يا", "دليلي", "o", "w", "و"}
ABOUT = (
    "who are you", "what are you", "what can you do", "how can you help", "qui es tu", "t es qui",
    "que peux tu faire", "tu fais quoi", "chkoun nta", "chkon nta", "chkoun enta", "wach dir",
    "من انت", "شكون نتا", "شكون انت", "واش تدير", "ماذا تفعل", "كيف تساعدني",
)

REPLIES = {
    "greeting": {
        "fr": "Bonjour, je suis Dalili, un assistant pour les démarches universitaires en Algérie. "
        "Posez-moi une question sur la réinscription, les recours, les bourses ou la plateforme e-learning.",
        "ar": "مرحبًا، أنا دليلي، مساعد للإجراءات الجامعية في الجزائر. "
        "اسألني عن إعادة التسجيل أو الطعون أو المنح أو منصة التعليم الإلكتروني.",
        "en": "Hello, I'm Dalili, an assistant for university procedures in Algeria. "
        "Ask me about re-registration, appeals, scholarships or the e-learning platform.",
    },
    "thanks": {
        "fr": "Avec plaisir. Une autre question sur vos démarches ?",
        "ar": "بكل سرور. هل لديك سؤال آخر عن إجراءاتك؟",
        "en": "You're welcome. Any other question about your procedures?",
    },
    "about": {
        "fr": "Je suis Dalili. Je réponds aux questions sur les démarches universitaires en Algérie "
        "uniquement à partir de documents officiels, et j'indique toujours mes sources. "
        "Je ne remplace pas votre administration : vérifiez les dates auprès de votre faculté.",
        "ar": "أنا دليلي. أجيب عن أسئلة الإجراءات الجامعية في الجزائر اعتمادًا على الوثائق الرسمية فقط، "
        "وأذكر مصادري دائمًا. لا أعوّض إدارتك: تحقّق من المواعيد لدى كليتك.",
        "en": "I'm Dalili. I answer questions about university procedures in Algeria using official "
        "documents only, and I always show my sources. I don't replace your administration: "
        "check dates with your faculty.",
    },
    "off_topic": {
        "fr": "Je ne réponds qu'aux questions sur les démarches universitaires : inscription, examens, "
        "recours, discipline, bourses, mémoire de master, plateforme e-learning.",
        "ar": "أجيب فقط عن الأسئلة المتعلقة بالإجراءات الجامعية: التسجيل، الامتحانات، الطعون، "
        "الانضباط، المنح، مذكرة الماستر، منصة التعليم الإلكتروني.",
        "en": "I only answer questions about university procedures: registration, exams, appeals, "
        "discipline, scholarships, master's thesis and the e-learning platform.",
    },
    "not_found": {
        "fr": "Je n'ai pas trouvé cette information dans les documents officiels disponibles. "
        "Renseignez-vous auprès de votre faculté.",
        "ar": "لم أجد هذه المعلومة في الوثائق الرسمية المتاحة. استفسر لدى كليتك.",
        "en": "I could not find this in the available official documents. Please check with your faculty.",
    },
}


def tokens(text):
    """Lowercase words without accents or Arabic diacritics, with common Arabic letter variants unified."""
    text = unicodedata.normalize("NFKD", text.lower())
    text = "".join(c for c in text if not unicodedata.combining(c))
    text = text.replace("ة", "ه").replace("ى", "ي").replace("أ", "ا").replace("إ", "ا").replace("آ", "ا")
    return re.findall(r"\w+", text)


def small_talk(text):
    """Return "greeting", "thanks" or "about" for short social messages, else None."""
    words = tokens(text)
    if not words or len(words) > 6:
        return None
    joined = " ".join(words)
    if any(phrase in joined for phrase in ABOUT):
        return "about"
    if all(w in GREETINGS | THANKS | FILLER for w in words):
        return "thanks" if any(w in THANKS for w in words) else "greeting"
    return None


def reply(kind, lang):
    return REPLIES[kind].get(lang, REPLIES[kind]["fr"])
