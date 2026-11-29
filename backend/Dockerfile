FROM python:3.13-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY monitor.py .
# serviceAccountKey.json must be bind-mounted at runtime:
#   docker run -v /path/to/key.json:/app/serviceAccountKey.json ...

CMD ["python", "-u", "monitor.py"]
