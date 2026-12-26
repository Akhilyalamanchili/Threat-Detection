FROM python:3.12-slim
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends libgl1 libglib2.0-0 libgomp1 && rm -rf /var/lib/apt/lists/*
COPY phase4/requirements.txt phase4/requirements.txt
RUN pip install --no-cache-dir uv && uv pip install --system --torch-backend cpu -r phase4/requirements.txt
RUN useradd --create-home nagar && mkdir -p /app/.phase4 && chown nagar /app/.phase4
COPY . .
USER nagar
ENV PORT=8766
EXPOSE 8766
CMD ["sh", "start.sh"]
