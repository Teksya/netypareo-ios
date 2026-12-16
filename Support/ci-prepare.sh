#!/bin/bash
# Prépare la compilation sur le Mac de GitHub : le Xcode le plus récent, l'icône
# et le projet Xcode généré par XcodeGen (project.yml).
set -euo pipefail

XCODE=$(ls -d /Applications/Xcode_*.app | sort -V | tail -1)
echo "Xcode : $XCODE"
sudo xcode-select -s "$XCODE"
xcodebuild -version

brew install xcodegen

mkdir -p build/Assets.xcassets/AppIcon.appiconset
cp Resources/AppIcon.png build/Assets.xcassets/AppIcon.appiconset/AppIcon.png
echo '{"images":[{"filename":"AppIcon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' \
    > build/Assets.xcassets/AppIcon.appiconset/Contents.json
echo '{"info":{"author":"xcode","version":1}}' > build/Assets.xcassets/Contents.json

xcodegen generate
