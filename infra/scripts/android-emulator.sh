#!/usr/bin/env bash
# Emulatore Android per provare l'app senza telefono (Windows con Git Bash, o Linux/macOS con l'SDK Android).
# Alla prima esecuzione scarica emulatore e immagine Android 15 con Google Play (serve per ML Kit degli scontrini)
# e crea il dispositivo "Travel_Pixel"; poi lo avvia e aspetta che sia pronto.
#
#   infra/scripts/android-emulator.sh          # avvia (e se serve installa) l'emulatore
#   cd app && flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:5147
set -euo pipefail

AVD_NAME=Travel_Pixel
IMAGE=system-images/android-35/google_apis_playstore/x86_64

case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) SDK="${ANDROID_HOME:-$LOCALAPPDATA/Android/Sdk}"; EXE=.exe ;;
  Darwin) SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"; EXE= ;;
  *) SDK="${ANDROID_HOME:-$HOME/Android/Sdk}"; EXE= ;;
esac
ANDROID="$SDK/cmdline-tools/latest/bin/android$EXE"
EMULATOR="$SDK/emulator/emulator$EXE"
ADB="$SDK/platform-tools/adb$EXE"
AVD_HOME="${ANDROID_AVD_HOME:-$HOME/.android/avd}"

if [ ! -x "$EMULATOR" ] || [ ! -d "$SDK/$IMAGE" ]; then
  echo "Installo emulatore e $IMAGE (circa 2 GB)..."
  # La CLI "android sdk" usa "/" nei nomi dei pacchetti (sdkmanager usava ";").
  yes | "$ANDROID" sdk install emulator "$IMAGE"
fi

if [ ! -f "$AVD_HOME/$AVD_NAME.ini" ]; then
  echo "Creo il dispositivo $AVD_NAME..."
  mkdir -p "$AVD_HOME/$AVD_NAME.avd"
  avd_path="$AVD_HOME/$AVD_NAME.avd"
  command -v cygpath >/dev/null && avd_path="$(cygpath -w "$avd_path")"
  printf 'avd.ini.encoding=UTF-8\npath=%s\ntarget=android-35\n' "$avd_path" > "$AVD_HOME/$AVD_NAME.ini"
  # Percorso dell'immagine relativo all'SDK: con "\" su Windows, con "/" altrove.
  sysdir="$IMAGE/"
  [ -n "$EXE" ] && sysdir="${IMAGE//\//\\}\\"
  cat > "$AVD_HOME/$AVD_NAME.avd/config.ini" <<EOF
AvdId=$AVD_NAME
avd.ini.displayname=Travel Pixel (Android 15)
abi.type=x86_64
hw.cpu.arch=x86_64
hw.cpu.ncore=4
hw.ramSize=4096
disk.dataPartition.size=8G
image.sysdir.1=$sysdir
tag.id=google_apis_playstore
tag.display=Google Play
PlayStore.enabled=true
hw.device.manufacturer=Google
hw.device.name=pixel_8
hw.lcd.width=1080
hw.lcd.height=2400
hw.lcd.density=420
hw.keyboard=yes
hw.gpu.enabled=yes
hw.gpu.mode=auto
hw.camera.back=virtualscene
hw.camera.front=emulated
hw.gps=yes
hw.sensors.orientation=yes
EOF
fi

if "$ADB" devices | grep -q '^emulator-'; then
  echo "Un emulatore è già acceso."
else
  "$EMULATOR" -avd "$AVD_NAME" -no-snapshot-save -no-boot-anim >/dev/null 2>&1 &
  "$ADB" wait-for-device
  until [ "$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; do sleep 2; done
  echo "Emulatore pronto."
fi
"$ADB" devices
