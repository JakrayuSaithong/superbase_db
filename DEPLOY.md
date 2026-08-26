# Supabase self-hosted @ 172.16.0.132

Stack = Supabase official docker compose (Envoy gateway, Postgres 17, Studio, Auth,
REST, Realtime, Storage, Functions, Supavisor pooler). ไม่มีการแก้ไฟล์ต้นฉบับ
นอกจาก `.env` + `nginx-*.conf`

## Ports (non-default)

| อะไร | Host port | หมายเหตุ |
|---|---|---|
| API gateway (Envoy) | `127.0.0.1:18000` | loopback เท่านั้น — เข้าได้ผ่าน nginx |
| Postgres (Supavisor session) | `54329` | LAN, ใช้แทน 5432 (Postgres ใน container ก็ใช้ 54329) |
| Postgres (Supavisor transaction) | `54330` | LAN, ใช้แทน 6543 |
| API (host nginx) | `18080` | http://172.16.0.132:18080 — reverse proxy, API paths เท่านั้น |
| Studio dashboard | `13000` | http://172.16.0.132:13000 — ต่อตรง ไม่ผ่าน proxy |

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

- Studio: http://172.16.0.132:13000 — **ไม่มี auth** (ดู Firewall ด้านล่าง)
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

## หน้าบ้าน (frontend)

CORS เปิดกว้าง (`allow_origin: .*`) — เรียกจาก origin ไหนก็ได้ ไม่ต้องตั้งอะไรเพิ่ม

### supabase-js

```sh
npm i @supabase/supabase-js
```

```js
import { createClient } from '@supabase/supabase-js'

// ค่าจริงอยู่ใน .env บน server (ANON_KEY) — อย่า commit
const supabase = createClient(
  import.meta.env.VITE_SUPABASE_URL,   // http://172.16.0.132:18080
  import.meta.env.VITE_SUPABASE_ANON_KEY
)

const { data, error } = await supabase.from('todos').select('*')
```

`.env` ของหน้าบ้าน:
```
VITE_SUPABASE_URL=http://172.16.0.132:18080
VITE_SUPABASE_ANON_KEY=<ANON_KEY จาก .env บน server>
```

### เรียกตรงด้วย fetch / curl

```sh
# REST
curl "http://172.16.0.132:18080/rest/v1/todos?select=*" \
  -H "apikey: $ANON_KEY" -H "Authorization: Bearer $ANON_KEY"

# Auth: signup
curl -X POST "http://172.16.0.132:18080/auth/v1/signup" \
  -H "apikey: $ANON_KEY" -H "Content-Type: application/json" \
  -d '{"email":"a@b.com","password":"secret123"}'

# Edge function
curl "http://172.16.0.132:18080/functions/v1/hello" \
  -H "Authorization: Bearer $ANON_KEY"
```

ทุก request ต้องมี header `apikey` (REST/Auth/Storage) หรือ `Authorization: Bearer`
(Functions) ไม่งั้น Envoy ตอบ 401

### เปิด Studio (หน้าเว็บ Supabase)

เปิดเบราว์เซอร์ไป `http://172.16.0.132:13000` — ต่อ container ตรง ไม่ผ่าน nginx

ใช้ได้ครบเหมือนบนเว็บ: Table Editor, SQL Editor, Auth users, Storage

> ⚠️ Studio ที่ port นี้ **ไม่มี basic auth** (auth อยู่ที่ Envoy ซึ่งเราไม่ได้ผ่าน)
> ใครเข้าถึง 172.16.0.132:13000 ได้ = admin เต็มสิทธิ์บน DB
> ให้จำกัดด้วย firewall ตามด้านล่าง

## Firewall

| port | เปิดให้ใคร |
|---|---|
| `18080` (API) | เครื่องที่รันหน้าบ้าน / ทั้ง LAN |
| `13000` (Studio) | **จำกัดเฉพาะ IP ของคุณ** — ไม่มี auth |
| `54329` / `54330` (Postgres) | เฉพาะเครื่องที่ต้องต่อ DB |

ตัวอย่าง (ufw):
```sh
sudo ufw allow 18080/tcp
sudo ufw allow from <your-ip> to any port 13000 proto tcp
sudo ufw allow from <your-ip> to any port 54329 proto tcp
```

port อื่นไม่ได้ publish (Envoy อยู่ที่ 127.0.0.1 เท่านั้น)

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
