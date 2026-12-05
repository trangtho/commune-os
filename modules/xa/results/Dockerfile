# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
FROM python:3.12-slim
RUN apt-get update && apt-get install -y --no-install-recommends fonts-dejavu-core && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY pades.py service.py .
RUN groupadd -g 10001 signer && useradd -u 10001 -g signer -M signer && mkdir -p /data && chown signer:signer /data
USER 10001:10001
EXPOSE 3000
CMD ["python", "service.py"]
