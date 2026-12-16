#!/bin/zsh
# descarca logurile de pe iphone (conectat cu cablul, deblocat) in folderul logs/
cd "$(dirname "$0")/.."
DEVICE="${1:-iPhone - Alexandru}"
mkdir -p logs
xcrun devicectl device copy from --device "$DEVICE" \
  --domain-type appDataContainer --domain-identifier com.fitlingo.fitlingo.lite \
  --source Documents/logs --destination logs --quiet && ls -la logs
