# AI-assisted (Claude), TUR-11. Needs human review.
# The server as Cloud Run runs it.
FROM python:3.13-slim

WORKDIR /srv
ENV PYTHONUNBUFFERED=1

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app ./app

# Do not run as root
RUN useradd --no-create-home turimapp
USER turimapp

# Cloud Run chooses the port and passes it in PORT
CMD ["sh", "-c", "exec uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8080}"]
