# Supabase self-hosted @ 172.16.0.132

Stack = Supabase official docker compose (Envoy gateway, Postgres 17, Studio, Auth,
REST, Realtime, Storage, Functions, Supavisor pooler). ไม่มีการแก้ไฟล์ต้นฉบับ
นอกจาก `.env` + `nginx-*.conf`

## Ports (non-default)

| อะไร | Host port | หมายเหตุ |
|---|---|---|
| API gateway (Envoy) | `127.0.0.1:18000` | loopback เท่านั้น — host nginx เป็นทางเข้าเดียว |
| Postgres (Supavisor session) | `54329` | LAN, ใช้แทน 5432 (Postgres ใน container ก็ใช้ 54329) |
| Postgres (Supavisor transaction) | `54330` | LAN, ใช้แทน 6543 |
| Public HTTP | `18080` (host nginx) | http://172.16.0.132:18080 |

## Deploy

```sh
# 1) copy โปรเจกต์ขึ้น server
rsync -av --delete ./ user@172.16.0.132:/opt/supabase/

# 2) บน server — ติดตั้ง docker ถ้ายังไม่มี
ssh user@172.16.0.132
cd /opt/supabase
sh setup.sh --skip-deps   # ข้ามได้ถ้ามี docker แล้ว; ที่นี่ .env ทำไว้ครบแล้ว

# 3) start
docker compose up -d
docker compose ps
```

## Host nginx

```sh
sudo cp nginx-map-upgrade.conf /etc/nginx/conf.d/00-upgrade-map.conf   # ครั้งเดียว
sudo cp nginx-supabase.conf    /etc/nginx/conf.d/supabase.conf
sudo nginx -t && sudo systemctl reload nginx
```

ถ้า nginx บน host มี `map $http_upgrade $connection_upgrade` อยู่แล้ว ให้ข้าม
ไฟล์ `00-upgrade-map.conf` (นิยามซ้ำจะทำให้ `nginx -t` fail)

SELinux (RHEL family) ต้องเปิดให้ nginx ต่อ upstream:
```sh
sudo setsebool -P httpd_can_network_connect 1
```

## เข้าใช้งาน

- Studio / API: http://172.16.0.132:18080 (basic auth: `DASHBOARD_USERNAME` / `DASHBOARD_PASSWORD` ใน `.env`)
- REST: `http://172.16.0.132:18080/rest/v1/...`
- Auth: `http://172.16.0.132:18080/auth/v1/...`
- Realtime: `ws://172.16.0.132:18080/realtime/v1/websocket`
- Storage: `http://172.16.0.132:18080/storage/v1/...`
- Functions: `http://172.16.0.132:18080/functions/v1/hello`

Client config:
```
SUPABASE_URL=http://172.16.0.132:18080
SUPABASE_ANON_KEY=<ANON_KEY หรือ SUPABASE_PUBLISHABLE_KEY จาก .env>
```

Postgres ตรง (จาก LAN):
```
postgres://postgres.local:<POSTGRES_PASSWORD>@172.16.0.132:54329/postgres   # session
postgres://postgres.local:<POSTGRES_PASSWORD>@172.16.0.132:54330/postgres   # transaction
```
(`local` = `POOLER_TENANT_ID`)

## Firewall

เปิดแค่ `18080` และ `54329`/`54330` (ถ้าต้องต่อ DB จากเครื่องอื่น) — port อื่นไม่ได้ publish

## หมายเหตุ

- secrets/keys ใน `.env` gen ไว้แล้ว (`utils/generate-keys.sh`, `utils/add-new-auth-keys.sh`)
  ถ้าต้องการ rotate: รันสองสคริปต์นั้นด้วย `--update-env` แล้ว `docker compose up -d --force-recreate`
- `.env` ไม่ควร commit — อยู่ใน `.gitignore` แล้ว
- HTTPS: ถ้ามี domain จริงในอนาคต ใช้ `sh run.sh config add nginx` (Let's Encrypt) หรือ
  ใส่ cert ใน host nginx เอง แล้วแก้ `SUPABASE_PUBLIC_URL`/`API_EXTERNAL_URL`/`SITE_URL` เป็น https
- Logs/analytics (Logflare + Vector) ไม่ได้เปิด: `sh run.sh config add logs`

## Smoke test

```sh
sh smoke.sh                       # ยิงที่ http://172.16.0.132:18080
sh smoke.sh http://127.0.0.1:18000  # ทดสอบข้าม nginx (บน server)
```
