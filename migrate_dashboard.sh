#!/usr/bin/env bash
# ============================================================
#  Миграция дашборда bocchi на Glances API 5 — «сшитая» версия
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
