#!/bin/bash
# Downloads the Android NDK r27 zip with resume, then unpacks it into the SDK.
set -u
URL="https://dl.google.com/android/repository/android-ndk-r27-windows.zip"
ZIP="/tmp/android-ndk-r27-windows.zip"
SDK="$HOME/AppData/Local/Android/sdk"
DEST="$SDK/ndk/27.0.12077973"
LOG=/tmp/ndk_download.log

for attempt in 1 2 3 4 5 6 7 8 9 10; do
  if [ -f "$DEST/source.properties" ]; then
    echo "NDK ready" >> "$LOG"
    echo "exit=0" >> "$LOG"
    exit 0
  fi
  echo "=== attempt $attempt $(date) ===" >> "$LOG"
  curl -L --fail --retry 3 --retry-delay 5 --connect-timeout 30 -C - -o "$ZIP" "$URL" >> "$LOG" 2>&1
  code=$?
  echo "curl exit=$code size=$(stat -c %s "$ZIP" 2>/dev/null)" >> "$LOG"
  if [ $code -eq 0 ]; then
    echo "unpacking" >> "$LOG"
    rm -rf /tmp/ndk_unpack && mkdir -p /tmp/ndk_unpack
    unzip -q "$ZIP" -d /tmp/ndk_unpack >> "$LOG" 2>&1
    if [ -d /tmp/ndk_unpack/android-ndk-r27 ]; then
      mkdir -p "$SDK/ndk"
      rm -rf "$DEST"
      mv /tmp/ndk_unpack/android-ndk-r27 "$DEST"
      rm -rf /tmp/ndk_unpack "$ZIP"
      if [ -f "$DEST/source.properties" ]; then
        echo "exit=0" >> "$LOG"
        exit 0
      fi
    fi
  fi
  sleep 5
done
echo "download failed" >> "$LOG"
echo "exit=1" >> "$LOG"
exit 1
