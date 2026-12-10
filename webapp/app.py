"""
Web app mẫu cho đề tài Auto Healing (Phương án B - ĐATK I).

Endpoint:
  GET /         -> thông tin app
  GET /health   -> 200 {"status": "ok"} khi app khỏe
  GET /crash    -> process thoát ngay (container chuyển sang Exited)
  GET /hang     -> app bị treo, không phản hồi request nào nữa (container vẫn Running)

Lưu ý: app phải chạy 1 worker, 1 thread (xem Dockerfile) để khi /hang
thì /health cũng không trả lời -> bên giám sát phát hiện bằng timeout.
"""
import logging
import os
import signal
import socket
import sys
import time
from datetime import datetime, timezone

from flask import Flask, jsonify

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    stream=sys.stdout,
)
log = logging.getLogger("webapp")

app = Flask(__name__)
START_TIME = time.time()


def _on_sigterm(signum, frame):
    # Python chạy là PID 1 trong container nên không tự thoát khi nhận SIGTERM:
    # docker stop/restart sẽ phải đợi 10s rồi SIGKILL. Bắt SIGTERM để thoát ngay,
    # giúp thời gian phục hồi đo được phản ánh đúng (kể cả khi app đang bị /hang).
    log.info("Nhan SIGTERM -> tat app")
    sys.stdout.flush()
    os._exit(0)


signal.signal(signal.SIGTERM, _on_sigterm)


@app.get("/")
def index():
    return jsonify(
        app="auto-healing-demo",
        hostname=socket.gethostname(),
        endpoints=["/health", "/crash", "/hang"],
    )


@app.get("/health")
def health():
    return jsonify(
        status="ok",
        uptime_seconds=round(time.time() - START_TIME, 1),
        time=datetime.now(timezone.utc).isoformat(),
    ), 200


@app.get("/crash")
def crash():
    log.error("Nhan /crash -> process thoat voi exit code 1")
    sys.stdout.flush()
    # os._exit giết process ngay lập tức (không qua xử lý exception của Flask),
    # nên container sẽ dừng hẳn.
    os._exit(1)


@app.get("/hang")
def hang():
    log.warning("Nhan /hang -> app bi treo, khong phan hoi nua")
    sys.stdout.flush()
    # Chiếm luồng xử lý duy nhất mãi mãi -> mọi request sau (kể cả /health) bị treo.
    while True:
        time.sleep(3600)


if __name__ == "__main__":
    # Chạy thử trên máy (Windows): 1 thread để /hang chặn được /health.
    port = int(os.environ.get("PORT", 5000))
    app.run(host="0.0.0.0", port=port, threaded=False)
