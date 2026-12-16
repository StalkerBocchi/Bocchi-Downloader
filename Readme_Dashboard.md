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
* **Аптайм** — строка Glances конвертируется в секунды;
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

Проверьте работу: `curl http://127.0.0.1:61208/api/4/cpu` → должен вернуть JSON.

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
curl -s http://127.0.0.1:61211/api/4/uptime        # число секунд
curl -s http://127.0.0.1:61211/api/4/cpu | head -c 100
curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:61209/   # 200
```

## ⚙️ Проблемы и решения

| Проблема | Решение |
|---|---|
| Сайт отдаёт **502** | FastAPI не отвечает: `systemctl status bocchi-dashboard`. `203/EXEC` + «venv/bin/python: No such file» — пересоздать venv (шаг 3). `status=1` — проверить синтаксис (см. TIP выше). |
| `curl http://127.0.0.1:61208/api/4/cpu` не работает | Glances не запущен: `systemctl status glances`. |
| **Пинг `-1`** | Сервис работает, но не достучался до `music.yandex.ru`. Проверьте `curl -I https://music.yandex.ru` с сервера. |
| `ModuleNotFoundError: httpx` | На диске старая версия `Dashboard_Endpoint.py`. Обновите репозиторий: `git pull`, затем `systemctl restart bocchi-dashboard`. |
| `{"detail":"Not Found"}` на порту 61209 | Путь не зарегистрирован в FastAPI — вероятно, на диске старая версия файла. `git pull` + рестарт. На порту 61212 — Nginx не проксирует `/api/` в Glances, проверьте конфиг. |
| Данные нулевые | Откройте консоль браузера (F12). Если запросы к `/api/4/...` возвращают 404 — проблема в Nginx. Если возвращают JSON, но дашборд не обновляется — возможно, кеш браузера (Ctrl+F5). |
| Диск отображается как 0 GB | Убедитесь, что в `curl http://127.0.0.1:61208/api/4/fs` есть разделы. Суммируются только разделы с `fs_type` не `squashfs`, `tmpfs`, `devtmpfs`, `overlay` и не `/snap/*`. |
| Не отображается статус бота | Проверьте, что контейнер `bocchi_bot` запущен: `docker ps`. Через бэкенд: `curl http://127.0.0.1:61211/api/4/containers`. |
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

Затем обновите страницу в браузере (Ctrl+F5). Копия в `/var/www/dashboard/index.html` нужна только старому дашборду на порту 61212 — его можно обновить так:

```bash
curl -o /var/www/dashboard/index.html https://raw.githubusercontent.com/StalkerBocchi/Bocchi-Downloader/main/bocchi_dashboard.html
```

> [!Warning]
> Скрипт `deploy.sh` очищает директорию, из которой запускается, и пересоздаёт окружение. Запускайте его **только в пустой папке** — никогда из `/root/bocchi_bot`, иначе будут удалены venv дашборда и локальные правки.

## ⬆️ Миграция на Glances 5.x (API версии 5)

> [!Important]
> Этот раздел нужен, только если вы обновили Glances до версии **5.0.0 или новее** (`glances --version` показывает `Glances API version: 5`), а дашборд собран под старое API. Симптомы: карточки показывают нули или NaN, «Непрерывный ритм» выводит сырой JSON, а запросы `curl http://127.0.0.1:61208/api/4/cpu` возвращают `{"detail":"Not Found"}`.

### Что изменилось в API 5

* Префикс всех эндпоинтов сменился с `/api/4/` на `/api/5/`;
* Списковые ответы (`fs`, `network`) теперь завёрнуты в поле `data`: `{"data": [...]}`;
* `uptime` возвращает объект вида `{"seconds": ..., "time_since_update": ...}`, а не число;
* `fs_type` приходит в нижнем регистре (`squashfs`, а не `Squashfs`).

### Автоматическая миграция (рекомендуется)

Единый идемпотентный скрипт: правит три файла, делает бэкапы с меткой времени, рестартует сервис и проверяет всю цепочку. Можно запускать повторно — повторные запуски ничего не задвоят.

Сохраните скрипт как `/root/migrate_dashboard.sh` и запустите:

