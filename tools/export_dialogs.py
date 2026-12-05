"""Dumps every player-facing line from data/*.json into one editable file: design/DIALOGUES_ALL.md.
Format: '### id · Кто' heads a block, '- [expr] text' is a spoken page ('[expr, герой: x]' = hero's face), '> text -> target' is a choice.
Keep the heads, '- ' and '> ' prefixes so the file can be read back later."""
import json, sys
root = sys.argv[1] if len(sys.argv) > 1 else "."


def load(n):
    with open(f"{root}/data/{n}.json", encoding="utf-8") as f:
        return json.load(f)


story, enemies, wings, endings, events, books = (load(n) for n in ("story", "enemies", "wings", "endings", "events", "books"))
out = []
w = out.append


def lines(items, prefix="- "):
    for t in items:
        w(prefix + str(t).replace("\n", " / "))


def scene_block(sid, sc):
    w(f"### {sid} · {sc['title']}")
    for p in sc["pages"]:
        hero = p.get("hero", sc.get("hero", "neutral"))
        face = p.get("expr", "neutral") + ("" if hero == "neutral" else f", герой: {hero}")
        w(f"- [{face}] {p['text']}")
    for c in sc["choices"]:
        tail = []
        if c.get("action") == "scene":
            tail.append(f"-> {c['data']}")
        elif c.get("action"):
            tail.append(f"-> {c['action']}" + (f" ({c['opening']})" if c.get("opening") else ""))
        if c.get("branch"):
            tail.append(f"[ветка {c['branch']}]")
        if c.get("once"):
            tail.append("[один раз]")
        w(f"> {c['text']}" + ("   " + " ".join(tail) if tail else ""))
    w("")


w("# Все тексты игры")
w("Выгрузка из `data/` (`tools/export_dialogs.py`). Правь текст как хочешь.")
w("Чтобы правки можно было перенести обратно в игру, не меняй заголовки `###`, префиксы `- ` (реплика) и `> ` (выбор),")
w("а также хвосты `-> ...` у выборов. `[neutral]`, `[amused]`, `[worried]`, `[angry]` это выражение портрета.")
w("")

scenes = story["scenes"]
GUARD = ["rook_archivist", "bishop_commentator", "knight_heretic", "queen_censor", "librarian"]
w("## 1. Вступление (Флюгер)")
w("")
for sid, sc in scenes.items():
    if sid.startswith("intro"):
        scene_block(sid, sc)

w("## 2. Хранители")
w("")
for eid in GUARD:
    e = enemies[eid]
    w(f"## {e['name']}")
    w(f"### {eid}.intro · описание на карте")
    lines([e.get("intro", "")])
    if e.get("defeat"):
        w(f"### {eid}.defeat · описание после победы")
        lines([e["defeat"]])
    w("")
    order = [f"{eid}_intro"] + [f"{eid}_arg{i}" for i in (1, 2, 3)] + [f"{eid}_phase"] + [f"{eid}_phase{i}" for i in (1, 2, 3)] + [f"{eid}_defeat"]
    for sid in order:
        if sid in scenes:
            scene_block(sid, scenes[sid])
    ft = story.get("fight_talk", {}).get(eid, {})
    if ft:
        short = e["name"].split()[-1] if eid == "librarian" else e["name"].split()[0]
        w(f"### {eid}.fight · реплики в бою (по очереди на каждый приём)")
        for key, items in ft.items():
            for it in items:
                if isinstance(it, dict):
                    w(f"- [{key}] Пешка: {it['hero']}")
                    w(f"- [{key}] {short}: {it['boss']}")
                else:
                    w(f"- [{key}] {short}: {it}")
        w("")

w("## 3. Флюгер: обучение и между крыльями")
w("")
for key, items in story["tutorial"].items():
    w(f"### tutorial.{key}")
    for p in items:
        w(f"- [{p.get('expr', 'neutral')}] {p['text']}")
    w("")
w("### Флюгер в бою (ветер)")
for key, items in story["flyuger"].items():
    w(f"### flyuger.{key}")
    lines(items)
w("")

w("## 4. Рядовые враги")
w("")
for eid, e in enemies.items():
    if e.get("boss"):
        continue
    w(f"### {eid}.intro · {e['name']}")
    lines([e.get("intro", "")])
w("")
for key, items in story["theses"].items():
    w(f"### theses.{key} · тезисы ({'общие темы' if key == 'common' else 'политика крыла ' + key[-1]})")
    lines(items)
w("### enemy_lost · реплика проигравшего врага")
lines(story["enemy_lost"])
w("")

w("## 5. Сюжетные окна")
w("")
for i, wd in enumerate(wings["wings"], 1):
    w(f"### wing{i} · {wd.get('name', '')}")
    lines([wd.get("intro", "")])
for key in ("black_hall",):
    st = story[key]
    w(f"### {key} · {st.get('title', '')}")
    lines([st.get("text", "")])
w("### defeat · поражение")
lines([story["defeat"]])
for eid, ev in events.items():
    w(f"### event.{eid} · {ev.get('title', '')}")
    lines([ev.get("text", "")])
w("")

w("## 6. Концовки")
w("")
def beats(items):
    for x in items:
        who = {"": "рассказчик", "hero": "герой", "librarian": "Разиэль", "flyuger": "Флюгер"}.get(x.get("who", ""), x.get("who"))
        fx = f" {{{x['fx']}}}" if x.get("fx") else ""
        w(f"- [{who}, {x.get('expr', 'neutral')}]{fx} {x['text']}")


w("### ending.finale_win (общее начало победы)")
beats(story.get("finale_win", []))
for b, ed in endings.items():
    w(f"### ending.{b}.win · «{ed.get('win_title', '')}»")
    beats(ed["win"])
    w(f"### ending.{b}.lose · «{ed.get('lose_title', '')}»")
    beats(ed["lose"])
ds = story.get("defeat_scene", {})
w(f"### ending.defeat (поражение до финала) · «{ds.get('title', '')}»")
beats(ds.get("beats", []))
w("")

w("## 7. Короткие реплики в бою")
w("")
for key, items in story["barks"].items():
    w(f"### barks.{key}")
    lines(items)
for key, t in story.get("hints", {}).items():
    w(f"### hints.{key}")
    lines([t] if isinstance(t, str) else t)
w("### nonsense · бессмыслица из мусорных книг")
lines(story["nonsense"])
w("")

w("## 8. Цитаты книг")
w("")
for bid, b in books.items():
    w(f"### book.{bid} · «{b['name']}», {b.get('author', '')}")
    lines(b.get("lines", []))
w("")

with open(f"{root}/design/DIALOGUES_ALL.md", "w", encoding="utf-8") as f:
    f.write("\n".join(out))
print(len(out), "lines")
