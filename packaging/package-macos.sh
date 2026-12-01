#!/usr/bin/env bash
set -euo pipefail
arch=$1
classifier=$2
version=1.6.10
name='Vayxo Client Launcher'
if [[ $arch == arm64 ]]; then test "$(uname -m)" = arm64; else test "$(uname -m)" = x86_64; fi
work=$(mktemp -d)
input="$work/input"
mkdir -p "$input" dist
cp packaging/launcher-core.jar "$input/launcher.jar"
cp packaging/{error_prone_annotations-2.27.0,gson-2.11.0,webp-imageio-0.1.6}.jar "$input/"
cp LICENSE NOTICE.md "$input/"
(
  cd "$work"
  while read -r digest resource url; do
    mkdir -p "$(dirname "$resource")"
    curl --fail --silent --show-error --location --retry 3 "$url" -o "$resource"
    printf '%s  %s\n' "$digest" "$resource" | shasum -a 256 -c -
    jar --update --file "$input/launcher.jar" "$resource"
  done
) < packaging/mods-sha256.txt
for module in base controls graphics swing; do
  file="javafx-$module-21.0.11-$classifier.jar"
  curl --fail --silent --show-error --location --retry 3 \
    "https://repo.maven.apache.org/maven2/org/openjfx/javafx-$module/21.0.11/$file" -o "$input/$file"
  unzip -tq "$input/$file"
done
unzip -p "$input/launcher.jar" net/veloclient/launcher/version.properties | grep -F "$version"
jpackage --type app-image --dest "$work/image" --name "$name" --app-version "$version" \
  --input "$input" --main-jar launcher.jar --main-class net.veloclient.launcher.LauncherApp \
  --icon Logo.icns --vendor 'Vayxo Client' --runtime-image "$JAVA_HOME" \
  --mac-package-identifier net.vayxo.launcher --mac-package-name "$name" \
  --java-options '--module-path=$APPDIR' \
  --java-options '--add-modules=javafx.controls,javafx.graphics,javafx.swing' \
  --java-options '--enable-native-access=ALL-UNNAMED' \
  --java-options '--add-exports=javafx.graphics/com.sun.javafx.stage=ALL-UNNAMED' \
  --java-options '--add-exports=javafx.graphics/com.sun.glass.ui=ALL-UNNAMED' \
  --java-options '--add-opens=javafx.graphics/com.sun.javafx.tk.quantum=ALL-UNNAMED' \
  --java-options '-Xmx768m'
app="$work/image/$name.app"
test -x "$app/Contents/MacOS/$name"
lipo -archs "$app/Contents/MacOS/$name" | grep -F "$(uname -m)"
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
jpackage --type dmg --app-image "$app" --dest "$work/installer" --name "$name" \
  --app-version "$version" --mac-package-identifier net.vayxo.launcher
image="vayxo-client-launcher-$version-macos-$arch.dmg"
mv "$work/installer/"*.dmg "dist/$image"
hdiutil verify "dist/$image"
(cd dist; shasum -a 256 "$image" > "SHA256-macos-$arch.txt")
