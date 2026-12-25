#!/usr/bin/env python3
"""Builds the emoji panel's index files from Unicode's data and Hex's chat words.

Sources:
- emoji-test.txt 18.0 (Unicode License v3): the emoji, their order, groups, versions
  and skin tones
- CLDR 49 annotations and annotationsDerived (Unicode License v3): names and keywords
  in English, Norwegian, Spanish, German and Romanian
- scripts/emoji-aliases-<lang>.txt (Hex's own): chat words such as "congrats" and "bday";
  English's join every language's index
- scripts/emoji-lookalikes-ro.txt (Hex's own): words that name an emoji in Romanian or in
  English and mean something else in the other

    scripts/build-emoji-data.py [--sources DIR] [--no-aliases] [--out DIR]

With --sources, reads emoji-test.txt, ann-<cldr>.xml and der-<cldr>.xml from DIR
instead of downloading them. Writes HEXShared/FullKeyboard/Emoji/emoji-index-<lang>.txt:
one file per keyboard layout, its language's words with English's beside them,
already folded, weighted and sorted, so the keyboard only reads it into flat buffers.

Folding (must match EmojiText.fold in Swift): NFD, drop combining marks, lowercase,
curly apostrophes made straight.
"""

import argparse
import hashlib
import math
import pathlib
import re
import sys
import unicodedata
import urllib.request
import xml.etree.ElementTree as ET

EMOJI_TEST_URL = "https://www.unicode.org/Public/18.0.0/emoji/emoji-test.txt"
EMOJI_TEST_SHA256 = "8f3735cda1f92a779d78af67cf86066bb1f07143dc22f2ac29394d9bc57ab21a"
CLDR_TAG = "release-49"
CLDR_BASE = f"https://raw.githubusercontent.com/unicode-org/cldr/{CLDR_TAG}/common"
# Hex's keyboard layouts; CLDR files Norwegian Bokmål under "no".
LANGUAGES = {"en": "en", "nb": "no", "es": "es", "de": "de", "ro": "ro"}
HERE = pathlib.Path(__file__).resolve().parent

# The panel's categories, in the order its bar shows them.
CATEGORIES = {
    "Smileys & Emotion": 0,
    "People & Body": 0,
    "Animals & Nature": 1,
    "Food & Drink": 2,
    "Activities": 3,
    "Travel & Places": 4,
    "Objects": 5,
    "Symbols": 6,
    "Flags": 7,
}
TONES = [0x1F3FB, 0x1F3FC, 0x1F3FD, 0x1F3FE, 0x1F3FF]
LINE = re.compile(r"^([0-9A-F ]+?)\s*;\s*([\w-]+)\s*#\s*\S+\s+E(\d+\.\d+)\s+(.+)$")

# Words too common to say anything about an emoji, in the four layouts' languages.
# The keyboard reads this list from the index, so it lives only here.
STOPWORDS = """
a an the i im me my mine you your youre we our us it its is are was were be been being am
to of in on at for with and or but so just this that these those have has had do does did
will would can could should shall not all some any about from by up out if then than too
very really get got he she they them his her their what when where how who why there here
now again into onto over as also still let lets gonna wanna dont cant ll ve re much more
most one ones other off such only own same both each few s t d m
og jeg du det er en et ei som pa til med har av ikke vi de den seg for om fra var men sa kan skal
el la los las un una y o que de del en es por con para lo se su al mi tu yo muy ya
der die das und ist ich nicht ein eine zu mit sich auf fur dem den im es wir ihr sie aber auch so
""".split()
# Romanian's, only in its own index: the other four share the list above.
ROMANIAN_STOPWORDS = """
ale am ar are as asa asta astea asta atat au ba ca cam care ce cea cel cei cele cine cu cum da daca dar de deci
deja din doar dupa ea ei el eu fara fi fie fost foarte iar ii il imi in inca isi iti la le lui mai mea mei mele meu
mi mult multa ne nici noi noua nu numai o ori pai pana pe pentru prin sa sau se si spre sub sunt sunteti suntem ta tai
tale tau te ti toata toate tot toti tu un una unde unei unor unui va vei veti voi vom vor vreau
""".split()
RULES = ("never", "en", "ro", "spelled")


