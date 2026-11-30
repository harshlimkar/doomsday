FROM python:3.13-slim

WORKDIR /app

# Install dependencies
COPY backend/requirements.txt requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

# Copy backend source files
COPY backend/ .

ENV PORT=10000
EXPOSE 10000

CMD ["python", "-u", "monitor.py"]
