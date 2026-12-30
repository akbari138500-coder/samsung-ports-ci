#!/bin/bash
PKG=$1; OUT=$2
crashed(){ adb logcat -d -b crash 2>/dev/null | grep -q "Process: $PKG" ; }
s(){ echo "$(date +%T) $*" >> $OUT/steps.txt; }
adb shell mkdir -p /sdcard/DCIM/Camera /sdcard/Music /sdcard/Movies
adb push media/photo*.png /sdcard/DCIM/Camera/ >/dev/null
adb push media/audio1.wav /sdcard/Music/ >/dev/null
[ -s media/video1.mp4 ] && adb push media/video1.mp4 /sdcard/Movies/ >/dev/null
timeout 20 adb shell content call --uri content://media --method scan_volume --arg external_primary >/dev/null 2>&1
adb shell pm path $PKG >/dev/null 2>&1 || { s "NOT INSTALLED"; exit 3; }
adb shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow
if [ "$PKG" = "com.samsung.android.honeyboard" ]; then
  ime=$(adb shell ime list -a -s | grep honeyboard | grep -v Fake | head -1 | tr -d '\r')
  adb shell ime enable "$ime"; adb shell ime set "$ime"; s "ime set $ime"
  adb shell am start -a android.intent.action.SENDTO -d sms:123 >/dev/null 2>&1
  adb shell am start -n com.android.settings/.Settings >/dev/null; sleep 3
  adb shell input keyevent KEYCODE_SEARCH; sleep 2; adb shell input text hello; sleep 2
else
  act=$(adb shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $PKG | tail -1 | tr -d '\r')
  s "start $act"; timeout 30 adb shell am start -W -n "$act" >> $OUT/steps.txt 2>&1
fi
sleep 5
pid=$(adb shell pidof $PKG | tr -d '\r'); s "pid after 5s: '$pid'"
echo "$pid" > $OUT/pid.txt
timeout 15 adb exec-out screencap -p > $OUT/launch.png
crashed && { s "crash at launch, stop"; exit 1; }
s "monkey start"
timeout 150 adb shell monkey -p $PKG --throttle 250 --pct-syskeys 0 --ignore-security-exceptions 300 > $OUT/monkey.txt 2>&1
s "monkey end rc=$?"
timeout 15 adb exec-out screencap -p > $OUT/after_monkey.png
crashed && exit 1
exit 0
