# ĐATK I – Auto Healing cho ứng dụng web (Phương án B)

## Cấu trúc
```
.
├── docker-compose.yml
├── webapp/            # Phần 1: web app mẫu + Docker
│   ├── app.py
│   ├── requirements.txt
│   └── Dockerfile
├── scripts/
│   └── test_webapp.ps1   # kiểm thử tự động các kịch bản
└── monitor/           # Phần 2: chương trình giám sát (bạn còn lại)
```

## Web app mẫu (Flask)

| Endpoint  | Hành vi | Trạng thái container |
|-----------|---------|----------------------|
| `GET /health` | `200 {"status":"ok", "uptime_seconds":..}` | Running |
| `GET /crash`  | `os._exit(1)` – process chết ngay | **Exited (1)** |
| `GET /hang`   | chiếm luồng xử lý duy nhất mãi mãi → mọi request sau, kể cả `/health`, đều treo | **vẫn Running** nhưng không phản hồi |

App chạy **1 thread** (`threaded=False`), nên `/hang` mới làm `/health` bị treo.
`restart: "no"` trong compose để chứng minh Docker tự nó không xử lý được trường hợp treo.

## Quy ước dùng chung với phần giám sát
- URL health: `http://localhost:5000/health` (từ container khác trong compose: `http://webapp:5000/health`)
- Tên container: `webapp`
- Lỗi cần phát hiện:
  - **crash**: request bị từ chối kết nối (ConnectionError) / container ở trạng thái `exited`
  - **hang**: request quá timeout (ví dụ 3–5 s) trong khi container vẫn `running`
- Restart bằng Docker SDK: `docker.from_env().containers.get("webapp").restart()`

## Chạy

Chạy thử trên máy (không cần Docker):
```powershell
pip install flask
python webapp\app.py
```

Chạy bằng Docker:
```powershell
docker compose up -d --build
docker ps
```

## Kiểm thử tự động
```powershell
powershell -ExecutionPolicy Bypass -File scripts\test_webapp.ps1
```
Chạy 6 kịch bản (bình thường, hang, crash, docker stop, và so sánh với `restart: unless-stopped`), in bảng PASS/FAIL.

App bắt SIGTERM để thoát ngay: `docker stop`/`docker restart` mất < 1 s thay vì đợi 10 s,
nên thời gian phục hồi mà phần giám sát đo được không bị cộng thêm 10 s.

## Kịch bản thử bằng tay
```powershell
curl.exe http://localhost:5000/health
curl.exe -m 2 http://localhost:5000/hang      # sau đó /health sẽ timeout
curl.exe -m 3 http://localhost:5000/health
docker restart webapp                          # việc mà monitor sẽ làm tự động
curl.exe http://localhost:5000/crash
docker ps -a --filter name=webapp              # thấy Exited (1)
docker start webapp
```

So sánh: đặt `restart: unless-stopped` trong compose → Docker tự cứu được **crash** nhưng **không** cứu được **hang**.
