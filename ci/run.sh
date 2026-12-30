#!/bin/bash
# Runs on host, talks to emulator via adb.
set -x
OUT=out; mkdir -p $OUT/shots $OUT/logs
AAPT=$(ls ${ANDROID_HOME:-$ANDROID_SDK_ROOT}/build-tools/*/aapt | sort -V | tail -1)
adb wait-for-device
adb shell 'while [ "$(getprop sys.boot_completed)" != "1" ]; do sleep 2; done'
adb logcat -G 16M
adb shell getprop ro.product.cpu.abilist > $OUT/abilist.txt
adb logcat -c
: > $OUT/install.tsv
# install all first
for f in $(find apks -name '*.apk' | sort); do
  pkg=$($AAPT dump badging "$f" 2>/dev/null | sed -n "s/^package: name='\([^']*\)'.*/\1/p")
  [ -z "$pkg" ] && pkg=$(basename "$f")
  r=$(timeout 300 adb install -r -g -t "$f" 2>&1 | tail -3 | tr '\n' ' ')
  echo -e "$pkg\t$(basename $f)\t$r" >> $OUT/install.tsv
done
cat $OUT/install.tsv
# media
adb shell mkdir -p /sdcard/DCIM/Camera /sdcard/Music /sdcard/Movies
adb push media/photo1.jpg media/photo2.jpg /sdcard/DCIM/Camera/
adb push media/video1.mp4 /sdcard/Movies/
adb push media/audio1.mp3 /sdcard/Music/
for p in /sdcard/DCIM/Camera/photo1.jpg /sdcard/DCIM/Camera/photo2.jpg /sdcard/Movies/video1.mp4 /sdcard/Music/audio1.mp3; do
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$p >/dev/null
done
adb shell content call --uri content://media --method scan_volume --arg external_primary >/dev/null 2>&1
sleep 5
adb logcat -d -v threadtime -b all > $OUT/logs/_install_phase.txt
adb logcat -c
: > $OUT/launch.tsv
for pkg in $(cut -f1 $OUT/install.tsv); do
  adb shell pm path $pkg >/dev/null 2>&1 || { echo -e "$pkg\tnot_installed" >> $OUT/launch.tsv; continue; }
  adb shell appops set $pkg MANAGE_EXTERNAL_STORAGE allow
  adb shell input keyevent KEYCODE_HOME
  if [ "$pkg" = "com.samsung.android.honeyboard" ]; then
    ime=$(adb shell ime list -a -s | grep honeyboard | grep -v Fake | head -1 | tr -d '\r')
    adb shell ime enable "$ime"; adb shell ime set "$ime"
    adb shell am start -a android.intent.action.VIEW -d 'https://example.com' >/dev/null
    sleep 3; adb shell am start -n com.android.settings/.Settings >/dev/null; sleep 2
    adb shell input keyevent KEYCODE_SEARCH; sleep 3
    adb shell input tap 540 200; sleep 2
    act="IME:$ime"
  else
    act=$(adb shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg | tail -1 | tr -d '\r')
    adb shell am start -W -n "$act" > $OUT/logs/start_$pkg.txt 2>&1
  fi
  sleep 5
  pid=$(adb shell pidof $pkg | tr -d '\r')
  adb exec-out screencap -p > $OUT/shots/$pkg.png
  echo -e "$pkg\t$act\tpid=$pid" >> $OUT/launch.tsv
  timeout 600 adb shell monkey -p $pkg --throttle 250 --pct-syskeys 0 --ignore-security-exceptions -v 600 > $OUT/logs/monkey_$pkg.txt 2>&1
  adb exec-out screencap -p > $OUT/shots/${pkg}_after_monkey.png
  adb logcat -d -v threadtime -b all > $OUT/logs/$pkg.txt
  adb logcat -c
  adb shell am force-stop $pkg
  [ "$pkg" = "com.samsung.android.honeyboard" ] && adb shell ime reset
done
cat $OUT/launch.tsv
exit 0
