#!/bin/sh
set -eu

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CODESIGN_DIR="$ROOT_DIR/.codesign"
KEYCHAIN="$CODESIGN_DIR/WorkspaceManagerLocal.keychain-db"
IDENTITY_NAME="Workspace Manager Local Code Signing"
P12_PASSWORD="workspace-manager"

mkdir -p "$CODESIGN_DIR"

if [ ! -f "$KEYCHAIN" ]; then
  security create-keychain -p '' "$KEYCHAIN"
fi

security unlock-keychain -p '' "$KEYCHAIN" >/dev/null

CURRENT_KEYCHAINS="$(security list-keychains -d user | tr -d '"')"
case "$CURRENT_KEYCHAINS" in
  *"$KEYCHAIN"*) ;;
  *) security list-keychains -d user -s "$KEYCHAIN" $CURRENT_KEYCHAINS ;;
esac

if ! security find-certificate -c "$IDENTITY_NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  cat > "$CODESIGN_DIR/openssl.cnf" <<EOF
[ req ]
distinguished_name = req_distinguished_name
x509_extensions = v3_codesign
prompt = no

[ req_distinguished_name ]
CN = $IDENTITY_NAME

[ v3_codesign ]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = codeSigning
subjectKeyIdentifier = hash
EOF

  openssl req -new -newkey rsa:2048 -nodes -x509 -days 3650 \
    -keyout "$CODESIGN_DIR/local-codesign.key" \
    -out "$CODESIGN_DIR/local-codesign.crt" \
    -config "$CODESIGN_DIR/openssl.cnf" >/dev/null 2>&1

  openssl pkcs12 -export \
    -inkey "$CODESIGN_DIR/local-codesign.key" \
    -in "$CODESIGN_DIR/local-codesign.crt" \
    -out "$CODESIGN_DIR/local-codesign.p12" \
    -passout "pass:$P12_PASSWORD" >/dev/null 2>&1

  security import "$CODESIGN_DIR/local-codesign.p12" \
    -k "$KEYCHAIN" \
    -P "$P12_PASSWORD" \
    -T /usr/bin/codesign >/dev/null

  security add-trusted-cert -r trustRoot -p codeSign \
    -k "$KEYCHAIN" \
    "$CODESIGN_DIR/local-codesign.crt" >/dev/null 2>&1 || true
fi

if ! security find-identity -v -p codesigning "$KEYCHAIN" | grep -F "$IDENTITY_NAME" >/dev/null; then
  if [ -f "$CODESIGN_DIR/local-codesign.crt" ]; then
    security add-trusted-cert -r trustRoot -p codeSign \
      -k "$KEYCHAIN" \
      "$CODESIGN_DIR/local-codesign.crt" >/dev/null 2>&1 || true
  fi
fi

security find-identity -v -p codesigning "$KEYCHAIN" | grep -F "$IDENTITY_NAME" >/dev/null
printf '%s\n' "$KEYCHAIN"
