"""Шаг 2. 3D-модель через Tripo из картинки art_work/<имя>/image.png.

    python3 tools/gen_model.py <имя>                    # предмет: low-poly модель с раскраской
    python3 tools/gen_model.py <имя> --rig              # персонаж: модель + скелет
    python3 tools/gen_model.py <имя> --rig --anims idle walk run
    python3 tools/gen_model.py --balance                # сколько осталось на счету

Результат: art_work/<имя>/raw.glb и raw_preview.webp (как модель видит сам Tripo).
Tripo стоит денег за каждую удачную задачу: скрипт печатает цену и остаток.
Файлы на сервере Tripo живут 7 дней, поэтому всё сразу скачивается.
"""
import argparse
import json
import os
import sys
import time
import uuid

from _env import download, http, key, workdir

BASE = "https://openapi.tripo3d.ai/v3"
MODEL = "P1-20260311"       # Smart Mesh (серия P): чистая low-poly сетка. Гранёность задаёт --faces
RIG_MODEL = "v3.0-20260909"  # скелет для двуногих, под него работают preset:idle / walk / run
ANIMS = ["idle", "walk", "run", "jump", "climb", "dive", "slash", "shoot", "hurt", "fall", "turn"]


def auth():
    return {"Authorization": f"Bearer {key('TRIPO_API_KEY')}"}


def balance():
    d = http("GET", f"{BASE}/account/balance", auth())["data"]
    return float(d["balance"])


def upload(path):
    """multipart/form-data руками, чтобы не тянуть requests."""
    ext = os.path.splitext(path)[1].lower()
    if ext not in (".png", ".jpg", ".jpeg"):
        raise SystemExit("Tripo принимает только PNG и JPEG.")
    ctype = "image/png" if ext == ".png" else "image/jpeg"
    bnd = uuid.uuid4().hex
    body = (f"--{bnd}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"image{ext}\"\r\n"
            f"Content-Type: {ctype}\r\n\r\n").encode() + open(path, "rb").read() + f"\r\n--{bnd}--\r\n".encode()
    r = http("POST", f"{BASE}/files", {**auth(), "Content-Type": f"multipart/form-data; boundary={bnd}"}, raw=body)
    return r["data"]["file_token"]


