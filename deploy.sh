#!/bin/zsh
# H1 uygulamasını derleyip kabloyla / aynı Wi-Fi'deki iPhone'a yükler.
# Kullanım: ./deploy.sh
set -e
cd "$(dirname "$0")"

if [[ ! -f Config/Local.xcconfig ]]; then
  echo "❌ Config/Local.xcconfig yok. Önce: cp Config/Local.xcconfig.example Config/Local.xcconfig ve değerleri doldur."
  exit 1
fi

DEVICE=$(xcrun devicectl list devices 2>/dev/null | awk '/iPhone/ && /connected|available/ {for(i=1;i<=NF;i++) if ($i ~ /^[0-9A-F]{8}-[0-9A-F]{16}$/) print $i}' | head -1)
if [[ -z "$DEVICE" ]]; then
  echo "❌ iPhone bulunamadı. Kabloyla bağla ve kilidini aç."
  exit 1
fi

echo "🔨 Derleniyor..."
xcodebuild -project H1App.xcodeproj -scheme H1App -configuration Debug \
  -destination "id=$DEVICE" -derivedDataPath build -allowProvisioningUpdates -quiet build

echo "📲 Yükleniyor..."
xcrun devicectl device install app --device "$DEVICE" build/Build/Products/Debug-iphoneos/H1App.app >/dev/null

echo "🚀 Açılıyor..."
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" build/Build/Products/Debug-iphoneos/H1App.app/Info.plist)
xcrun devicectl device process launch --device "$DEVICE" "$BUNDLE_ID" >/dev/null 2>&1 \
  || echo "ℹ️  Telefon kilitli olabilir; uygulamayı ana ekrandan aç."

echo "✅ Tamam"
