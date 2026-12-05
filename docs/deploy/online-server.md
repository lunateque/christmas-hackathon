# Онлайн-сервер на VPS: что настроить

Инструкция для того, у кого есть доступ к VPS `hackathon.lunateque.com`. Без этих шагов браузерная и
Windows-версии открывают меню, но «Co-op» пишет «The game service is unreachable».

## Как это устроено

```
браузер / Windows ──wss──► nginx ─┬─ /lobby        ──► 127.0.0.1:9000       сервис лобби (один процесс, всегда запущен)
                                  └─ /room/9100..9107 ──► 127.0.0.1:9100..9107  комнаты (процесс на пати, запускает лобби)
```

- Сервер — это **та же игра**, собранная под Linux: `konfetenburg_server.x86_64`. Режим выбирается
  аргументами: `-- --lobby` — сервис лобби; комнаты лобби запускает само (`-- --room ...`), руками их
  запускать не нужно.
- Каждая пати — отдельный процесс на своём порту из диапазона. Пати закрывается сама, когда из неё все
  ушли (или через 90 с, если в неё никто не зашёл).
- Память: одна комната держит в памяти город, около 200 МБ (замер: 180 МБ во время игры). По умолчанию разрешено 8 комнат
  одновременно (порты 9100–9107). Мало памяти — уменьшите `KONF_MAX_ROOMS`.

## 1. Что приходит при деплое

CI после мержа в `main` шлёт на `POST /_deploy` архив `deploy.tar.gz` с папками `web/` и `downloads/`,
как раньше. Серверный бинарник **в архив пока не входит**: нынешний обработчик `/_deploy` отвечает
HTTP 400 на архив с незнакомой папкой `server/`.

**Сейчас (вручную):** бинарник лежит в артефактах каждого прогона CI на `main`: GitHub → Actions →
нужный прогон → Artifacts → `konfetenburg-server-linux-x86_64` (zip, внутри
`konfetenburg_server.x86_64`). Скачать, положить в `/opt/konfetenburg/server/`, `chmod +x`,
`systemctl restart konfetenburg-lobby`.

**Потом (автоматически):** научить обработчик `/_deploy` принимать папку `server/`:

1. распаковать `server/konfetenburg_server.x86_64` в `/opt/konfetenburg/server/` и сделать его
   исполняемым (`chmod +x`);
2. перезапустить сервис: `systemctl restart konfetenburg-lobby`.

После этого в `.github/workflows/ci-cd.yml` вернуть `server` в строку
`tar -czf deploy.tar.gz -C stage web downloads`.

При перезапуске идущие пати завершаются (игроки возвращаются в меню, прогресс у них сохранён). Для
хакатона это нормально; деплоить лучше, когда никто не играет.

Сервер собран под **x86_64**. Если VPS на ARM (`uname -m` выдаёт `aarch64`), напишите — нужен другой
шаблон экспорта.

## 2. Сервис лобби (systemd)

`/etc/systemd/system/konfetenburg-lobby.service`:

```ini
[Unit]
Description=Konfetenburg lobby service (starts one process per party)
After=network.target

[Service]
User=www-data
WorkingDirectory=/opt/konfetenburg/server
ExecStart=/opt/konfetenburg/server/konfetenburg_server.x86_64 --headless -- --lobby
Environment=KONF_BIND_ADDRESS=127.0.0.1
Environment=KONF_LOBBY_PORT=9000
Environment=KONF_ROOM_PORT_MIN=9100
Environment=KONF_MAX_ROOMS=8
Environment=KONF_ROOM_URL=wss://hackathon.lunateque.com/room/{port}
# Godot keeps user data (settings) in $HOME; www-data needs a writable one.
Environment=HOME=/opt/konfetenburg/home
Restart=always
RestartSec=3
# Rooms are child processes: stop them with the lobby.
KillMode=control-group

[Install]
WantedBy=multi-user.target
```

```bash
sudo mkdir -p /opt/konfetenburg/server /opt/konfetenburg/home
sudo chown -R www-data /opt/konfetenburg
sudo systemctl daemon-reload
sudo systemctl enable --now konfetenburg-lobby
```

Все настройки — в переменных `KONF_*` (полный список с пояснениями: `game/net/net_config.gd`).
Менять код для этого не нужно.

## 3. Прокси в nginx

В блок `server { ... }` сайта `hackathon.lunateque.com` (тот, что с TLS):

```nginx
# Lobby service
location = /lobby {
    proxy_pass http://127.0.0.1:9000;
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_read_timeout 120s;
}

# Party rooms: /room/9100 .. /room/9107 (only that range is proxied)
location ~ ^/room/(91[0-9][0-9])$ {
    proxy_pass http://127.0.0.1:$1;
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_read_timeout 3600s;
    proxy_send_timeout 3600s;
}
```

```bash
sudo nginx -t && sudo systemctl reload nginx
```

Если сайт обслуживает не nginx, а другой сервер, — нужны те же два правила: WebSocket-прокси с
`/lobby` на порт 9000 и с `/room/<порт>` на этот порт.

Порты 9000–9107 наружу открывать **не нужно**: сервер слушает только `127.0.0.1`, всё идёт через
`wss://` на 443.

## 4. Проверка

```bash
systemctl status konfetenburg-lobby          # active (running)
journalctl -u konfetenburg-lobby -f          # журнал: одна JSON-строка на событие
```

В журнале при старте должно быть `{"event":"started","port":9000,...}`. Дальше откройте
https://hackathon.lunateque.com/godot/ в двух вкладках:

1. вкладка 1: Co-op → Create a party — появляется код из 4 букв;
2. вкладка 2: Co-op → Join by code → ввести код — в обеих вкладках два игрока;
3. вкладка 1: Start — обе вкладки в городе, каждая видит второго щелкунчика.

В журнале при этом: `room_spawned` → `room_up`, а у комнаты `joined`, `game_started`.

Частые проблемы:

| Симптом | Причина |
| --- | --- |
| «The game service is unreachable» | сервис не запущен или нет `location = /lobby` |
| «The game server did not start» | бинарник не исполняемый, или не та архитектура (ARM) |
| «Could not connect to the party» | нет правила `/room/...` или в `KONF_ROOM_URL` не тот адрес |
| «All game servers are busy» | заняты все `KONF_MAX_ROOMS` комнат |

## 5. Локальный запуск (для разработки)

На одной машине, без nginx, всё по `ws://`:

```bash
export KONF_LOBBY_URL=ws://127.0.0.1:9000 KONF_ROOM_URL='ws://127.0.0.1:{port}'
godot --headless --path . -- --lobby --local-only      # сервис лобби
godot --path .                                          # игрок 1 (и ещё окна — игроки 2, 3, ...)
```

Автотест на двух игроках: `tools/net_test.sh /путь/к/godot`.