def run(path, body, what, timeout=1200):
    """Создать задачу, дождаться, вернуть её данные."""
    r = http("POST", f"{BASE}{path}", auth(), body)
    if r.get("code") != 0:
        raise SystemExit(f"Tripo отказал ({what}): {json.dumps(r)[:600]}")
    tid = r["data"]["task_id"]
    print(f"{what}: задача {tid}", flush=True)
    t0, last = time.time(), -1
    while True:
        t = http("GET", f"{BASE}/tasks/{tid}", auth())["data"]
        s = t.get("status")
        if s == "success":
            print(f"{what}: готово за {int(time.time() - t0)} с, цена {t.get('credits_consumed', '?')} кредитов", flush=True)
            return t
        if s in ("failed", "cancelled", "banned", "expired"):
            raise SystemExit(f"{what}: {s}. {t.get('error_message', '')} (за неудачу деньги не списываются)")
        if t.get("progress", 0) != last:
            last = t.get("progress", 0)
            print(f"{what}: {last}%", flush=True)
        if time.time() - t0 > timeout:
            raise SystemExit(f"{what}: нет ответа за {timeout} с, задача {tid}")
        time.sleep(4)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("name", nargs="?", help="имя ассета, как в gen_image.py")
    ap.add_argument("--image", help="другая картинка вместо art_work/<имя>/image.png")
    ap.add_argument("--faces", type=int, default=1200, help="потолок числа граней: предмет 300–800, персонаж 1000–1500")
    ap.add_argument("--rig", action="store_true", help="добавить скелет (только двуногий персонаж в T-позе)")
    ap.add_argument("--anims", nargs="*", default=[], help=f"готовые анимации, до 5 штук из: {' '.join(ANIMS)}")
    ap.add_argument("--balance", action="store_true")
    ap.add_argument("--reuse", action="store_true",
                    help="не генерировать модель заново: взять задачу модели из art_work/<имя>/model.json (для --rig/--anims)")
    a = ap.parse_args()

    start = balance()
    if a.balance or not a.name:
        print(f"На счету Tripo: {start:.0f} кредитов (${start / 100:.2f})")
        return
    for n in a.anims:
        if n not in ANIMS:
            raise SystemExit(f"Нет анимации «{n}». Есть: {' '.join(ANIMS)}")
    if len(a.anims) > 5:
        raise SystemExit("За один раз не больше 5 анимаций.")
    out = workdir(a.name)
    image = a.image or os.path.join(out, "image.png")
    if not os.path.exists(image):
        raise SystemExit(f"Нет картинки {image}. Сначала tools/gen_image.py.")

    if a.reuse:
        prev = json.load(open(os.path.join(out, "model.json")))
        task = {"task_id": prev["model_task"], "output": {}, "credits_consumed": 0}
        print("Модель: беру готовую задачу", task["task_id"], flush=True)
    else:
        task = run("/generation/image-to-model", {
            "input": upload(image),
            "model": MODEL,
            "face_limit": a.faces,
            "texture": True,
            "pbr": False,                 # карты нормалей и металла не нужны: стиль плоский
            "texture_quality": "standard",
        }, "Модель")
    log = {"model_task": task["task_id"], "faces": a.faces}
    spent = float(task.get("credits_consumed") or 0)
    final = task
    if task["output"].get("rendered_image_url"):
        download(task["output"]["rendered_image_url"], os.path.join(out, "raw_preview.webp"))

    if a.rig or a.anims:
        final = run("/animations/rig", {
            "input": task["task_id"], "model": RIG_MODEL, "rig_type": "biped", "spec": "mixamo", "out_format": "glb",
        }, "Скелет")
        log["rig_task"] = final["task_id"]
        spent += float(final.get("credits_consumed") or 0)
        if a.anims:
            body = {"input": final["task_id"], "out_format": "glb", "animate_in_place": True}
            if len(a.anims) == 1:
                body["animation"] = f"preset:{a.anims[0]}"
            else:
                body["animations"] = [f"preset:{n}" for n in a.anims]
            final = run("/animations/retarget", body, "Анимации")
            log["anim_task"] = final["task_id"]
            spent += float(final.get("credits_consumed") or 0)

    o = final["output"]
    url = o.get("model_url") or o.get("model") or o.get("pbr_model_url") or o.get("base_model_url")
    if not url:
        raise SystemExit(f"В ответе Tripo нет ссылки на модель: {json.dumps(o)[:400]}")
    path = download(url, os.path.join(out, "raw.glb"))
    end = balance()
    if not spent:  # the task did not report its price: fall back to the balance difference
        spent = start - end
    log["credits"] = round(spent, 2)
    json.dump(log, open(os.path.join(out, "model.json"), "w"), indent=1)
    with open(os.path.join(os.path.dirname(out), "budget.md"), "a", encoding="utf-8") as f:
        what = "model" + (" + rig" if a.rig or a.anims else "") + (f" + anims {' '.join(a.anims)}" if a.anims else "")
        f.write(f"| {time.strftime('%Y-%m-%d %H:%M')} | Tripo | {MODEL} faces {a.faces} | {a.name} | {what} | "
                f"{spent:.0f} credits (${spent / 100:.2f}) | {os.environ.get('BUDGET_AGENT', 'art')} |\n")
    print(f"Готово: {os.path.relpath(path)}. Потрачено {start - end:.0f} кредитов, осталось {end:.0f} (${end / 100:.2f}).")
    print("Дальше: python3 tools/postprocess.py", a.name)


if __name__ == "__main__":
    sys.exit(main())
