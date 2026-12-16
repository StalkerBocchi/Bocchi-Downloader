# 🎸 Bocchi Downloader — Server Status Dashboard

Красивый, анимированный дашборд мониторинга сервера \
Данные получаются через **Glances API** + FastAPI, отображаются в реальном времени и обновляются каждые 2 секунды.

![Dashboard Preview](https://raw.githubusercontent.com/StalkerBocchi/Bocchi-Downloader/main/image.png)

> [!Important]
> ## Обнаружены особенности работы дашборда
> При использовании дашборда вы можете заметить некоторые нюансы, которые объясняются особенностями работы сети и браузеров. Ниже описаны две наиболее частые ситуации и способы их решения.

> [!Warning]
> ## Задержка отклика при обращении к Яндекс.Музыке кажется значительной
> Пинг Яндекс.Музыки, который можно увидеть на дашборде, измеряется с помощью HTTP/HTTPS-запросов. В норме он составляет примерно 180–220 миллисекунд. Этот показатель помогает проверить доступность веб-ресурса, оценить скорость загрузки страниц и обнаружить проблемы на прикладном уровне. Реальное время отклика ICMP составляет около 47 миллисекунд.

> [!Warning]
> ## Проблемы с отображением данных
> Иногда вы можете заметить, что на компьютере, телефоне или планшете данные на дашборде не совпадают. Это не ошибка дашборда и не сбой сервера, а особенность работы браузеров, которая называется **кешированием**.
> ### Что такое кеширование?
> Чтобы страницы загружались быстрее, браузер запоминает некоторые данные: картинки, стили, а иногда и ответы от сервера. Когда вы заходите на сайт повторно, браузер показывает сохранённую копию, а не запрашивает всё заново. Это экономит трафик и ускоряет работу.
> ### Почему это влияет на дашборд?
> Дашборд обновляет данные каждые 2 секунды — он показывает текущую загрузку процессора, памяти, сети и состояние бота. Но если браузер запомнил старый ответ от сервера, он может продолжать показывать устаревшие данные, даже если на сервере они уже изменились. Особенно это заметно, если вы долго не обновляли страницу или открыли её на одном устройстве, а потом зашли с другого — на одном устройстве может остаться старая версия.
> ### Это ошибка дашборда?
> Нет, это нормальное поведение любого браузера. Сам дашборд всегда показывает актуальные данные, которые получает напрямую из системы каждые 2 секунды. Проблема только в том, что браузер может «застрять» на старой версии. Режим инкогнито или жёсткая перезагрузка решают это мгновенно.
>
> Если вы открыли дашборд в инкогнито и данные всё ещё не обновляются — значит, проблема не в кеше. \
> Если у вас возникли проблемы, пожалуйста, сообщите о них [здесь](https://github.com/StalkerBocchi/Bocchi-Downloader/issues). Мы обязательно поможем вам разобраться.

## 📊 Отображаемые метрики

*   Загрузка **CPU** (процент, график, load average)
*   Использование **оперативной памяти** (занято, свободно, всего)
*   **Сетевой трафик** (входящий/исходящий, автоматический выбор единиц)
*   Суммарное использование **дискового пространства**
*   **Время работы сервера** (на русском языке, с точностью до секунды)
*   **Статус Docker-контейнера** `bocchi_bot` (онлайн/офлайн)
*   **Графики истории** (20 точек) для CPU, RAM, сети и диска
*   **Пинг** напрямую с сервера до `music.yandex.ru`

## 🏗 Архитектура

```
Браузер → Nginx (:61209) → FastAPI (:61211) → Glances (:61208)
```

FastAPI — тонкая прослойка: «сырые» метрики (CPU, память, сеть, диски, ОС) она проксирует из Glances без изменений, а три показателя вычисляет сама:

* **Пинг** — реальный замер задержки HTTPS-запроса до `music.yandex.ru`;
* **Аптайм** — ответ Glances конвертируется в секунды (принимаются и объект API 5 с полем `seconds`, и старая строка вида `3 days, 2:05:06`);
* **Статус бота** — честный `docker inspect` контейнера `bocchi_bot` (running/exited/missing).

Отдельный пинг-сервер и порт 61210 не используются — всё считается внутри FastAPI.

## 🚀 Быстрый старт (Ubuntu 22.04/24.04)

### 0️⃣ Развёртывание бота (Docker)

> [!Warning]
> Скрипт `deploy.sh` очищает директорию, из которой запускается, и клонирует туда репозиторий.
> Запускайте его **только в пустой папке** (например, `/root/deploy-tmp`) — не в `/root/bocchi_bot` и не в `/root`.

```bash
mkdir -p /root/deploy-tmp && cd /root/deploy-tmp
curl -fsSL https://raw.githubusercontent.com/StalkerBocchi/Bocchi-Downloader/main/deploy.sh -o deploy.sh && bash deploy.sh
```

Скрипт спросит токен Telegram-бота и соберёт контейнер `bocchi_bot`.

Проверка: `docker logs --tail 20 bocchi_bot` → `Application started`, polling без ошибок.
Если видите `InvalidToken` — токен неверный или отозван: поправьте `.env` в папке деплоя и выполните `docker restart bocchi_bot`.

### 1️⃣ Установка Glances

```bash
apt update && apt install -y pipx python3-dev python3-venv
pipx ensurepath
source ~/.bashrc
pipx install 'glances[all]'
```

### 2️⃣ Запуск Glances как службы systemd

```bash
cat > /etc/systemd/system/glances.service << 'EOF'
[Unit]
Description=Glances Web Server
After=network.target

[Service]
Type=simple
ExecStartPre=/bin/bash -c 'fuser -k 61208/tcp 2>/dev/null || true'
ExecStart=/root/.local/bin/glances -w --bind 0.0.0.0 --port 61208 -t 1 --disable-plugin smart --disable-plugin gpu
Restart=on-failure
RestartSec=5
User=root

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now glances
```

Проверьте работу: `curl http://127.0.0.1:61208/api/5/cpu` → должен вернуть JSON.

### 3️⃣ Виртуальное окружение дашборда

```bash
apt install -y git nginx
cd /root
git clone -b main https://github.com/StalkerBocchi/Bocchi-Downloader.git bocchi_bot
cd /root/bocchi_bot
python3 -m venv venv
venv/bin/pip install fastapi "uvicorn[standard]"
```

> [!Important]
> Библиотека `httpx` **не нужна и не должна устанавливаться** — в окружениях Python 3.14 она падает на создании SSL-контекста (нет CA-сертификатов внутри venv). Бэкенд работает на стандартном `urllib` + системном `ping`.

### 4️⃣ Служба FastAPI-дашборда

```bash
cat > /etc/systemd/system/bocchi-dashboard.service << 'EOF'
[Unit]
Description=Bocchi Dashboard (FastAPI)
After=network.target

[Service]
WorkingDirectory=/root/bocchi_bot
ExecStart=/root/bocchi_bot/venv/bin/python -m uvicorn Dashboard_Endpoint:app --host 127.0.0.1 --port 61211
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now bocchi-dashboard
```

> [!TIP]
> Проверка синтаксиса перед рестартом (полезная привычка):

```bash
cd /root/bocchi_bot && venv/bin/python -c "import Dashboard_Endpoint" && echo "SYNTAX OK"
```

### 5️⃣ Nginx

```bash
cat > /etc/nginx/sites-available/dashboard << 'EOF'
server {
    listen 61209;
    server_name _;

    location / {
        add_header Cache-Control "no-store" always;
        proxy_pass http://127.0.0.1:61211;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
}
EOF

ln -sf /etc/nginx/sites-available/dashboard /etc/nginx/sites-enabled/
rm -f /etc/nginx/sites-enabled/default
nginx -t && systemctl reload nginx
```

Заголовок `Cache-Control: no-store` обязателен: без него браузер держит старую копию HTML, и после обновлений дашборд «застревает» на прошлой версии (см. раздел миграции).

### 6️⃣ Файрвол

```bash
ufw allow 61209/tcp
```

### 7️⃣ Проверка

Откройте браузер по адресу `http://<IP-сервера>:61209`. Дашборд обновляется каждые 2 секунды; зелёная точка и «Бот онлайн» — значит контейнер `bocchi_bot` запущен.

Контрольный набор с сервера:

```bash
docker ps | grep bocchi_bot                        # контейнер Up
systemctl is-active glances bocchi-dashboard nginx # active ×3
ss -tlnp | grep -E "61208|61209|61211"             # три живых порта
curl -s http://127.0.0.1:61211/api/ping            # ~180–250, не -1
curl -s http://127.0.0.1:61211/api/5/uptime        # голое число секунд
curl -s http://127.0.0.1:61211/api/5/cpu | head -c 100
curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:61209/   # 200
```

## ⬆️ Миграция на Glances API 5 (скрипт исправлений «с нуля»)

> [!Important]
> ### Когда нужна миграция
> Начиная с Glances 5.x изменился формат API: маршруты переехали с `/api/4/` на `/api/5/`, списки метрик обернулись в объект `{"data": [...]}`, `uptime` стал объектом с полем `seconds`, а регистр `fs_type` стал нижним. Если после обновления Glances дашборд показывает нули, `NaN` или `{"detail":"Not Found"}` на `/api/4/...` — нужен этот скрипт. Он приводит **бэкенд, фронтенд, документацию и nginx** к целевому состоянию независимо от того, в каком они сейчас виде: на чистых исходниках с `/api/4` или после частичных правок.

### Единый скрипт миграции

Сохраните как `/root/migrate_dashboard.sh` и запустите (`bash /root/migrate_dashboard.sh`). Скрипт **идемпотентен** — безопасно запускать повторно, ничего не задвоится. Перед каждой правкой создаётся бэкап `<файл>.bak_<метка времени>` рядом с оригиналом.

```bash
#!/usr/bin/env bash
# ============================================================
#  Миграция дашборда Bocchi на Glances API 5 — «с нуля»
#  Идемпотентна: безопасно запускать повторно.
#  Бэкапы: <файл>.bak_<метка времени> рядом с оригиналом.
#  Покрывает: FastAPI, фронтенд, nginx, проверку всей цепочки.
# ============================================================
set -u
BASE='/root/bocchi_bot'

echo "================== 1. ПРАВКА ФАЙЛОВ =================="
python3 - <<'PYEOF'
import os, re, shutil, time

BASE = '/root/bocchi_bot'
STAMP = time.strftime('%Y%m%d_%H%M%S')

def backup(path):
    shutil.copy2(path, f'{path}.bak_{STAMP}')

# ---------- 1.1 Бэкенд: версия API + устойчивый api_uptime ----------
p = f'{BASE}/Dashboard_Endpoint.py'
s = open(p, encoding='utf-8').read()
orig = s
s = s.replace('api/4', 'api/5')
if '\nimport json' not in s and not s.startswith('import json'):
    s = s.replace('import re', 'import re\nimport json', 1)

new_uptime = r"""@app.get("/api/5/uptime")
def api_uptime():
    # Аптайм Glances -> секунды (API 5: {"seconds": N}, API 4: строка).
    try:
        body, _ = _http_get(f"{GLANCES}/api/5/uptime", 3.0)
        s = body.decode("utf-8", "replace").strip()
        # основной путь: API 5 отдаёт JSON-объект
        try:
            obj = json.loads(s)
            if isinstance(obj, dict) and "seconds" in obj:
                return int(obj["seconds"])
            if isinstance(obj, (int, float)):
                return int(obj)
        except (ValueError, TypeError):
            pass
        # запасной путь: старый строковый формат API 4 ("3 days, 2:05:06")
        d = re.search(r"(\d+)\s*days?", s, re.I)
        hms = re.search(r"(\d+):(\d+):(\d+)", s)
        if d or hms:
            sec = int(d.group(1)) * 86400 if d else 0
            if hms:
                sec += int(hms.group(1)) * 3600 + int(hms.group(2)) * 60 + int(hms.group(3))
            return sec
        if s.isdigit():
            return int(s)
        return s
    except Exception:
        return Response(content="{}", status_code=502)


"""

start = s.find('@app.get("/api/5/uptime")')
end = s.find('@app.get("/api/5/{path:path}")', start)
if start != -1 and end != -1:
    s = s[:start] + new_uptime + s[end:]

if s != orig:
    backup(p)
    open(p, 'w', encoding='utf-8').write(s)
    print('[OK]   Dashboard_Endpoint.py: версия API и api_uptime обновлены')
else:
    print('[SKIP] Dashboard_Endpoint.py: уже в целевом состоянии')

# ---------- 1.2 Фронтенд: версия API, data-unwrap, uptime ----------
p = f'{BASE}/bocchi_dashboard.html'
s = open(p, encoding='utf-8').read()
orig = s

# версия API в генераторе URL (+ страховка на другие формы записи)
s = s.replace('${API_BASE}/4/${endpoint}', '${API_BASE}/5/${endpoint}')
s = re.sub(r'API_BASE\}/4/', 'API_BASE}/5/', s)
# страховка от следов старых правок
s = s.replace('data.data.find', 'data.find')

# сеть: массив теперь в поле data
s = s.replace(
    "const iface = data.find(i => i.interface_name === 'ens3') || data[0];",
    "const arr = Array.isArray(data) ? data : (data.data || []);\n"
    "            const iface = arr.find(i => i.interface_name === 'ens3') || arr[0];")

# диск: обход массива из поля data
s = s.replace(
    "for (const fs of data) {",
    "const arr = Array.isArray(data) ? data : (data.data || []);\n"
    "            for (const fs of arr) {")

# диск: в API 5 fs_type приходит в нижнем регистре
s = s.replace(
    "if (type === 'Squashfs' || type === 'Tmpfs' || type === 'devtmpfs' || type === 'overlay' || mnt.startsWith('/snap/')) continue;",
    "if (['squashfs','tmpfs','devtmpfs','overlay'].includes(type.toLowerCase()) || mnt.startsWith('/snap/')) continue;")

# fetchUptime: заменяем функцию ЦЕЛИКОМ (работает и с исходной
# однострочной версией, и с любой испорченной после неудачных патчей)
new_up_js = ("async function fetchUptime() { try { const resp = await fetch(apiUrl('uptime'), { cache: \"no-store\" }); "
             "const data = await resp.json(); let up = data; "
             "if (typeof up === \"string\") { try { up = JSON.parse(up); } catch(e) {} } "
             "document.getElementById('serverUptime').innerText = "
             "parseUptimeToRussian(typeof up === \"number\" ? up : (up.seconds || 0)); } catch(e) {} }")

i = s.find('async function fetchUptime')
if i != -1:
    j = s.find('} catch(e) {} }', i)
    if j != -1:
        s = s[:i] + new_up_js + s[j + len('} catch(e) {} }'):]

if s != orig:
    backup(p)
    open(p, 'w', encoding='utf-8').write(s)
    print('[OK]   bocchi_dashboard.html: версия API, data-unwrap, uptime обновлены')
else:
    print('[SKIP] bocchi_dashboard.html: уже в целевом состоянии')

# ---------- 1.3 Документация ----------
p = f'{BASE}/Readme_Dashboard.md'
if os.path.exists(p):
    s = open(p, encoding='utf-8').read()
    if 'api/4' in s:
        backup(p)
        open(p, 'w', encoding='utf-8').write(s.replace('api/4', 'api/5'))
        print('[OK]   Readme_Dashboard.md: версия API обновлена')
    else:
        print('[SKIP] Readme_Dashboard.md: уже в целевом состоянии')
PYEOF

echo ""
echo "================== 2. ПРОВЕРКА СИНТАКСИСА =================="
cd "$BASE"
venv/bin/python -c "import Dashboard_Endpoint" && echo "PY: SYNTAX OK" || { echo "PY: СИНТАКСИС БИТ"; exit 1; }

if command -v node >/dev/null 2>&1; then
  python3 - <<'PYEOF'
import re
html = open('/root/bocchi_bot/bocchi_dashboard.html', encoding='utf-8').read()
code = re.findall(r'<script(?![^>]*\bsrc=)[^>]*>(.*?)</script>', html, re.S)[0]
open('/tmp/dash_script_0.js', 'w', encoding='utf-8').write(code)
PYEOF
  node --check /tmp/dash_script_0.js && echo "JS: SYNTAX OK" || { echo "JS: СИНТАКСИС БИТ"; exit 1; }
else
  echo "node не установлен — JS не проверен (apt install -y nodejs)"
fi

echo ""
echo "================== 3. ЗАПРЕТ КЕШИРОВАНИЯ В NGINX =================="
if ! grep -q 'Cache-Control' /etc/nginx/sites-available/dashboard; then
  sed -i '/location \/ {/a\        add_header Cache-Control "no-store" always;' /etc/nginx/sites-available/dashboard
  nginx -t && systemctl reload nginx && echo "nginx: заголовок no-store добавлен"
else
  echo "nginx: заголовок уже есть"
fi

echo ""
echo "================== 4. РЕСТАРТ СЕРВИСА =================="
systemctl restart bocchi-dashboard
sleep 4
systemctl is-active bocchi-dashboard

echo ""
echo "================== 5. ПРОВЕРКА ЦЕПОЧКИ =================="
fail=0
for ep in cpu uptime mem fs network load system containers; do
  r=$(curl -s "http://127.0.0.1:61211/api/5/$ep" | head -c 60)
  echo -e "$ep:\t$r"
  if [[ -z "$r" || "$r" == *"Unavailable"* || "$r" == *"Not Found"* ]]; then fail=1; fi
done
r=$(curl -s http://127.0.0.1:61211/api/5/uptime)
if [[ ! "$r" =~ ^[0-9]+$ ]]; then echo "uptime не число: $r"; fail=1; fi

echo ""
if [ "$fail" -eq 0 ]; then
  echo "================== ИТОГ: ВСЁ ОК =================="
  echo "Миграция завершена. Осталось: Ctrl+F5 в браузере."
else
  echo "=============== ИТОГ: ЕСТЬ ПРОБЛЕМЫ ==============="
  echo "См. вывод выше: какой эндпоинт вернул ошибку или пустоту."
fi
```

### Что именно меняет скрипт

| Файл | Правка | Зачем |
|---|---|---|
| `Dashboard_Endpoint.py` | Все `api/4` → `api/5`; `api_uptime` переписана: сначала пробует `json.loads` и берёт `seconds`, только потом старые строковые форматы | API 5 вернул `{"seconds": N}` — старая функция, писавшаяся под строку `3 days, 2:05:06`, возвращала её как есть, и FastAPI оборачивал в JSON второй раз |
| `bocchi_dashboard.html` | `API_BASE}/4/` → `/5/`; сеть и диск читают массив из поля `data`; регистр `fs_type` не важен; `fetchUptime` заменена целиком — понимает число, объект и строку | Все четыре изменения формата API 5 на стороне браузера |
| `Readme_Dashboard.md` | `api/4` → `api/5` | Документация не расходится с кодом |
| `nginx` | `add_header Cache-Control "no-store" always;` в `location /` | Браузер перестаёт держать старую копию HTML: правки подхватываются обычным F5 |

### Известные грабли (реальные кейсы из эксплуатации)

1. **Аптайм показывает 0.** Симптом: `curl .../api/5/uptime` возвращает `"{\"seconds\":3136,...}"` — ответ начинается с кавычки, то есть это строка, внутри которой спрятан JSON (двойное кодирование). Причина: старая `api_uptime` парсила строковый формат API 4 и «пропускала» объект API 5 насквозь. Фикс — см. скрипт, шаг 1.1.
2. **Все метрики нули, тема сброшена, «Обновлено: --:-:-», пинг 0 мс.** Значит, inline-JS страницы мёртв целиком: одна синтаксическая ошибка в `<script>` убивает весь скрипт. Классическая причина — патч, вставленный внутрь однострочной функции (`innerText = let up = data; ...`). Диагностика и лечение — шаг 2 скрипта: скрипт проверяет весь inline-JS через `node --check` и указывает точную строку. Кеш браузера тут ни при чём.
3. **`sed` по диапазонам строк опасен.** `sed -i '838,865s/.../'` меняет всё в диапазоне, включая объявления переменных и попадает внутрь кода, который вы не хотели трогать. Правило: точечные замены по уникальным строкам или Python с `.replace()` — не `sed` с номерами строк. Для замены функции целиком — искать её начало и первый закрывающий маркер, как в шаге 1.2.
4. **Кеш браузера маскируется под «сломанный FastAPI».** Если бэкенд на все эндпоинты отвечает живым JSON (проверено curl), а дашборд показывает `NaN` или нули — страница в браузере старая. После `no-store` в nginx проблема исчезает навсегда.
5. **Метрики в API 5 обёрнуты в `data`.** Списки сети и дисков приходят как `{"data": [...]}`. Фронт должен разворачивать их: `Array.isArray(data) ? data : (data.data || [])`.
6. **Нулевая сеть на первом опросе — это норма.** Скорость считается по разнице между двумя соседними опросами; первый цикл всегда 0 KB/s, значения появляются со второго обновления.

### Критерии успеха

- `node --check` — `SYNTAX OK` на весь inline-JS.
- Все восемь эндпоинтов (`cpu`, `uptime`, `mem`, `fs`, `network`, `load`, `system`, `containers`) отвечают живым JSON; `uptime` — голое число.
- В браузере: CPU ~2%, ОЗУ ~520 MB / 1.60 GB, диск ~8/17/26 GB, сеть ненулевая со второго опроса, аптайм читаемым текстом.
- `curl -sI http://127.0.0.1:61209/ | grep -i cache-control` → `Cache-Control: no-store`.

### Откат

Бэкапы лежат рядом с файлами (`*.bak_<метка времени>`). Откат — простым копированием назад:

```bash
ls -lt /root/bocchi_bot/*.bak_* | head -10
cp /root/bocchi_bot/bocchi_dashboard.html.bak_<метка> /root/bocchi_bot/bocchi_dashboard.html
systemctl restart bocchi-dashboard
```

> [!Warning]
> После любого открата HTML сделайте `Ctrl+F5` — иначе браузер продолжит показывать ту версию, которую успел закешировать.

## ⚙️ Проблемы и решения

| Проблема | Решение |
|---|---|
| Сайт отдаёт **502** | FastAPI не отвечает: `systemctl status bocchi-dashboard`. `203/EXEC` + «venv/bin/python: No such file» — пересоздать venv (шаг 3). `status=1` — проверить синтаксис (см. TIP выше). |
| `curl http://127.0.0.1:61208/api/5/cpu` не работает | Glances не запущен: `systemctl status glances`. |
| **Пинг `-1`** | Сервис работает, но не достучался до `music.yandex.ru`. Проверьте `curl -I https://music.yandex.ru` с сервера. |
| `ModuleNotFoundError: httpx` | На диске старая версия `Dashboard_Endpoint.py`. Обновите репозиторий: `git pull`, затем `systemctl restart bocchi-dashboard`. |
| `{"detail":"Not Found"}` на `/api/5/...` | Путь не зарегистрирован в FastAPI — на диске старая версия файла или не совпала версия API. Запустите скрипт миграции (раздел выше), затем `git pull` + рестарт. |
| **Аптайм 0 или `"{\"seconds\":...}"`** | Двойное кодирование: старая `api_uptime` не знает про JSON-объект API 5. Запустите скрипт миграции — он заменяет функцию целиком. |
| **Все метрики нули + `NaN`, тема сброшена** | Синтаксическая ошибка в inline-JS (весь скрипт умер). Проверка: `node --check` (шаг 2 скрипта миграции). Рестарт FastAPI не поможет — HTML статический. |
| Данные нулевые | Откройте консоль браузера (F12). Если запросы к `/api/5/...` возвращают 404 — не совпала версия API между фронтом и бэкендом, запустите скрипт миграции. Если возвращают JSON, но дашборд не обновляется — кеш браузера (Ctrl+F5). |
| Диск отображается как 0 GB | Убедитесь, что в `curl http://127.0.0.1:61208/api/5/fs` есть разделы. Суммируются только разделы с `fs_type` не `squashfs`, `tmpfs`, `devtmpfs`, `overlay` и не `/snap/*`. |
| Не отображается статус бота | Проверьте, что контейнер `bocchi_bot` запущен: `docker ps`. Через бэкенд: `curl http://127.0.0.1:61211/api/5/containers`. |
| Графики не строятся | Подождите 10 секунд — графики заполняются историей. Убедитесь, что в консоли нет ошибок JavaScript. |
| Разные данные на разных устройствах | Кеш браузера: инкогнито или Ctrl+F5. Сам дашборд всегда актуален. |

## 🧹 Обновление дашборда

> [!Tip]
> Новый дашборд отдаётся **прямо из репозитория** (`/root/bocchi_bot/bocchi_dashboard.html`) — копия в `/var/www` для него не нужна:

```bash
cd /root/bocchi_bot
git pull
systemctl restart bocchi-dashboard
```

> [!Warning]
> После `git pull` локальные правки дашборда (включая применённый скрипт миграции) будут перезаписаны репозиторием. Если миграция ещё не вошла в основную ветку — запустите `/root/migrate_dashboard.sh` заново после каждого `git pull`.

> [!Warning]
> Скрипт `deploy.sh` очищает директорию, из которой запускается, и пересоздаёт окружение. Запускайте его **только в пустой папке** — никогда из `/root/bocchi_bot`, иначе будут удалены venv дашборда и локальные правки.

## 🙏 Благодарности

*   [Glances](https://github.com/nicolargo/glances) — инструмент сбора метрик.
*   [Chart.js](https://www.chartjs.org/) — библиотека для графиков.
*   Font Awesome — иконки.
