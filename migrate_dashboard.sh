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
