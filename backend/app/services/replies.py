import random

NO_INFO = [
    "I couldn't find this in your uploaded documents.",
    "Your files don't seem to cover this. Try asking about something they include.",
    "I searched your documents, but found nothing that answers this.",
    "That detail isn't in your notes. If it's in another file, upload it and ask again.",
    "Your documents don't give me enough to answer this one.",
]

class NoInfo(str):
    pass

def vary(answer):
    text = str(answer).strip().strip('"')
    if text.startswith("I don't have enough information") and len(text) < 120:
        return NoInfo(random.choice(NO_INFO))
    return answer
