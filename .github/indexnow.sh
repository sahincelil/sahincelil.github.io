#!/usr/bin/env bash
# Mağaza yayına girince sitemap.xml'deki adresleri IndexNow ile Bing, Yandex ve
# diğer IndexNow arama motorlarına bildirir. Hesap, şifre veya ücret gerekmez:
# sahiplik kökteki <anahtar>.txt dosyasıyla kanıtlanır.
# Yerel deneme: SITE=http://localhost:8000 DRY_RUN=1 bash .github/indexnow.sh
set -euo pipefail
cd "$(dirname "$0")/.."

HOST="sahincelil.github.io"
SITE="${SITE:-https://$HOST}"
ENDPOINT="https://api.indexnow.org/indexnow"
WAIT_SECONDS="${WAIT_SECONDS:-600}"

KEYFILE=$(ls | grep -E '^[0-9a-f]{32}\.txt$' | head -n1 || true)
[ -n "$KEYFILE" ] || { echo "Anahtar dosyası bulunamadı"; exit 1; }
KEY="${KEYFILE%.txt}"

mapfile -t URLS < <(grep -oE '<loc>[^<]+</loc>' sitemap.xml | sed -E 's#</?loc>##g')
[ "${#URLS[@]}" -gt 0 ] || { echo "sitemap.xml içinde adres yok"; exit 1; }

# Bu push'un yayına çıkmasını bekle: canlı anahtar dosyası ve canlı sitemap,
# depodakiyle aynı olmalı (eski bir yayına bildirim gönderilmez).
deadline=$(( $(date +%s) + WAIT_SECONDS ))
until [ "$(curl -fsS -m 20 "$SITE/$KEYFILE" 2>/dev/null || true)" = "$KEY" ] \
   && [ "$(curl -fsS -m 20 "$SITE/sitemap.xml" 2>/dev/null || true)" = "$(cat sitemap.xml)" ]; do
  if [ "$(date +%s)" -ge "$deadline" ]; then
    echo "Site ${WAIT_SECONDS} sn içinde güncellenmedi; bildirim gönderilmedi."; exit 1
  fi
  echo "Yayın bekleniyor..."; sleep 20
done

BODY=$(python3 - "$HOST" "$KEY" "https://$HOST/$KEYFILE" "${URLS[@]}" <<'PY'
import json, sys
host, key, loc, *urls = sys.argv[1:]
print(json.dumps({"host": host, "key": key, "keyLocation": loc, "urlList": urls}))
PY
)
echo "Bildirilecek ${#URLS[@]} adres:"; printf '  %s\n' "${URLS[@]}"

if [ "${DRY_RUN:-0}" = "1" ]; then
  echo "DRY_RUN: gönderilmedi"; echo "$BODY"; exit 0
fi

code=$(curl -sS -m 30 -o /tmp/indexnow.out -w '%{http_code}' -X POST "$ENDPOINT" \
  -H 'Content-Type: application/json; charset=utf-8' --data "$BODY")
echo "IndexNow yanıtı: HTTP $code"; cat /tmp/indexnow.out 2>/dev/null || true
case "$code" in 200|202) exit 0 ;; *) exit 1 ;; esac
