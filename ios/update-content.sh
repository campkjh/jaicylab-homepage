#!/bin/sh
# 앱 안에 넣어 두는 고객 화면 내용(4개 언어)을 사이트에서 새로 받는다. 앱은 켤 때마다 서버 것으로 바꿔 그리니
# 이 파일은 처음 켰을 때·인터넷이 없을 때만 쓰인다. 사용: ios/update-content.sh [주소]
set -e
origin="${1:-https://jaicylab.com}"
dir="$(cd "$(dirname "$0")" && pwd)/JaicyLab/Content"
mkdir -p "$dir"
for l in ko en ja zh; do
  curl -fsS "$origin/api/app/content?locale=$l" -o "$dir/content-$l.json.new"
  mv "$dir/content-$l.json.new" "$dir/content-$l.json"
done
ls -l "$dir"
