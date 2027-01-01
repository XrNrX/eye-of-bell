"""Collects every word the player can read into one markdown file, docs/game_text.md, by where it is kept.

It only reads the game's files: to change a line, change it where it lives (each section says where) and run this again.

    python tools/text/gen_game_text.py
"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STRING = re.compile(r'"((?:[^"\\]|\\.)*)"')
NOT_SHOWN = re.compile(r"push_warning|push_error|print\(|printerr|assert\(|preload\(|@export|node_path|get_node")
LEVELS = [("floor_1", "Floor 1"), ("demo_basic", "Basic Demo"), ("demo_1", "Demo Level"), ("sump", "The Sump"), ("estate", "Estate"), ("camp_zone", "The camp room")]
out = []


def clean(text):
    return text.replace('\\"', '"').replace("\\n", " / ").replace("\n", " / ").replace("\\t", " ").replace("|", "\\|").strip()


def table(head, rows):
    out.append("| " + " | ".join(head) + " |")
    out.append("|" + "---|" * len(head))
    out.extend("| " + " | ".join(clean(str(c)) for c in r) + " |" for r in rows)
    out.append("")


def section(title, where):
    out.extend([f"## {title}", "", f"Kept in `{where}`.", ""])


def resources(folder):
    for p in sorted((ROOT / "data" / folder).glob("*.tres")):
        body = p.read_text(encoding="utf-8").split("[resource]")[-1]
        yield dict(re.findall(r'^(\w+) = "((?:[^"\\]|\\.)*)"', body, re.M | re.S)), body


def data_sections():
    section("Heroes", "data/party/")
    table(["Class", "Hero", "Summary"], [(f.get("display_name", ""), f.get("hero_name", ""), f.get("summary", "")) for f, _ in resources("party")])
    section("Items", "data/items/")
    rows = []
    for f, _ in resources("items"):
        legend = " ".join(f[k] for k in ("legend_blurb", "legend_power", "legend_price") if k in f)
        rows.append((f.get("display_name", ""), " ".join(x for x in (f.get("does", ""), legend) if x)))
    table(["Name", "What it says"], sorted(rows))
    section("Spells, songs and abilities", "data/spells/")
    table(["Name"], sorted({(f.get("display_name", ""),) for f, _ in resources("spells")}))
    section("Perks", "data/perks/")
    table(["Name", "What it does", "The hero says"], sorted((f.get("display_name", ""), f.get("text", ""), f.get("quote", "")) for f, _ in resources("perks")))
    section("Monsters", "data/monsters/")
    rows = []
    for f, body in resources("monsters"):
        rows.append((f.get("display_name", ""), " ".join(re.findall(r'"message": "((?:[^"\\]|\\.)*)"', body))))
    table(["Name", "Special message"], sorted(rows))
    section("Statuses", "data/statuses/")
    table(["Name", "Messages"], [(f.get("display_name", ""), " / ".join(v for k, v in f.items() if k.endswith("message"))) for f, _ in resources("statuses")])


def when(line):
    bits = [f"{k}: {line[k]}" for k in ("about", "actor", "target", "holding", "with", "flag", "slipped", "alone", "in_fight") if k in line]
    bits += [f"{k}: {v}" for k, v in line.get("if", {}).items()]
    return ", ".join(bits)


def banter():
    section("Banter", "data/banter.json")
    out.extend(["`{name}` is the speaker, `{actor}` and `{target}` the heroes it is about. An indented arrow is a reply.", ""])
    for event, entry in json.loads((ROOT / "data/banter.json").read_text(encoding="utf-8")).items():
        if not isinstance(entry, dict) or "lines" not in entry:
            continue
        rows = []
        for line in entry["lines"]:
            if line.get("before") or entry.get("before"):
                rows.append(("(narrator)", line.get("before") or entry.get("before"), ""))
            rows.append((line.get("speaker", ""), line.get("text", ""), when(line)))
            replies = line.get("reply", [])
            for r in replies if isinstance(replies, list) else [replies]:
                rows.append(("→ " + r.get("speaker", ""), r.get("text", ""), ""))
        out.extend([f"### {event}", ""])
        table(["Who", "Line", "When"], rows)


def code_lines(path):
    """The code of a script with its comments cut off: [(line number, code)]."""
    for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        bare = STRING.sub(lambda m: "_" * len(m.group(0)), line)
        yield n, line[:bare.index("#")] if "#" in bare else line


def levels():
    section("Level text: signs, puzzles and ambushes", "levels/")
    for name, title in LEVELS:
        path = ROOT / "levels" / f"{name}.gd"
        if not path.exists():
            continue
        code = "\n".join(c for _, c in code_lines(path))
        found = re.findall(r'"(?:text|hint|title)": "((?:[^"\\]|\\.)*)"', code)
        if found:
            out.extend([f"### {title}", ""])
            table(["Text"], [(t,) for t in found])


def shown(text):
    """Is this string from the code something to read, and not a path, a key or a name of something?"""
    if re.search(r"\.\.\w", text) or "res://" in text or "user://" in text or text.startswith(("/", ".", "_", "#")):
        return False
    words = re.sub(r"%[-+0-9.]*[a-zA-Z%]|\{\w*\}|\\n", " ", text)
    if not re.search(r"[A-Za-z]{2}", words):
        return False
    return bool(re.match(r"[A-Z+]|%|\{", text) and (" " in text.strip() or re.fullmatch(r"[A-Z][A-Z '!?.:+-]{2,}", text)) or re.search(r"[a-z] [a-z].*[.!?]$", text))


def code():
    section("Messages, menus and tips", "scripts/")
    out.extend(["Found by a search, so a stray label may be missing or extra. `%s` and `%d` are filled in by the game (a name, a number).", ""])
    for path in sorted((ROOT / "scripts").rglob("*.gd")):
        if "debug" in path.parts:
            continue
        rows, seen = [], set()
        for n, c in code_lines(path):
            if NOT_SHOWN.search(c):
                continue
            for text in STRING.findall(c):
                if shown(text) and text not in seen:
                    seen.add(text)
                    rows.append((n, text))
        if rows:
            out.extend([f"### {path.relative_to(ROOT / 'scripts').as_posix()}", ""])
            table(["Line", "Text"], rows)


if __name__ == "__main__":
    out.extend(["# Eye of Bell: all the game's text", "", "Made by `python tools/text/gen_game_text.py`: do not edit it here, the next run writes over it. Change a line where it is kept, as each section says.",
                "Debug tools and the test room are left out. A ` / ` is a new line on the screen.", ""])
    data_sections()
    banter()
    levels()
    code()
    path = ROOT / "docs" / "game_text.md"
    path.write_text("\n".join(out), encoding="utf-8", newline="\n")
    print(path.relative_to(ROOT), len(out), "lines", sum(len(o.split()) for o in out), "words")
