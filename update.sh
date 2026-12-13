#!/usr/bin/env bash
# Points sources.json at Helium's newest release on GitHub.
# Prints the old and new version (equal when nothing is newer). Needs curl and jq.
# Uses $GITHUB_TOKEN when set, to stay clear of GitHub's limit on anonymous requests.
#
# It stops with an error on anything unexpected: a release with no single x86_64 AppImage, a
# download URL outside Helium's GitHub releases, or a missing sha256. A bad release never gets
# pinned.
set -euo pipefail
cd "$(dirname "$0")"

api=${HELIUM_RELEASE_API:-https://api.github.com/repos/imputnet/helium-linux/releases/latest}
auth=()
[ -n "${GITHUB_TOKEN:-}" ] && auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
release=$(curl -fsS --retry 3 "${auth[@]}" "$api")

# "latest" already leaves out drafts and pre-releases.
tag=$(jq -r '.tag_name' <<<"$release")
[[ $tag =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "update.sh: unexpected tag: $tag" >&2; exit 2; }
version=$tag

entry=$(jq -c --arg name "helium-$tag-x86_64.AppImage" \
  '[.assets[] | select(.name == $name)]' <<<"$release")
[ "$(jq length <<<"$entry")" = 1 ] \
  || { echo "update.sh: $tag has no single x86_64 AppImage" >&2; exit 2; }

url=$(jq -r '.[0].browser_download_url' <<<"$entry")
digest=$(jq -r '.[0].digest' <<<"$entry")
sha256=${digest#sha256:}
[[ $url == https://github.com/imputnet/helium-linux/releases/download/* ]] \
  || { echo "update.sh: unexpected download URL: $url" >&2; exit 2; }
[[ $digest == sha256:* && $sha256 =~ ^[0-9a-f]{64}$ ]] \
  || { echo "update.sh: malformed digest: $digest" >&2; exit 2; }

old=$(jq -r '.version' sources.json)
jq -n --arg version "$version" --arg url "$url" --arg sha256 "$sha256" \
  '{version: $version, url: $url, sha256: $sha256}' > sources.json.new
mv sources.json.new sources.json
echo "$old $version"
