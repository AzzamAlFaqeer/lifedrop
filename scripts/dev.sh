#!/usr/bin/env bash
# تشغيل محلي بأمر واحد: API في الذاكرة (pg-mem، ببيانات تجريبية) + تطبيق الويب.
# لا يحتاج Docker ولا PostgreSQL. المتطلبات: Node.js 22+ وFlutter 3.50+.
set -euo pipefail
cd "$(dirname "$0")/.."

PORT="${PORT:-3111}"
WEB_PORT="${WEB_PORT:-8081}"

node api/src/dev-memory.js &
API_PID=$!
trap 'kill "$API_PID" 2>/dev/null || true' EXIT

echo "waiting for api on :$PORT ..."
for _ in $(seq 1 40); do
  curl -sf "http://localhost:$PORT/health" >/dev/null 2>&1 && break
  sleep 0.5
done

echo "api ready on :$PORT (demo login: +966500000001 / password123)"
cd app
exec flutter run -d web-server --web-port "$WEB_PORT" --dart-define="API_BASE=http://localhost:$PORT"
