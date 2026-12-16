#!/bin/bash
# Lists every placeholder that still needs a real value, and any draft banners left on legal pages.
cd "$(dirname "$0")/.."
LEFT=$(grep -rnoE "REPLACE[-_][A-Z_]+" site Sources/MelcolmAIO/Licensing.swift Info.plist | grep -v "data-draft" | sort -u)
DRAFTS=$(grep -ln "data-draft" site/*.html)
if [ -z "$LEFT" ] && [ -z "$DRAFTS" ]; then echo "Ready: no placeholders or draft banners left."; exit 0; fi
[ -n "$LEFT" ] && { echo "Placeholders still to fill:"; echo "$LEFT" | sed 's/^/  /'; }
[ -n "$DRAFTS" ] && { echo "Draft banners still to delete after a legal check:"; echo "$DRAFTS" | sed 's/^/  /'; }
exit 1
