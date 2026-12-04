"""Шаг 1. Картинка через Higgsfield по концепт-артам из папки References.

    python3 tools/gen_image.py <имя> <вид> "<описание по-английски>"

Виды:
    character  персонаж в T-позе, вид спереди (исходник для 3D-модели)
    prop       предмет или постройка в три четверти (исходник для 3D-модели)
    sprite     иконка или спрайт для интерфейса (2D)
    free       без готовой стилевой приписки, только твой текст

Результат: art_work/<имя>/image.png. Картинку нужно посмотреть глазами до следующего шага.
Все концепт-арты из References уходят в запрос как образцы стиля, стилевая приписка добавляется сама.
"""
import argparse
import glob
import json
import os
import sys
import time

from _env import REFS, download, http, key, workdir

BASE = "https://api.higgsfield.ai"
ENDPOINT = "marketing-studio/image/flare"

STYLE = (
    "Match the art style of the attached reference images: a cozy Christmas toy world from a "
    "retro 3D game, chunky blocky shapes built from simple boxes and cylinders with hard faceted "
    "edges, carved painted wooden toy look, flat hand-painted colors without gradients. "
    "Color palette of the references: deep crimson red, warm wood brown, brass gold, cream, "
    "dusty violet-blue snow, dark plum."
)
CLEAN = (
    "Isolated on a plain flat light grey background, the whole subject fully inside the frame "
    "with a margin, centered. Flat even studio lighting from the front, no dramatic lighting, "
    "no glow, no rim light, no cast shadow on the floor, no snowfall, no particles, no scenery, "
    "no text, no interface, no frame."
)
KINDS = {
    "character": (
        "A single game character for 3D modelling: {desc}. Strict T-pose: standing straight, both "
        "arms stretched out horizontally to the sides, legs slightly apart, fingers together, "
        "looking forward. Exact front view, orthographic, no perspective. Empty hands, holding "
        "nothing, no props attached. " + STYLE + " " + CLEAN
    ),
    "prop": (
        "A single game object for 3D modelling: {desc}. Three-quarter view from slightly above so "
        "the front, one side and the top are visible. One object only, nothing around it. "
        + STYLE + " " + CLEAN
    ),
    "sprite": (
        "A single game interface icon: {desc}. One object, simple readable silhouette, "
        "three-quarter view. " + STYLE + " Isolated on a plain flat solid magenta (#FF00FF) "
        "background, the whole object inside the frame with a margin, no shadow, no text, no frame."
    ),
    "free": "{desc}",
}
ASPECT = {"character": "1:1", "prop": "1:1", "sprite": "1:1", "free": "16:9"}


def auth():
    return {"Authorization": f"Key {key('HF_API_KEY')}"}


def upload(path):
    """Загрузить локальную картинку и получить public_url для image_urls."""
    ext = os.path.splitext(path)[1].lower()
    ctype = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp"}[ext]
    up = http("POST", f"{BASE}/files/generate-upload-url", auth(), {"content_type": ctype})
    # На адрес хранилища ключ Higgsfield не отправляется, только выданные заголовки
    http("PUT", up["upload_url"], up["upload_headers"], raw=open(path, "rb").read())
    return up["public_url"]


def wait(status_url, timeout=900):
    t0, delay = time.time(), 3.0
    while True:
        st = http("GET", status_url, auth())
        if st.get("status") in ("completed", "failed", "nsfw", "canceled"):
            return st
        if time.time() - t0 > timeout:
            raise SystemExit(f"Higgsfield не ответил за {timeout} с, последний статус: {st.get('status')}")
        time.sleep(delay)
        delay = min(delay * 1.4, 10.0)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("name", help="имя ассета латиницей, например nutcracker")
    ap.add_argument("kind", choices=list(KINDS))
    ap.add_argument("desc", help="что нарисовать, по-английски")
    ap.add_argument("--refs", nargs="*", help="свои образцы вместо всех концепт-артов из References")
    ap.add_argument("--extra", nargs="*", default=[], help="добавить образцы к концепт-артам (например готовый персонаж)")
    ap.add_argument("--quality", default="medium", choices=["low", "medium", "high"])
    ap.add_argument("--resolution", default="1k", choices=["1k", "2k"])
    ap.add_argument("--aspect", help="соотношение сторон, по умолчанию по виду")
    a = ap.parse_args()

    refs = a.refs if a.refs is not None else sorted(
        p for p in glob.glob(os.path.join(REFS, "*")) if p.lower().endswith((".webp", ".png", ".jpg", ".jpeg")))
    refs += a.extra
    if not refs:
        raise SystemExit("В References нет картинок, образцов стиля нет.")
    out = workdir(a.name)
    prompt = KINDS[a.kind].format(desc=a.desc.strip().rstrip("."))
    print(f"Загружаю образцы: {len(refs)} шт.", flush=True)
    args = {
        "prompt": prompt,
        "image_urls": [upload(p) for p in refs],
        "resolution": a.resolution,
        "aspect_ratio": a.aspect or ASPECT[a.kind],
        "quality": a.quality,
        "enhance_prompt": False,
    }
    sub = http("POST", f"{BASE}/{ENDPOINT}", auth(), args)
    print("Задача отправлена:", sub.get("request_id"), flush=True)
    st = wait(sub.get("status_url") or f"{BASE}/requests/{sub['request_id']}/status")
    if st.get("status") != "completed":
        raise SystemExit(f"Картинка не получилась, статус {st.get('status')}: {json.dumps(st)[:600]}")
    url = st["images"][0]["url"]
    ext = os.path.splitext(url.split("?")[0])[1].lower() or ".png"
    raw = download(url, os.path.join(out, "image_src" + ext))
    final = os.path.join(out, "image.png")
    if ext == ".png":
        os.replace(raw, final)
    else:
        from PIL import Image
        Image.open(raw).convert("RGBA").save(final)
        os.remove(raw)
    json.dump({"request_id": sub.get("request_id"), "kind": a.kind, "desc": a.desc, "args": args},
              open(os.path.join(out, "image.json"), "w"), indent=1, ensure_ascii=False)
    print("Готово:", os.path.relpath(final), "— посмотри картинку, прежде чем идти дальше.")


if __name__ == "__main__":
    sys.exit(main())
