"""Общее для скриптов конвейера: корень репозитория, ключи из .env, HTTP без сторонних библиотек."""
import json
import os
import time
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REFS = os.path.join(ROOT, "References")
WORK = os.path.join(ROOT, "art_work")
UA = "asset-pipeline/1.0"  # со стандартным Python-urllib Higgsfield отвечает 403


def key(name):
    """Ключ из переменной окружения или из файла .env в корне репозитория."""
    if os.environ.get(name):
        return os.environ[name].strip()
    path = os.path.join(ROOT, ".env")
    if os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            k, _, v = line.strip().partition("=")
            if k == name and v:
                return v.strip().strip('"').strip("'")
    raise SystemExit(f"Нет ключа {name}. Скопируй .env.example в .env и впиши ключ (ключи выдаёт Алемжан).")


def workdir(name):
    path = os.path.join(WORK, name)
    os.makedirs(path, exist_ok=True)
    return path


def http(method, url, headers=None, body=None, raw=None, attempts=5, timeout=120):
    """JSON-запрос с повторами на обрывах сети и ответах 5xx. raw — готовые байты тела."""
    data = raw if raw is not None else (json.dumps(body).encode() if body is not None else None)
    hdr = {"User-Agent": UA, **(headers or {})}
    if body is not None:
        hdr.setdefault("Content-Type", "application/json")
    for attempt in range(attempts):
        try:
            req = urllib.request.Request(url, data=data, method=method, headers=hdr)
            with urllib.request.urlopen(req, timeout=timeout) as r:
                text = r.read()
                return json.loads(text) if text.strip().startswith((b"{", b"[")) else text
        except urllib.error.HTTPError as e:
            text = e.read().decode(errors="replace")[:800]
            if e.code >= 500 and attempt < attempts - 1:
                time.sleep(3 + attempt * 3)
                continue
            raise SystemExit(f"HTTP {e.code} от {url.split('?')[0]}: {text}")
        except (urllib.error.URLError, ConnectionError, TimeoutError, OSError) as e:
            if attempt == attempts - 1:
                raise SystemExit(f"Сеть не отвечает: {e}")
            time.sleep(3 + attempt * 3)


def download(url, path):
    for attempt in range(5):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=300) as r, open(path, "wb") as f:
                f.write(r.read())
            return path
        except (urllib.error.URLError, ConnectionError, TimeoutError, OSError) as e:
            if attempt == 4:
                raise SystemExit(f"Не скачалось {url.split('?')[0]}: {e}")
            time.sleep(3 + attempt * 3)