def fold(text):
    text = unicodedata.normalize("NFD", text.replace("’", "'"))
    return "".join(c for c in text if not unicodedata.combining(c)).lower()


def words(text):
    """Folded words: letters and digits, an apostrophe's tail dropped ("that's" -> "that")."""
    out = []
    for part in re.split(r"[^\w']+|_", fold(text)):
        head = part.split("'", 1)[0]
        if head:
            out.append(head)
    return out


def fetch(url):
    with urllib.request.urlopen(url, timeout=60) as response:
        return response.read()


def read_sources(folder):
    if folder:
        test = (folder / "emoji-test.txt").read_bytes()
        ann = {lang: (folder / f"ann-{cldr}.xml").read_bytes() for lang, cldr in LANGUAGES.items()}
        der = {lang: (folder / f"der-{cldr}.xml").read_bytes() for lang, cldr in LANGUAGES.items()}
    else:
        test = fetch(EMOJI_TEST_URL)
        ann = {lang: fetch(f"{CLDR_BASE}/annotations/{cldr}.xml") for lang, cldr in LANGUAGES.items()}
        der = {lang: fetch(f"{CLDR_BASE}/annotationsDerived/{cldr}.xml") for lang, cldr in LANGUAGES.items()}
    digest = hashlib.sha256(test).hexdigest()
    if digest != EMOJI_TEST_SHA256:
        sys.exit(f"emoji-test.txt changed: {digest}")
    return test.decode("utf-8"), ann, der


def parse_emoji(text):
    """Fully-qualified emoji in file order, skin tone variants folded into their base."""
    group = ""
    bases = []  # [codepoints, group, version, name, tones]
    by_key = {}
    variants = []
    for raw in text.splitlines():
        if raw.startswith("# group:"):
            group = raw.split(":", 1)[1].strip()
            continue
        match = LINE.match(raw)
        if not match or match.group(2) != "fully-qualified" or group == "Component":
            continue
        points = tuple(int(p, 16) for p in match.group(1).split())
        tones = [p for p in points if p in TONES]
        if tones:
            variants.append((points, tones))
            continue
        key = tuple(p for p in points if p != 0xFE0F)
        by_key[key] = len(bases)
        bases.append([points, group, match.group(3), match.group(4), [None] * 5])
    for points, tones in variants:
        # One tone for everyone in it: the picker offers five.
        if len(set(tones)) != 1:
            continue
        key = tuple(p for p in points if p not in TONES and p != 0xFE0F)
        index = by_key.get(key)
        if index is None:
            continue
        slot = TONES.index(tones[0])
        if bases[index][4][slot] is None:
            bases[index][4][slot] = points
    return bases


def read_lookalikes(path):
    """Each rule's words; "spelled" keeps the marks, by the word they fold to."""
    found = {rule: set() for rule in RULES}
    for raw in path.read_text(encoding="utf-8").splitlines():
        if raw and not raw.startswith("#"):
            rule, listed = raw.split(":", 1)
            found[rule].update(listed.split())
    return found


def read_aliases(path, position):
    aliases = []
    for raw in path.read_text(encoding="utf-8").splitlines():
        if raw and not raw.startswith("#"):
            word, targets = raw.split("\t")
            aliases.append((word, [position[e] for e in targets.split(" ") if e in position]))
    return aliases


def to_string(points):
    return "".join(chr(p) for p in points)


