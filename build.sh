#!/usr/bin/env bash
# Builds NewFawn.mpackage, the file players drop into Mudlet to install New Fawn.
#
#   ./build.sh          builds NewFawn.mpackage with version "dev-<commit>"
#   ./build.sh 1.2.0    builds NewFawn.mpackage with version "1.2.0"
#
# A .mpackage is just a zip holding a config.lua (the package's name and
# details) and a Mudlet XML file. The XML is generated here from script.lua and
# stats.lua, so those two stay the only place the code lives. The package puts
# them in Mudlet as two scripts inside one "New Fawn" folder, the same as
# pasting them in by hand.
#
# Needs bash, sed and zip. GitHub Actions runs this same script.

set -euo pipefail
cd "$(dirname "$0")"

NAME="NewFawn"
VERSION="${1:-dev-$(git rev-parse --short HEAD 2>/dev/null || echo local)}"
OUT="$PWD/$NAME.mpackage"

case "$VERSION" in
  "" | *[!0-9A-Za-z.+_-]*)
    echo "build.sh: odd version '$VERSION' (use letters, digits and . + _ - only)" >&2
    exit 1
    ;;
esac

for f in script.lua stats.lua; do
  [ -f "$f" ] || { echo "build.sh: can't find $f" >&2; exit 1; }
  # Control characters (other than tab and newline) can't live inside XML.
  if LC_ALL=C grep -q $'[\001-\010\013\014\016-\037]' "$f"; then
    echo "build.sh: $f has a control character in it, which Mudlet's XML can't hold" >&2
    exit 1
  fi
done

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

# Lua source -> XML text (drops Windows line endings, escapes & < >)
xml() {
  tr -d '\r' < "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

script_entry() {
  printf '\t\t\t<Script isActive="yes" isFolder="no">\n'
  printf '\t\t\t\t<name>%s</name>\n' "$1"
  printf '\t\t\t\t<packageName></packageName>\n'
  printf '\t\t\t\t<script>'
  xml "$2"
  printf '</script>\n'
  printf '\t\t\t\t<eventHandlerList />\n'
  printf '\t\t\t</Script>\n'
}

cat > "$STAGE/config.lua" <<EOF
mpackage = "$NAME"
author = "adayoung"
title = "New Fawn"
description = "A cozy fawns-versus-wolves game for Achaea, hosted from Mudlet. Includes the leaderboard."
version = "$VERSION"
created = "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
EOF

{
  cat <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE MudletPackage>
<MudletPackage version="1.001">
	<ScriptPackage>
		<ScriptGroup isActive="yes" isFolder="yes">
			<name>New Fawn</name>
			<packageName></packageName>
			<script></script>
			<eventHandlerList />
EOF
  script_entry "game" script.lua
  script_entry "leaderboard" stats.lua
  cat <<'EOF'
		</ScriptGroup>
	</ScriptPackage>
	<HelpPackage>
		<helpURL></helpURL>
	</HelpPackage>
</MudletPackage>
EOF
} > "$STAGE/$NAME.xml"

rm -f "$OUT"
(cd "$STAGE" && zip -q -X "$OUT" config.lua "$NAME.xml")

echo "Built $OUT (version $VERSION)"
