#!/bin/sh
# Compila o Bloquinho (chip Apple + Intel) e monta o Bloquinho.app em ./build.
# Uso: scripts/build-app.sh [--install | --dmg]
#   --install  copia o app para /Applications
#   --dmg      gera build/Bloquinho.dmg para distribuir
set -e
cd "$(dirname "$0")/.."

ARCHS="--arch arm64 --arch x86_64"
swift build -c release $ARCHS
APP=build/Bloquinho.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release $ARCHS --show-bin-path)/Bloquinho" "$APP/Contents/MacOS/Bloquinho"

# Ícone já compilado (versões clara, escura, tingida e transparente, mais .icns para macOS 14 e 15).
# Para mudar o desenho, edite Resources/Bloquinho.icon e rode scripts/compilar-icone.sh (precisa do Xcode).
cp Resources/IconeCompilado/Assets.car Resources/IconeCompilado/Bloquinho.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Bloquinho</string>
    <key>CFBundleDisplayName</key><string>Bloquinho</string>
    <key>CFBundleIdentifier</key><string>com.bloquinho.app</string>
    <key>CFBundleExecutable</key><string>Bloquinho</string>
    <key>CFBundleIconFile</key><string>Bloquinho</string>
    <key>CFBundleIconName</key><string>Bloquinho</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.4</string>
    <key>CFBundleVersion</key><string>5</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>Licença MIT</string>
</dict>
</plist>
EOF

# Assinatura local (ad-hoc), necessária para rodar em Macs Apple Silicon.
codesign --force --sign - "$APP"
echo "Pronto: $APP"

if [ "$1" = "--install" ]; then
    rm -rf /Applications/Bloquinho.app
    cp -R "$APP" /Applications/
    echo "Instalado em /Applications/Bloquinho.app"
fi

if [ "$1" = "--dmg" ]; then
    # Imagem com o app e um atalho para Aplicativos (é só arrastar um para o outro).
    STAGE=$(mktemp -d)
    cp -R "$APP" "$STAGE/"
    ln -s /Applications "$STAGE/Aplicativos"
    rm -f build/Bloquinho.dmg
    hdiutil create -volname Bloquinho -srcfolder "$STAGE" -format UDZO -o build/Bloquinho.dmg >/dev/null
    rm -rf "$STAGE"
    echo "Pronto: build/Bloquinho.dmg"
fi
