#!/bin/bash
# Fills in your real details everywhere at once (website pages, update feed, app settings).
# Usage:
#   scripts/set-config.sh --domain melcolm.app --email you@example.com --name "Your Legal Name" \
#     --country "Canada" --monthly "https://STORE.lemonsqueezy.com/buy/AAA" --lifetime "https://STORE.lemonsqueezy.com/buy/BBB" \
#     --download "https://melcolm.app/downloads/MelcolmAIO-2.70.zip"
# Any option you leave out stays a REPLACE placeholder. Safe to run again with more options later.
set -e
cd "$(dirname "$0")/.."
FILES=(site/*.html site/latest.json Sources/MelcolmAIO/Licensing.swift Info.plist)
sub() { # sub TOKEN VALUE
  [ -z "$2" ] && return
  V="$2" T="$1" perl -pi -e 's/\Q$ENV{T}\E/$ENV{V}/g' "${FILES[@]}"
  echo "set $1"
}
while [ $# -gt 0 ]; do
  case "$1" in
    --domain)   DOMAIN="$2";; --email) EMAIL="$2";; --name) NAME="$2";; --country) COUNTRY="$2";;
    --monthly)  MONTHLY="$2";; --lifetime) LIFETIME="$2";; --download) DOWNLOAD="$2";;
    *) echo "Unknown option $1"; exit 1;;
  esac
  shift 2
done
sub REPLACE-DOMAIN "$DOMAIN"
sub REPLACE_EMAIL "$EMAIL"
sub REPLACE_LEGAL_NAME "$NAME"
sub REPLACE_COUNTRY "$COUNTRY"
sub REPLACE_CHECKOUT_MONTHLY "$MONTHLY"
sub REPLACE_CHECKOUT_LIFETIME "$LIFETIME"
sub REPLACE_DOWNLOAD_URL "$DOWNLOAD"
echo; ./scripts/check-launch.sh || true
