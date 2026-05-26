#!/usr/bin/env sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
STATE_DIR="$INSTALLER_DIR/.state"
OUT_DIR="$INSTALLER_DIR/control-center"
OUT_FILE="$OUT_DIR/index.html"
COMPOSE_FILES="-f compose.yaml -f compose.low-resource.yaml"

mkdir -p "$STATE_DIR" "$OUT_DIR"

html_escape() {
  sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'
}

capture() {
  title="$1"
  shift
  printf '<section><h2>%s</h2><pre>' "$title" >> "$OUT_FILE"
  ("$@" 2>&1 || true) | html_escape >> "$OUT_FILE"
  printf '</pre></section>\n' >> "$OUT_FILE"
}

latest_backup="$(find "$INSTALLER_DIR/backups" -type f -name '*.dump' 2>/dev/null | sort | tail -n 1 || true)"
exam_day="off"
offline_mode="off"
[ -f "$STATE_DIR/exam-day-mode" ] && exam_day="on"
[ -f "$STATE_DIR/offline-mode" ] && offline_mode="on"

cat > "$OUT_FILE" <<EOF
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>SmartSchool Control Center</title>
  <style>
    body { margin: 0; font-family: Arial, sans-serif; background: #f8fafc; color: #0f172a; }
    header { background: #111827; color: white; padding: 28px; }
    main { max-width: 1180px; margin: 0 auto; padding: 24px; }
    .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 12px; margin-bottom: 18px; }
    .card, section { background: white; border: 1px solid #e5e7eb; border-radius: 8px; padding: 16px; }
    .card strong { display: block; font-size: 13px; color: #64748b; }
    .card span { display: block; margin-top: 8px; font-size: 22px; font-weight: 700; }
    h1, h2 { margin: 0 0 10px; }
    section { margin-bottom: 14px; }
    pre { white-space: pre-wrap; overflow: auto; font-size: 13px; line-height: 1.45; background: #f1f5f9; padding: 12px; border-radius: 6px; }
  </style>
</head>
<body>
  <header>
    <h1>SmartSchool Control Center</h1>
    <p>Generated at $(date -Iseconds)</p>
  </header>
  <main>
    <div class="grid">
      <div class="card"><strong>Exam Day Mode</strong><span>$exam_day</span></div>
      <div class="card"><strong>Offline/LAN Mode</strong><span>$offline_mode</span></div>
      <div class="card"><strong>Latest Backup</strong><span>$(basename "${latest_backup:-none}")</span></div>
      <div class="card"><strong>Installer</strong><span>$INSTALLER_DIR</span></div>
    </div>
EOF

cd "$INSTALLER_DIR"
capture "Docker Services" docker compose $COMPOSE_FILES ps
capture "Container Resource Snapshot" docker stats --no-stream
capture "Disk Usage" df -h "$INSTALLER_DIR"
capture "Backups" sh -c "ls -lh backups/*.dump 2>/dev/null | tail -n 12 || true"
capture "SmartProfile Ecosystem Status" docker compose $COMPOSE_FILES exec -T smartprofile-api node -e "fetch('http://127.0.0.1:4000/api/ecosystem/status').then(r=>r.text()).then(t=>console.log(t)).catch(e=>{console.error(e); process.exit(1)})"
capture "SmartAssessment Health" docker compose $COMPOSE_FILES exec -T smartassessment-app php -r "echo file_get_contents('http://smartassessment-nginx/ecosystem-health');"
capture "SmartExam Health" docker compose $COMPOSE_FILES exec -T smartexam-web node -e "fetch('http://127.0.0.1:3000/api/ecosystem-health').then(r=>r.text()).then(t=>console.log(t)).catch(e=>{console.error(e); process.exit(1)})"

cat >> "$OUT_FILE" <<EOF
  </main>
</body>
</html>
EOF

echo "Control Center generated: $OUT_FILE"
