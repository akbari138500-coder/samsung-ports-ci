#!/bin/bash
# usage: run_one.sh <AppPrefix>   (install all APKs, exercise only the one matching Samsung<AppPrefix>-*.apk)
APP=$1; OUT=out; mkdir -p $OUT
AAPT=$(ls ${ANDROID_HOME:-$ANDROID_SDK_ROOT}/build-tools/*/aapt | sort -V | tail -1)
pkgof(){ $AAPT dump badging "$1" 2>/dev/null | sed -n "s/^package: name='\([^']*\)'.*/\1/p"; }
timeout 60 adb wait-for-device
adb logcat -G 8M; adb logcat -c
: > $OUT/install.tsv
for f in $(find apks -name '*.apk' | sort); do
  r=$(timeout 120 adb install -r -g -t "$f" 2>&1 | tail -2 | tr '\n' ' ')
  echo -e "$(pkgof $f)\t$r" >> $OUT/install.tsv
done
TARGET=$(find apks -name "Samsung${APP}-*.apk" | head -1); PKG=$(pkgof "$TARGET")
echo "$PKG" > $OUT/pkg.txt
timeout 240 bash ci/exercise.sh "$PKG" "$OUT"
echo "exercise exit=$?" >> $OUT/steps.txt
timeout 30 adb logcat -d -v threadtime -b crash -b main -b system -b events > $OUT/logcat_tail.txt 2>/dev/null
python3 ci/first_crash.py "$PKG" "$OUT"
cat $OUT/result.md
rm -f $OUT/logcat_tail.txt
exit 0
