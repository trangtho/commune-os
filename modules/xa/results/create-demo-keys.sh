#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
set -eu
umask 077
: "${RESULTS_P12_PASSWORD:?Set RESULTS_P12_PASSWORD in the environment first}"
[ "${#RESULTS_P12_PASSWORD}" -ge 12 ] || { echo 'Password too short'; exit 1; }
DEST=${1:-data/result-signing}
[ ! -e "$DEST" ] || { echo 'Refusing to replace existing signing keys'; exit 1; }
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
openssl req -x509 -newkey rsa:3072 -sha256 -nodes -days 365 -subj '/CN=CommuneOS Demo Root' \
  -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign,cRLSign' -keyout "$TMP/root.key" -out "$TMP/root.crt"
openssl req -new -newkey rsa:3072 -nodes -subj '/CN=CommuneOS Demo Signer' -keyout "$TMP/signer.key" -out "$TMP/signer.csr"
cat > "$TMP/extensions" <<'EOF'
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,nonRepudiation
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid,issuer
EOF
openssl x509 -req -in "$TMP/signer.csr" -CA "$TMP/root.crt" -CAkey "$TMP/root.key" -CAcreateserial \
  -days 180 -sha256 -extfile "$TMP/extensions" -out "$TMP/signer.crt"
openssl pkcs12 -export -inkey "$TMP/signer.key" -in "$TMP/signer.crt" -certfile "$TMP/root.crt" \
  -passout env:RESULTS_P12_PASSWORD -out "$TMP/signer.p12"
mkdir -p "$(dirname "$DEST")"
mkdir "$DEST"
cp "$TMP/root.crt" "$TMP/signer.p12" "$DEST/"
echo 'Created demo certificates; never commit the private keys. Configure container read access before startup.'
