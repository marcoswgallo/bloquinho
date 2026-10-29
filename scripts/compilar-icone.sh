#!/bin/sh
# Compila Resources/Bloquinho.icon (versões clara, escura, tingida e transparente) para
# Resources/IconeCompilado: Assets.car, mais um .icns para macOS 14 e 15.
# Só é preciso rodar depois de mudar o desenho do ícone. Precisa do Xcode em /Applications.
set -e
cd "$(dirname "$0")/.."
mkdir -p Resources/IconeCompilado
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun actool Resources/Bloquinho.icon \
    --compile Resources/IconeCompilado --platform macosx --minimum-deployment-target 14.0 \
    --app-icon Bloquinho --output-partial-info-plist /dev/null --errors >/dev/null
echo "Pronto: Resources/IconeCompilado"
