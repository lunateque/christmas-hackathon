"""Шаг 3. Постобработка под стиль игры: пикселизация текстур и общая палитра.

    python3 tools/postprocess.py <имя>              # art_work/<имя>/raw.glb   → assets/models/<имя>.glb
    python3 tools/postprocess.py <имя> --sprite     # art_work/<имя>/image.png → assets/textures/<имя>.png
    python3 tools/postprocess.py --in a.glb --out b.glb [--size 256]
    python3 tools/postprocess.py --swatch           # обновить образец палитры tools/palette.png

Что делает с моделью: цветную текстуру уменьшает до --size пикселей (крупный пиксель),
каждый пиксель заменяет ближайшим цветом из tools/palette.hex, карты нормалей, металла
и затенения выбрасывает, фильтр текстуры ставит «ближайший сосед», чтобы Godot не размывал.
Сетка, скелет и анимации не меняются.

Что делает со спрайтом: вырезает однотонный фон, обрезает по предмету, уменьшает до --size
и приводит к той же палитре.

Нужен Pillow: python3 -m pip install pillow
"""
import argparse
import io
import json
import os
import struct
import sys

try:
    from PIL import Image, ImageChops, ImageDraw
except ImportError:
    raise SystemExit("Нужен Pillow: python3 -m pip install pillow")

from _env import ROOT, WORK

PALETTE = os.path.join(ROOT, "tools", "palette.hex")
NEAREST, REPEAT = 9728, 10497


# ---------- палитра ----------

def load_palette(path=PALETTE):
    cols = []
    for line in open(path, encoding="utf-8"):
        h = line[1:7] if line.startswith("#") else ""
        if len(h) == 6:
            cols.append(tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)))
    if not cols:
        raise SystemExit(f"В {path} нет цветов.")
    pal = Image.new("P", (1, 1))
    flat = [c for col in cols for c in col]
    pal.putpalette(flat + flat[-3:] * (256 - len(cols)))
    return pal


def to_palette(img, pal):
    """RGBA → те же пиксели, но только цветами палитры. Прозрачность становится жёсткой."""
    rgba = img.convert("RGBA")
    rgb = rgba.convert("RGB").quantize(palette=pal, dither=Image.Dither.NONE).convert("RGB")
    alpha = rgba.getchannel("A").point(lambda v: 255 if v >= 128 else 0)
    rgb.putalpha(alpha)
    return rgb