```bash
nano /root/migrate_dashboard.sh   # вставить скрипт ниже, сохранить
bash /root/migrate_dashboard.sh
```

```bash
#!/usr/bin/env bash
# ============================================================
#  Миграция дашборда bocchi на Glances API 5
#  Идемпотентна: безопасно запускать повторно.
#  Бэкапы: <файл>.bak_<метка времени> рядом с оригиналом.
# ============================================================
set -u
BASE='/root/bocchi_bot'
STAMP=$(date +%Y%m%d_%H%M%S)

echo "================== 1. МИГРАЦИЯ ФАЙЛОВ =================="
python3 - <<'MIGRATION_EOF'
import shutil, time

BASE = '/root/bocchi_bot'
STAMP = time.strftime('%Y%m%d_%H%M%S')
changed = []

def backup(path):
    shutil.copy2(path, f'{path}.bak_{STAMP}')

def patch(path, rules, label):
    s = open(path, encoding='utf-8').read()
    orig = s
    for old, new in rules:
        s = s.replace(old, new)
    if s != orig:
        backup(path)
        open(path, 'w', encoding='utf-8').write(s)
        changed.append(label)
        print(f'[OK]   {label}: правки внесены')
    else:
        print(f'[SKIP] {label}: уже в целевом состоянии')

# 1. FastAPI: декораторы и исходящие вызовы в Glances -> api/5
patch(f'{BASE}/Dashboard_Endpoint.py', [
    ('api/4', 'api/5'),
], 'Dashboard_Endpoint.py')

# 2. Фронтенд: версия API + новая структура ответов Glances 5
patch(f'{BASE}/bocchi_dashboard.html', [
    # версия API в генераторе URL
    ('${API_BASE}/4/${endpoint}', '${API_BASE}/5/${endpoint}'),
    # сеть: массив теперь в поле data
    ("const iface = data.find(i => i.interface_name === 'ens3') || data[0];",
     "const arr = Array.isArray(data) ? data : (data.data || []);\n"
     "            const iface = arr.find(i => i.interface_name === 'ens3') || arr[0];"),
    # диск: обход массива из поля data
    ('for (const fs of data) {',
     "const arr = Array.isArray(data) ? data : (data.data || []);\n"
     "            for (const fs of arr) {"),
    # диск: в API 5 fs_type приходит в нижнем регистре
    ("if (type === 'Squashfs' || type === 'Tmpfs' || type === 'devtmpfs' || type === 'overlay' || mnt.startsWith('/snap/')) continue;",
     "if (['squashfs','tmpfs','devtmpfs','overlay'].includes(type.toLowerCase()) || mnt.startsWith('/snap/')) continue;"),
    # uptime: API 5 возвращает объект с полем seconds
    ('parseUptimeToRussian(data);',
     'parseUptimeToRussian(typeof data === "number" ? data : (data.seconds || 0));'),
    # страховка от следов прошлых частичных правок
    ('data.data.find', 'data.find'),
], 'bocchi_dashboard.html')

# 3. Документация
patch(f'{BASE}/Readme_Dashboard.md', [
    ('api/4', 'api/5'),
], 'Readme_Dashboard.md')

if not changed:
    print('Файлы уже в целевом состоянии — миграция не потребовалась.')
MIGRATION_EOF

echo ""
echo "================== 2. РЕСТАРТ СЕРВИСА =================="
systemctl restart bocchi-dashboard
sleep 4
systemctl is-active bocchi-dashboard

echo ""
echo "================== 3. ПРОВЕРКА ЦЕПОЧКИ =================="
fail=0

echo "--- Glances напрямую (порт 61208) ---"
r=$(curl -s http://127.0.0.1:61208/api/5/cpu | head -c 60)
echo "cpu:    $r";   [[ "$r" == *total* ]] || fail=1

r=$(curl -s http://127.0.0.1:61208/api/5/uptime | head -c 60)
echo "uptime: $r";   [[ "$r" == *seconds* ]] || fail=1

echo "--- Прокси FastAPI (порт 61211) ---"
for ep in cpu uptime mem fs network; do
  r=$(curl -s "http://127.0.0.1:61211/api/5/$ep" | head -c 60)
  echo -e "$ep:\t$r"
  if [[ "$r" == *"Unavailable"* || -z "$r" ]]; then fail=1; fi
done

echo "--- Через Nginx, как это делает браузер (порт 61209) ---"
r=$(curl -s http://127.0.0.1:61209/api/5/cpu | head -c 60)
echo "cpu:    $r";   [[ "$r" == *total* ]] || fail=1

echo ""
echo "================== 4. КОНТРОЛЬ ФАЙЛОВ =================="
echo "Остатков api/4 в коде быть не должно:"
grep -rn "api/4" "$BASE" --exclude-dir=venv --exclude-dir=__pycache__ --exclude="*.bak_*" && fail=1 || echo "(чисто)"
echo "Ключевые правки фронта на месте (ожидается 2 / 1 / 1):"
grep -c "Array.isArray(data)" "$BASE/bocchi_dashboard.html"
grep -c 'data.seconds'        "$BASE/bocchi_dashboard.html"
grep -c 'toLowerCase()'       "$BASE/bocchi_dashboard.html"

echo ""
if [ "$fail" -eq 0 ]; then
  echo "================== ИТОГ: ВСЁ ОК =================="
  echo "Миграция завершена. Осталось: Ctrl+F5 в браузере"
  echo "(или вкладка инкогнито, чтобы сбросить кеш JS)."
else
  echo "=============== ИТОГ: ЕСТЬ ПРОБЛЕМЫ ==============="
  echo "Найдены строки без живого JSON — см. вывод выше,"
  echo "какой именно эндпоинт вернул ошибку или пустоту."
fi
```

