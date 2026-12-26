"""Build small offline EN/ES -> RU dictionaries from Kaikki's ruwiktionary JSONL.
Usage from flutter_app: python tool/make_lexicon.py path/to/raw-wiktextract-data.jsonl.gz
See assets/learn/CREDITS.txt for attribution. No network access at build time.
"""
import gzip
import json
from pathlib import Path
import re
import sys
import unicodedata

def normalize(word):
    word = unicodedata.normalize("NFC", word).strip().lower().replace("’", "'")
    return word if re.fullmatch("[a-záéíóúüñ]+(?:['-][a-záéíóúüñ]+)*", word) else ""

def glosses(entry):
    for sense in entry.get("senses", []):
        if set(sense.get("tags", [])) & {"archaic", "obsolete", "rare", "form-of", "historical"}:
            continue
        for value in sense.get("glosses", []):
            value = value.split("◆")[0].split(";")[0].strip()
            value = re.sub(r"^(?:[а-яё]{1,10}\.\s*)+", "", value)
            value = re.sub(r"\s+", " ", value).strip(" ,.:")
            if re.match(r"(?i)^(?:форма |сокращение |аббревиатура |то же,? что|вариант |причастие |множественное число |устар|прошедшее время)", value):
                continue
            if 1 < len(value) <= 65 and re.search("[а-яё]", value) and "http" not in value:
                yield value

def build(path):
    words = {"en": {}, "es": {}}
    with (gzip.open if path.suffix == ".gz" else open)(path, "rb") as src:
        for raw in src:
            entry = json.loads(raw)
            lang = entry.get("lang_code")
            if lang not in words or entry.get("pos") in {"name","prefix","suffix","character","symbol","abbrev","letter"}:
                continue
            word = normalize(entry["word"])
            if not word or len(word) > 36 or not entry["word"].islower():
                continue
            values = list(glosses(entry))
            if not values:
                continue
            translations, forms = words[lang].setdefault(word, ([],set()))
            for value in values:
                if value not in translations and len(translations) < 2:
                    translations.append(value)
            for item in entry.get("forms", []):
                form = normalize(item["form"])
                if form and word != form and len(form) <= 36:
                    forms.add(form)
    for lang, data in words.items():
        assert len(data) > 5000
        taken = set(data)
        with Path(f"assets/learn/{lang}.tsv").open("w", encoding="utf8", newline="\n") as out:
            for key,(values,forms) in sorted(data.items()):
                forms = sorted(forms - taken)
                taken.update(forms)
                out.write("\t".join([key," · ".join(values),*forms])+"\n")
        print(lang, len(data), "headwords,",len(taken),"keys")

if __name__ == "__main__":
    build(Path(sys.argv[1]))