def swatch():
    """Образец палитры картинкой, чтобы посмотреть глазами."""
    cols = [tuple(load_palette().getpalette()[i:i + 3]) for i in range(0, 256 * 3, 3)]
    n = sum(1 for line in open(PALETTE, encoding="utf-8") if line.startswith("#"))
    cols = cols[:n]
    per = 12
    sw = Image.new("RGB", (per * 40, -(-n // per) * 40), (0, 0, 0))
    d = ImageDraw.Draw(sw)
    for i, c in enumerate(cols):
        x, y = (i % per) * 40, (i // per) * 40
        d.rectangle([x, y, x + 39, y + 39], fill=c)
    sw.save(os.path.join(ROOT, "tools", "palette.png"))
    print(f"Палитра: {n} цветов, образец tools/palette.png")


# ---------- модель ----------

def read_glb(path):
    data = open(path, "rb").read()
    if data[:4] != b"glTF":
        raise SystemExit(f"{path}: это не GLB.")
    pos, gltf, blob = 12, None, b""
    while pos < len(data):
        ln, kind = struct.unpack_from("<II", data, pos)
        chunk = data[pos + 8:pos + 8 + ln]
        if kind == 0x4E4F534A:
            gltf = json.loads(chunk)
        elif kind == 0x004E4942:
            blob = chunk
        pos += 8 + ln
    return gltf, blob


def write_glb(path, gltf, blob):
    js = json.dumps(gltf, separators=(",", ":"), ensure_ascii=False).encode()
    js += b" " * (-len(js) % 4)
    blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(js) + 8 + len(blob)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + blob)


def remap_views(node, table):
    """Все ссылки на bufferView в документе (аксессоры, сжатие и прочее) → новые номера."""
    if isinstance(node, dict):
        for k, v in node.items():
            if k == "bufferView" and isinstance(v, int):
                node[k] = table[v]
            else:
                remap_views(v, table)
    elif isinstance(node, list):
        for v in node:
            remap_views(v, table)


def tex_source(tex):
    ext = tex.get("extensions", {})
    for name in ("EXT_texture_webp", "KHR_texture_basisu", "EXT_texture_avif"):
        if name in ext:
            return ext[name]["source"]
    return tex.get("source")


def process_glb(src, dst, size, pal):
    gltf, blob = read_glb(src)
    views = gltf.get("bufferViews", [])
    images, textures = gltf.get("images", []), gltf.get("textures", [])

    def view_bytes(i):
        v = views[i]
        o = v.get("byteOffset", 0)
        return blob[o:o + v["byteLength"]]

    # 1. Материалы: оставить только цвет и свечение, убрать блеск
    keep = []  # номера старых текстур в порядке появления (одна картинка — одна текстура, без копий)
    first_of_source = {}
    for m in gltf.get("materials", []):
        for k in ("normalTexture", "occlusionTexture"):
            m.pop(k, None)
        pbr = m.setdefault("pbrMetallicRoughness", {})
        pbr.pop("metallicRoughnessTexture", None)
        pbr["metallicFactor"], pbr["roughnessFactor"] = 0.0, 1.0
        for slot in (pbr.get("baseColorTexture"), m.get("emissiveTexture")):
            if slot is not None:
                idx = first_of_source.setdefault(tex_source(textures[slot["index"]]), slot["index"])
                if idx not in keep:
                    keep.append(idx)
                slot["index"] = keep.index(idx)

    # 2. Картинки: уменьшить и привести к палитре
    new_images, new_textures, payload, report = [], [], [], []
    for old in keep:
        si = tex_source(textures[old])
        im = images[si]
        if "bufferView" not in im:
            raise SystemExit("Текстура лежит отдельным файлом, а не внутри GLB. Нужен один цельный .glb.")
        pic = Image.open(io.BytesIO(view_bytes(im["bufferView"]))).convert("RGBA")
        w, h = pic.size
        small = (size, max(1, round(size * h / w))) if w >= h else (max(1, round(size * w / h)), size)
        if max(w, h) > size:
            pic = pic.resize(small, Image.BOX)
        buf = io.BytesIO()
        out = to_palette(pic, pal)
        if out.getchannel("A").getextrema()[0] == 255:
            out = out.convert("RGB")
        out.save(buf, "PNG", optimize=True)
        payload.append(buf.getvalue())
        report.append(f"{w}×{h} → {out.size[0]}×{out.size[1]}")
        # Godot кладёт текстуру рядом с моделью как <модель>_<имя>.png, поэтому имя короткое
        new_images.append({"mimeType": "image/png", "name": "tex" if not new_images else f"tex{len(new_images)}"})
        new_textures.append({"source": len(new_images) - 1, "sampler": 0})

    # 3. Пересобрать двоичную часть без старых картинок
    image_views = {im["bufferView"] for im in images if "bufferView" in im}
    table, new_views, out_blob = {}, [], bytearray()
    for i, v in enumerate(views):
        if i in image_views:
            continue
        out_blob += b"\0" * (-len(out_blob) % 4)
        nv = dict(v, byteOffset=len(out_blob))
        out_blob += view_bytes(i)
        table[i] = len(new_views)
        new_views.append(nv)
    gltf.pop("images", None)
    gltf.pop("textures", None)
    remap_views(gltf, table)
    for img, data in zip(new_images, payload):
        out_blob += b"\0" * (-len(out_blob) % 4)
        img["bufferView"] = len(new_views)
        new_views.append({"buffer": 0, "byteOffset": len(out_blob), "byteLength": len(data)})
        out_blob += data
    gltf["bufferViews"] = new_views
    if new_images:
        gltf["images"], gltf["textures"] = new_images, new_textures
        gltf["samplers"] = [{"magFilter": NEAREST, "minFilter": NEAREST, "wrapS": REPEAT, "wrapT": REPEAT}]
    else:
        gltf.pop("samplers", None)
    for name in ("EXT_texture_webp", "KHR_texture_basisu", "EXT_texture_avif"):
        for key in ("extensionsUsed", "extensionsRequired"):
            if name in gltf.get(key, []):
                gltf[key].remove(name)
                if not gltf[key]:
                    del gltf[key]
    gltf["buffers"] = [{"byteLength": len(out_blob) + (-len(out_blob) % 4)}]
    os.makedirs(os.path.dirname(os.path.abspath(dst)), exist_ok=True)
    write_glb(dst, gltf, bytes(out_blob))

    tris = 0
    for mesh in gltf.get("meshes", []):
        for p in mesh["primitives"]:
            acc = p.get("indices", p["attributes"].get("POSITION"))
            tris += gltf["accessors"][acc]["count"] // 3
    kb = lambda p: os.path.getsize(p) // 1024
    print(f"Модель: {os.path.relpath(dst)}  {kb(src)} КБ → {kb(dst)} КБ, треугольников {tris}, "
          f"текстуры: {', '.join(report) or 'нет'}, скелет: {'есть' if gltf.get('skins') else 'нет'}, "
          f"анимаций: {len(gltf.get('animations', []))}")
    if not report:
        print("ВНИМАНИЕ: у модели нет цветной текстуры, красить было нечего.")


# ---------- спрайт ----------

def cut_background(img, tol=40):
    """Убрать однотонный фон: всё, что похоже на цвет угла и соединено с краем кадра."""
    rgb = img.convert("RGB")
    w, h = rgb.size
    key = rgb.getpixel((2, 2))
    diff = ImageChops.difference(rgb, Image.new("RGB", rgb.size, key)).convert("L")
    near = diff.point(lambda v: 255 if v < tol else 0)        # 255 = похоже на фон
    work = Image.new("L", (w + 2, h + 2), 255)                 # рамка, чтобы заливка обошла кадр
    work.paste(near, (1, 1))
    ImageDraw.floodfill(work, (0, 0), 128, thresh=0)           # 128 = фон, связанный с краем
    alpha = work.crop((1, 1, w + 1, h + 1)).point(lambda v: 0 if v == 128 else 255)
    out = rgb.copy()
    out.putalpha(alpha)
    return out


def process_sprite(src, dst, size, pal, keep_bg):
    img = Image.open(src).convert("RGBA")
    if not keep_bg:
        if img.getchannel("A").getextrema()[0] == 255:
            img = cut_background(img)
        box = img.getchannel("A").getbbox()
        if not box:
            raise SystemExit("После вырезки фона ничего не осталось. Попробуй --keep-bg.")
        img = img.crop(box)
        side = max(img.size)
        pad = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        pad.paste(img, ((side - img.size[0]) // 2, (side - img.size[1]) // 2))
        img = pad
    w, h = img.size
    small = (size, max(1, round(size * h / w))) if w >= h else (max(1, round(size * w / h)), size)
    img = img.convert("RGBa").resize(small, Image.BOX).convert("RGBA")  # RGBa: без каймы цвета фона
    out = to_palette(img, pal)
    os.makedirs(os.path.dirname(os.path.abspath(dst)), exist_ok=True)
    out.save(dst, "PNG", optimize=True)
    print(f"Спрайт: {os.path.relpath(dst)}  {w}×{h} → {out.size[0]}×{out.size[1]}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("name", nargs="?", help="имя ассета, как в gen_image.py")
    ap.add_argument("--sprite", action="store_true", help="обработать картинку как 2D-спрайт")
    ap.add_argument("--in", dest="src", help="свой входной файл (.glb или картинка)")
    ap.add_argument("--out", dest="dst", help="свой выходной файл")
    ap.add_argument("--size", type=int, help="сторона текстуры в пикселях: модель 256, спрайт 128")
    ap.add_argument("--keep-bg", action="store_true", help="спрайт: не вырезать фон (для текстур и фонов)")
    ap.add_argument("--swatch", action="store_true", help="нарисовать образец палитры tools/palette.png")
    a = ap.parse_args()

    if a.swatch:
        return swatch()
    if not a.name and not a.src:
        ap.error("укажи имя ассета или --in")
    pal = load_palette()
    src = a.src or os.path.join(WORK, a.name, "image.png" if a.sprite else "raw.glb")
    if not os.path.exists(src):
        raise SystemExit(f"Нет файла {src}.")
    if src.lower().endswith(".glb"):
        dst = a.dst or os.path.join(ROOT, "assets", "models", a.name + ".glb")
        process_glb(src, dst, a.size or 256, pal)
    else:
        dst = a.dst or os.path.join(ROOT, "assets", "textures", a.name + ".png")
        process_sprite(src, dst, a.size or 128, pal, a.keep_bg)


if __name__ == "__main__":
    sys.exit(main())
