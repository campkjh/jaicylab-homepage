#!/bin/zsh
# 제이씨랩 맥 프로그램(사내 어드민) 만들기 — Xcode 프로젝트 없이 swiftc 로. 전부 맥 네이티브(SwiftUI + AppKit), 웹 화면을 띄우지 않는다.
# 서버 자료 · 계약서 문서 · 본문 서식 코드는 아이폰 앱(ios/JaicyLab)과 같은 파일을 쓴다(SHARED).
#   ./build.sh debug   [나갈 폴더]   지금 맥 칩용 한 벌 · 시험 통로(Debug/) 있음
#   ./build.sh release [나갈 폴더]   애플 실리콘 + 인텔 한 파일 · zip + dmg
# 서명 = JL_MAC_SIGN(인증서 이름·지문). 없으면 ad-hoc.
set -euo pipefail
cd "${0:A:h}"
MODE=${1:-debug}
OUT=${2:-${TMPDIR:-/tmp}/jaicylab-mac}
VER=$(tr -d '[:space:]' < version.txt)
MIN=14.0; NAME="제이씨랩"; EXE=JaicyLabMac; ID=com.jaicylab.mac
IOS="${PWD:h}/ios/JaicyLab"
SHARED=(AdminJSON.swift AdminContractPDF.swift AdminBodyCodec.swift AdminCollabShared.swift)
if [[ -z ${DEVELOPER_DIR:-} && -d /Applications/Xcode.app/Contents/Developer ]]; then export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; fi
[[ $VER == <->.<->.<-> ]] || { echo "version.txt 가 이상해요: $VER"; exit 1; }
SDK=$(xcrun --sdk macosx --show-sdk-path)
mkdir -p "$OUT/obj"; OUT=${OUT:A}
SRC=(App/*.swift); for f in $SHARED; do SRC+=("$IOS/$f"); done
if [[ $MODE == release ]]; then ARCHS=(arm64 x86_64); OPT=(-O -whole-module-optimization -num-threads 4)
else ARCHS=($(uname -m)); OPT=(-Onone -DDEBUG -whole-module-optimization -num-threads 6); SRC+=(Debug/*.swift); ID=$ID.debug; NAME="$NAME 개발"; fi

BINS=(); PIDS=()
for A in $ARCHS; do
  ( t0=$(date +%s)
    xcrun swiftc -sdk "$SDK" -target "$A-apple-macos$MIN" -swift-version 5 $OPT -module-name JaicyLabMac -parse-as-library -suppress-warnings $SRC -o "$OUT/obj/$EXE-$A" > "$OUT/obj/build-$A.log" 2>&1 \
      || { grep -E "^[^ ].*\.swift:[0-9]+.*error:" "$OUT/obj/build-$A.log" | sed "s#$PWD/##;s#$IOS/##" | sort -u | head -${JL_MAX:-40} || true; echo "실패 $A · $OUT/obj/build-$A.log"; exit 1; }
    echo "· 컴파일 $A $(( $(date +%s) - t0 ))초" ) & PIDS+=($!)
  BINS+=("$OUT/obj/$EXE-$A")
done
for p in $PIDS; do wait $p || exit 1; done

APP="$OUT/$NAME.app"; C="$APP/Contents"
rm -rf "$APP"; mkdir -p "$C/MacOS" "$C/Resources"
if (( $#BINS > 1 )); then lipo -create $BINS -output "$C/MacOS/$EXE"; xcrun strip -x "$C/MacOS/$EXE"; else cp "$BINS[1]" "$C/MacOS/$EXE"; fi
PB=/usr/libexec/PlistBuddy
cp Info.plist "$C/Info.plist"
$PB -c "Set :CFBundleShortVersionString $VER" -c "Set :CFBundleVersion $VER" -c "Set :CFBundleIdentifier $ID" -c "Set :CFBundleName $NAME" -c "Set :CFBundleDisplayName $NAME" "$C/Info.plist"
[[ $MODE == release ]] || $PB -c "Add :NSAppTransportSecurity dict" -c "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true" "$C/Info.plist"
printf 'APPL????' > "$C/PkgInfo"

# 아이콘 그림 — 앱의 Adm* · 로고만 골라 담는다
CAR="$OUT/obj/assets"
if [[ ! -f "$CAR/Assets.car" || -n $(find "$IOS/Assets.xcassets" Icons -newer "$CAR/Assets.car" -type f | head -1) ]]; then
  rm -rf "$CAR"; mkdir -p "$CAR/Mac.xcassets"
  cp "$IOS/Assets.xcassets/Contents.json" "$CAR/Mac.xcassets/"
  cp -R "$IOS"/Assets.xcassets/Adm*.imageset "$IOS"/Assets.xcassets/JL*.imageset "$CAR/Mac.xcassets/"
  for f in Icons/*.svg; do   # 웹 어드민 그림 그대로(components/admin/Icon.tsx)
    d="$CAR/Mac.xcassets/${f:t:r}.imageset"; mkdir -p "$d"; cp "$f" "$d/"
    print -r -- '{"images":[{"idiom":"universal","filename":"'${f:t}'"}],"info":{"author":"xcode","version":1},"properties":{"preserves-vector-representation":true}}' > "$d/Contents.json"
  done
  xcrun actool "$CAR/Mac.xcassets" --compile "$CAR" --platform macosx --target-device mac --minimum-deployment-target $MIN --output-format human-readable-text > "$CAR/actool.log" 2>&1 || { tail -20 "$CAR/actool.log"; exit 1; }
fi
cp "$CAR/Assets.car" "$C/Resources/"
cp -R Resources/. "$C/Resources/"   # 계절 장면
WEB="${PWD:h}/public/images"; mkdir -p "$C/Resources/theme" "$C/Resources/menu"   # 테마 그림 · 메뉴 아이콘 = 웹 것 그대로
cp "$WEB"/admin-theme/*.jpg "$C/Resources/theme/"; cp "$WEB"/admin-menu/*.svg "$C/Resources/menu/"
if [[ ! -f "$OUT/obj/AppIcon.icns" || icon.swift -nt "$OUT/obj/AppIcon.icns" ]]; then
  rm -rf "$OUT/obj/AppIcon.iconset"
  xcrun swift icon.swift "$(ls "$IOS"/Assets.xcassets/AppIcon.appiconset/*.png | head -1)" "$OUT/obj/AppIcon.iconset"
  iconutil -c icns "$OUT/obj/AppIcon.iconset" -o "$OUT/obj/AppIcon.icns"
fi
cp "$OUT/obj/AppIcon.icns" "$C/Resources/AppIcon.icns"

SIGN=${JL_MAC_SIGN:--}; RT=(); [[ $SIGN != "-" ]] && RT=(--options runtime)
codesign --force $RT --timestamp=none --sign "$SIGN" --identifier "$ID" "$APP"
codesign --verify --deep --strict "$APP"
echo "· 프로그램 $(du -sh "$APP" | cut -f1)  $APP"

if [[ $MODE == release ]]; then
  ZIP="$OUT/JaicyLab-mac-$VER.zip"; DMG="$OUT/JaicyLab-mac-$VER.dmg"; rm -f "$ZIP" "$DMG"
  ditto -c -k --keepParent "$APP" "$ZIP"
  STAGE="$OUT/obj/dmg"; rm -rf "$STAGE"; mkdir -p "$STAGE"
  ditto "$APP" "$STAGE/$NAME.app"; ln -s /Applications "$STAGE/Applications"
  hdiutil create -quiet -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format ULMO "$DMG"; rm -rf "$STAGE"
  lipo -archs "$C/MacOS/$EXE"; ls -l "$ZIP" "$DMG"
fi