### Что именно меняет скрипт

| Файл | Правка | Зачем |
|---|---|---|
| `Dashboard_Endpoint.py` | Все `api/4` → `api/5` (декораторы маршрутов и `f"{GLANCES}/api/4/..."`) | FastAPI должен и принимать запросы на `/api/5/...`, и ходить в Glances по новому префиксу |
| `bocchi_dashboard.html` | `${API_BASE}/4/` → `${API_BASE}/5/` в `apiUrl()` | Фронтенд запрашивает те же публичные пути |
| `bocchi_dashboard.html` | Разворачивание `data.data` в `fetchFs` и `fetchNetwork` | Списки теперь внутри поля `data` |
| `bocchi_dashboard.html` | Сравнение `fs_type` без учёта регистра | В API 5 значения в нижнем регистре |
| `bocchi_dashboard.html` | `parseUptimeToRussian(data.seconds)` с проверкой типа | `uptime` теперь объект |
| `Readme_Dashboard.md` | Все `api/4` → `api/5` | Чтобы документация не сбивала с толку |

> [!Warning]
> После миграции **обязательно** `Ctrl+F5` на странице дашборда (или вкладка инкогнито): браузер держит старый JS в кеше и без жёсткой перезагрузки продолжит стучаться на `/api/4/` — метрики будут казаться сломанными, хотя сервер уже отвечает.

### Критерии успеха

* Скрипт завершается вердиктом «ИТОГ: ВСЁ ОК»;
* Все пять эндпоинтов (`cpu`, `uptime`, `mem`, `fs`, `network`) на порту 61211 возвращают живой JSON;
* На дашборде: CPU показывает реальную загрузку, ОЗУ — занято/свободно/всего, диск — не 0 GB, сеть — ненулевые KB/s (первый цикл обновления может дать 0 — скорость считается по разнице между двумя опросами), «Непрерывный ритм» — текстом, а не JSON.

### Откат

Бэкапы лежат рядом с оригиналами (`*.bak_<метка времени>`). Вернуть состояние до миграции:

```bash
cd /root/bocchi_bot
cp Dashboard_Endpoint.py.bak_<метка> Dashboard_Endpoint.py
cp bocchi_dashboard.html.bak_<метка> bocchi_dashboard.html
systemctl restart bocchi-dashboard
```

> [!TIP]
> После отката не забудьте и браузер: `Ctrl+F5`.

## 🙏 Благодарности

*   [Glances](https://github.com/nicolargo/glances) — инструмент сбора метрик.
*   [Chart.js](https://www.chartjs.org/) — библиотека для графиков.
*   Font Awesome — иконки.
