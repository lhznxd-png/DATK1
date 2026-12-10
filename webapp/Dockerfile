FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=5000

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app.py .

EXPOSE 5000

# Chạy thẳng Flask, 1 thread, python là PID 1:
#  - /crash -> os._exit(1) -> PID 1 chết -> container Exited (exit code 1)
#  - /hang  -> luồng duy nhất bị chiếm -> /health timeout, container vẫn Running
CMD ["python", "app.py"]
