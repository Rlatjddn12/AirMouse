#!/bin/bash
# build/AirMouse.app 만들기.
# swift build 결과는 실행 파일 하나라서, 모션 권한 문구(Info.plist)가 들어간 .app 묶음으로 감싼다.
# "Apple Development" 인증서가 있으면 그걸로 서명해서 다시 빌드해도 손쉬운 사용 권한이 유지된다.
# 없으면 임시(ad hoc) 서명 → 빌드할 때마다 권한을 다시 켜야 할 수 있다.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

# iCloud 동기화 폴더(데스크탑·문서) 안에서 만들면 Finder 속성이 붙어 서명이 깨지므로 ~/Applications에 만든다.
APP="$HOME/Applications/AirMouse.app"
mkdir -p "$HOME/Applications"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/AirMouse" "$APP/Contents/MacOS/AirMouse"
cp Resources/Info.plist "$APP/Contents/Info.plist"

xattr -cr "$APP"
# 이름 대신 SHA-1 해시로 고른다. 같은 이름의 인증서가 여러 개면 이름으로는 "ambiguous" 오류가 난다.
# find-identity -v 는 애플이 폐기(revoke)한 인증서도 "valid"로 보여 준다. 폐기된 인증서로 서명하면
# macOS가 "악성 코드가 포함되어 있어 열리지 않았습니다"라며 막으므로, 하나씩 서명해 보고 폐기된 건 건너뛴다.
sign() { codesign --force --sign "$1" --entitlements Resources/AirMouse.entitlements "$APP" 2>/dev/null; }
SIGNED_WITH=""
while read -r HASH NAME; do
  [ -n "$HASH" ] || continue
  if sign "$HASH" && ! spctl -a -t exec "$APP" 2>&1 | grep -q REVOKED; then
    SIGNED_WITH="$NAME ($HASH)"; break
  fi
done < <(security find-identity -v -p codesigning | sed -n 's/^ *[0-9]*) \([0-9A-F]\{40\}\) "\(Apple Development[^"]*\)".*/\1 \2/p')
if [ -z "$SIGNED_WITH" ]; then
  sign -
  SIGNED_WITH="ad hoc (쓸 수 있는 인증서 없음 → 빌드할 때마다 권한을 다시 켜야 할 수 있음)"
fi
# iCloud 동기화 폴더(데스크탑·문서)에서는 Finder 속성이 붙어 서명 검증이 깨질 수 있다
codesign --verify --strict "$APP" || echo "경고: 서명 검증 실패. iCloud 폴더라면 ~/Developer 같은 다른 폴더로 옮겨서 빌드해 줘." >&2
echo "만듦: $APP (서명: $SIGNED_WITH)"