def annotations(*sources):
    """CLDR names and keywords by emoji (FE0F removed); the first source wins."""
    names = {}
    keywords = {}
    for source in sources:
        root = ET.fromstring(source)
        for node in root.iter("annotation"):
            emoji = node.get("cp", "").replace("️", "")
            text = (node.text or "").strip()
            if not emoji or not text:
                continue
            if node.get("type") == "tts":
                names.setdefault(emoji, text)
            else:
                keywords.setdefault(emoji, [k.strip() for k in text.split("|") if k.strip()])
    return {e: (names.get(e, ""), keywords.get(e, [])) for e in set(names) | set(keywords)}


def family(name):
    """'man running', 'woman running' and 'person running facing right' are one family."""
    name = name.split(":", 1)[0]
    if name.endswith(" facing right"):
        name = name[: -len(" facing right")]
    for prefix in ("man ", "woman ", "person ", "men ", "women ", "people "):
        if name.startswith(prefix):
            return name[len(prefix):]
    return name


class Index:
    def __init__(self, count, stopwords):
        self.stopwords = stopwords
        self.words = {}  # key -> {entry: weight}
        self.phrases = {}
        self.alias_keys = set()
        self.whole_names = set()  # (word, entry): the word is the emoji's whole name
        self.search_names = [[] for _ in range(count)]
        self.search_keywords = [[] for _ in range(count)]

    def _add(self, table, key, entry, weight):
        hits = table.setdefault(key, {})
        hits[entry] = max(hits.get(entry, 0), weight)

    def name(self, text, entry, scale):
        parts = words(text)
        for part in parts:
            if part not in self.search_names[entry]:
                self.search_names[entry].append(part)
        content = [p for p in parts if p not in self.stopwords and len(p) >= 2]
        # A one-word name ("pizza") is the strongest match there is.
        weight = 1.0 if len(content) <= 1 else 0.75
        if len(content) == 1:
            self.whole_names.add((content[0], entry))
        for part in content:
            self._add(self.words, part, entry, weight * scale)
        if 1 < len(parts) <= 4:
            self._add(self.phrases, " ".join(parts), entry, 0.95 * scale)

    def keyword(self, text, entry, scale):
        parts = words(text)
        for part in parts:
            if part not in self.search_keywords[entry] and part not in self.search_names[entry]:
                self.search_keywords[entry].append(part)
        content = [p for p in parts if p not in self.stopwords and len(p) >= 2]
        if len(parts) > 1:
            if len(parts) <= 4:
                self._add(self.phrases, " ".join(parts), entry, 0.85 * scale)
            for part in content:
                self._add(self.words, part, entry, 0.3 * scale)
        else:
            for part in content:
                self._add(self.words, part, entry, 0.6 * scale)

    def alias(self, text, entries):
        """Hex's chat words: the first emoji listed is the best answer."""
        parts = words(text)
        if not parts:
            return
        key = " ".join(parts)
        self.alias_keys.add(key)
        table = self.words if len(parts) == 1 else self.phrases
        for rank, entry in enumerate(entries):
            self._add(table, key, entry, max(0.9, 1.2 - 0.1 * rank))

    def finish(self, table):
        """A word that names many emoji ("face", "hand") says little about any one of them,
        except the one it is the whole name of ("fuego" names 🔥 and is a keyword of ❤️‍🔥)."""
        out = []
        for key in sorted(table):
            hits = table[key]
            factor = 1.0
            if key not in self.alias_keys:
                factor = 1 / (1 + 0.5 * math.log2(max(1.0, len(hits) / 2)))
            weighed = {entry: weight * (1.0 if (key, entry) in self.whole_names else factor) for entry, weight in hits.items()}
            ranked = sorted(weighed.items(), key=lambda item: (-item[1], item[0]))
            out.append((key, ranked))
        return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--sources", type=pathlib.Path)
    parser.add_argument("--no-aliases", action="store_true", help="CLDR words only, for measuring")
    parser.add_argument("--out", type=pathlib.Path, default=HERE.parent / "HEXShared" / "FullKeyboard" / "Emoji")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)

    test, ann, der = read_sources(args.sources)
    bases = parse_emoji(test)
    ordered = [b for _, b in sorted(enumerate(bases), key=lambda item: (CATEGORIES[item[1][1]], item[0]))]
    position = {to_string(b[0]): i for i, b in enumerate(ordered)}
    tables = {lang: annotations(ann[lang], der[lang]) for lang in LANGUAGES}
    aliases = {}
    if not args.no_aliases:
        aliases = {lang: read_aliases(HERE / f"emoji-aliases-{lang}.txt", position) for lang in ("en", "ro")}
    lookalikes = read_lookalikes(HERE / "emoji-lookalikes-ro.txt")

    families = {}
    for lang in LANGUAGES:
        langs = [lang] if lang == "en" else [lang, "en"]
        stopwords = STOPWORDS
        if lang == "ro":
            stopwords = list(dict.fromkeys(STOPWORDS + ROMANIAN_STOPWORDS))
        index = Index(len(ordered), set(stopwords))
        english_names = []
        for i, (points, _, _, test_name, _) in enumerate(ordered):
            emoji = to_string(points)
            for rank, source in enumerate(langs):
                # English beside another layout counts a little less than the layout's own words,
                # except beside Romanian, whose keyboard types both languages alike.
                scale = 1.0 if rank == 0 or lang == "ro" else 0.85
                name, keywords = tables[source].get(emoji.replace("️", ""), ("", []))
                if source == "en":
                    english_names.append(name or test_name)
                    name = name or test_name
                # A flag's name ("flag: Japan") also gives its place as a keyword.
                if ":" in name and "\U0001F1E6" <= emoji[0] <= "\U0001F1FF":
                    keywords = keywords + [name.split(":", 1)[1].strip()]
                index.name(name, i, scale)
                for keyword in keywords:
                    index.keyword(keyword, i, scale)
        if lang == "ro":
            # Search still finds them: it reads each emoji's own words.
            for word in lookalikes["never"]:
                index.words.pop(word, None)
        for source in langs:
            for word, entries in aliases.get(source, []):
                index.alias(word, entries)

        lines = [
            "# Generated by scripts/build-emoji-data.py; do not edit.\n",
            "# Unicode emoji-test.txt 18.0 and CLDR 49 (Unicode License v3, LICENSE-Unicode.txt),\n",
            f"# and Hex's own chat words (scripts/emoji-aliases-{'ro.txt, -' if lang == 'ro' else ''}en.txt).\n",
            "# S stopwords; E emoji, category, version, skin tones, family, name, search words\n",
            "# (name's | keywords'); W word, entry:weight...; P phrase, entry:weight...\n",
            "S\t" + " ".join(stopwords) + "\n",
        ]
        if lang == "ro":
            lines.insert(-1, "# L words of one of the two languages (en, ro) or only as spelled (EmojiLookalikes)\n")
            for rule in RULES[1:]:
                lines.append(f"L\t{rule}\t{' '.join(sorted(lookalikes[rule]))}\n")
        for i, (points, group, version, _, tones) in enumerate(ordered):
            name = english_names[i]
            family_id = families.setdefault(family(name), len(families))
            toned = " ".join(to_string(t) for t in tones) if all(tones) else ""
            search = " ".join(index.search_names[i]) + "|" + " ".join(index.search_keywords[i])
            lines.append(f"E\t{to_string(points)}\t{CATEGORIES[group]}\t{version}\t{toned}\t{family_id}\t{name}\t{search}\n")
        for tag, table in (("W", index.words), ("P", index.phrases)):
            for key, hits in index.finish(table):
                postings = ",".join(f"{entry}:{weight:.3f}" for entry, weight in hits)
                lines.append(f"{tag}\t{key}\t{postings}\n")
        path = args.out / f"emoji-index-{lang}.txt"
        path.write_text("".join(lines), encoding="utf-8")
        print(f"{path.name}: {len(ordered)} emoji, {len(index.words)} words, {len(index.phrases)} phrases, {path.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
