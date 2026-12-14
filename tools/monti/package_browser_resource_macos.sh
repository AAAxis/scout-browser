#!/usr/bin/env bash
set -euo pipefail

BROWSER_DIR="${1:-out/Release-dmg}"
VERSION="${2:-1.0.0}"
OUT_DIR="${3:-resource-release}"
ARCHIVE_NAME="${4:-Scout-Web-mac-arm64.zip}"
MANIFEST_NAME="${5:-latest-mac-arm64.json}"

browser_root="$(cd "${BROWSER_DIR}" && pwd)"
app_path=""
for candidate in \
  "${browser_root}/Scout Web.app" \
  "${browser_root}/Monti Browser.app" \
  "${browser_root}/Monti.app" \
  "${browser_root}/Chromium.app"; do
  if [[ -d "${candidate}" ]]; then
    app_path="${candidate}"
    break
  fi
done

# Falls back to any *.app bundle in the output dir. The bundle name follows
# BRANDING's PRODUCT_FULLNAME at build time, so it changes on every rebrand
# and the named candidates above will eventually be stale again -- this is
# what actually keeps packaging working across that, same as
# managedBrowserAppPath()'s equivalent scan in monti-gate/electron/main.cjs.
if [[ -z "${app_path}" ]]; then
  # Only the browser bundle has Contents/Frameworks; the Helper bundles
  # sitting beside it in the output dir do not. Without that test the glob
  # picks "<Product> Helper (Alerts).app" -- it sorts before "<Product>.app",
  # because the space in the helper names sorts before the dot -- and we would
  # publish a 1.7MB helper stub as the browser. Checking structure rather than
  # the name is what keeps this working across the next rebrand.
  for candidate in "${browser_root}"/*.app; do
    if [[ -d "${candidate}/Contents/Frameworks" ]]; then
      app_path="${candidate}"
      break
    fi
  done
fi

if [[ -z "${app_path}" ]]; then
  echo "No browser app found in ${browser_root}. Expected Scout Web.app, Monti Browser.app, Monti.app, or any *.app bundle." >&2
  exit 1
fi

mkdir -p "${OUT_DIR}"
stage="${OUT_DIR}/Monti Browser"
archive_path="${OUT_DIR}/${ARCHIVE_NAME}"
manifest_path="${OUT_DIR}/${MANIFEST_NAME}"

node "$(dirname "$0")/check_browser_features.cjs" "${app_path}"

rm -rf "${stage}" "${archive_path}"
mkdir -p "${stage}"
ditto "${app_path}" "${stage}/$(basename "${app_path}")"
ditto -c -k --sequesterRsrc --keepParent "${stage}/$(basename "${app_path}")" "${archive_path}"

sha512="$(openssl dgst -sha512 -binary "${archive_path}" | openssl base64 -A)"
size="$(stat -f '%z' "${archive_path}")"
release_date="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"

node - "${manifest_path}" "${VERSION}" "${ARCHIVE_NAME}" "${sha512}" "${size}" "${release_date}" <<'NODE'
const fs = require('fs');
const [manifestPath, version, url, sha512, size, releaseDate] = process.argv.slice(2);
fs.writeFileSync(manifestPath, JSON.stringify({
  version,
  url,
  sha512,
  size: Number(size),
  releaseDate,
}, null, 2));
NODE

echo "Created ${archive_path}"
echo "Created ${manifest_path}"
echo "Upload keys:"
echo "  resources/browser/${ARCHIVE_NAME}"
echo "  resources/browser/${MANIFEST_NAME}"
