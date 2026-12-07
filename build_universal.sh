#!/bin/bash
# build_universal.sh
# Construit Objective-Chess.app en binaire universel (arm64 + x86_64),
# le signe si possible, et produit une archive prête à être copiée sur un autre Mac.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT="$ROOT_DIR/Objective-Chess.xcodeproj"
TARGET="Objective-Chess"
CONFIGURATION="Release"
BUILD_DIR="$ROOT_DIR/build"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="Objective-Chess.app"
LOG_FILE="$BUILD_DIR/xcodebuild.log"

ADHOC=0
MAKE_ZIP=1
CLEAN=1
DEST_DIR=""

usage() {
   cat <<'EOF'
Usage : ./build_universal.sh [options]

Options :
  --adhoc           Forcer une signature ad-hoc (codesign -s -)
  --dest <dossier>  Copier l'application construite dans <dossier>
                    (ex : /Applications ou /Volumes/CLE_USB)
  --no-zip          Ne pas créer l'archive .zip
  --no-clean        Réutiliser les objets de build existants
  -h, --help        Afficher cette aide

Sans option, le script :
  1. construit une version Release universelle Intel + Silicon ;
  2. tente la signature configurée dans Xcode, sinon bascule en ad-hoc ;
  3. copie l'app et son .zip dans dist/ ;
  4. affiche la procédure Gatekeeper pour l'autre Mac.
EOF
}

while [ $# -gt 0 ]; do
   case "$1" in
      --adhoc)     ADHOC=1 ;;
      --dest)      shift; DEST_DIR="${1:-}" ;;
      --no-zip)    MAKE_ZIP=0 ;;
      --no-clean)  CLEAN=0 ;;
      -h|--help)   usage; exit 0 ;;
      *) echo "Option inconnue : $1" >&2; usage; exit 1 ;;
   esac
   shift
done

if ! command -v xcodebuild >/dev/null 2>&1; then
   echo "Erreur : xcodebuild est introuvable. Installez Xcode et ses outils en ligne de commande." >&2
   exit 1
fi

mkdir -p "$DIST_DIR"
if [ "$CLEAN" -eq 1 ]; then
   rm -rf "$BUILD_DIR"
fi
mkdir -p "$BUILD_DIR"
rm -f "$LOG_FILE"

COMMON_ARGS=(
   -project "$PROJECT"
   -target "$TARGET"
   -configuration "$CONFIGURATION"
   SYMROOT="$BUILD_DIR"
   ARCHS="arm64 x86_64"
   ONLY_ACTIVE_ARCH=NO
   CODE_SIGN_ENTITLEMENTS=
)

build_with_signing() {
   local extra=("$@")

   if [ "${#extra[@]}" -eq 0 ]; then
      xcodebuild "${COMMON_ARGS[@]}" build >"$LOG_FILE" 2>&1
   else
      xcodebuild "${COMMON_ARGS[@]}" "${extra[@]}" build >"$LOG_FILE" 2>&1
   fi
}

echo "==> Construction Release universelle (arm64 + x86_64)..."
if [ "$ADHOC" -eq 0 ]; then
   if build_with_signing; then
      echo "    Signature Xcode conservée."
   else
      echo "    Signature Xcode indisponible, nouvelle tentative en signature ad-hoc..."
      ADHOC=1
      if ! build_with_signing CODE_SIGNING_ALLOWED=NO; then
         echo "Erreur de compilation. Dernières lignes du journal :" >&2
         tail -40 "$LOG_FILE" >&2
         exit 1
      fi
   fi
else
   if ! build_with_signing CODE_SIGNING_ALLOWED=NO; then
      echo "Erreur de compilation. Dernières lignes du journal :" >&2
      tail -40 "$LOG_FILE" >&2
      exit 1
   fi
fi

APP_PATH="$BUILD_DIR/$CONFIGURATION/$APP_NAME"
BINARY="$APP_PATH/Contents/MacOS/$TARGET"

if [ ! -d "$APP_PATH" ]; then
   echo "Erreur : application non trouvée à l'emplacement attendu : $APP_PATH" >&2
   exit 1
fi

if [ ! -f "$BINARY" ]; then
   echo "Erreur : binaire non trouvé : $BINARY" >&2
   exit 1
fi

if [ "$ADHOC" -eq 1 ]; then
   echo "==> Signature ad-hoc de l'application..."
   codesign --force --deep --sign - "$APP_PATH"
fi

echo "==> Vérification des architectures..."
ARCHS_FOUND="$(lipo -archs "$BINARY")"
echo "    Architectures trouvées : $ARCHS_FOUND"
case " $ARCHS_FOUND " in
   *" arm64 "*) ;;
   *) echo "Erreur : la tranche arm64 est absente." >&2; exit 1 ;;
esac
case " $ARCHS_FOUND " in
   *" x86_64 "*) ;;
   *) echo "Erreur : la tranche x86_64 est absente." >&2; exit 1 ;;
esac

echo "==> Vérification de la signature..."
if ! codesign --verify --deep --strict "$APP_PATH" >/dev/null 2>&1; then
   echo "    Signature invalide, application re-signée en ad-hoc."
   codesign --force --deep --sign - "$APP_PATH"
fi

# Une app construite localement n'est en principe pas quarantinée,
# mais on nettoie l'attribut pour éviter un blocage après copie.
xattr -dr com.apple.quarantine "$APP_PATH" 2>/dev/null || true

# Copie de travail dans dist/
rm -rf "$DIST_DIR/$APP_NAME"
ditto "$APP_PATH" "$DIST_DIR/$APP_NAME"

if [ "$MAKE_ZIP" -eq 1 ]; then
   ZIP_PATH="$DIST_DIR/Objective-Chess-macOS-universal.zip"
   rm -f "$ZIP_PATH"
   echo "==> Création de l'archive : $ZIP_PATH"
   ditto -c -k --sequesterRsrc --keepParent "$DIST_DIR/$APP_NAME" "$ZIP_PATH"
fi

if [ -n "$DEST_DIR" ]; then
   mkdir -p "$DEST_DIR"
   echo "==> Déploiement vers : $DEST_DIR/$APP_NAME"
   rm -rf "$DEST_DIR/$APP_NAME"
   ditto "$APP_PATH" "$DEST_DIR/$APP_NAME"
   xattr -dr com.apple.quarantine "$DEST_DIR/$APP_NAME" 2>/dev/null || true
fi

cat <<EOF

============================================================
Application prête : $DIST_DIR/$APP_NAME
Binaire universel  : $ARCHS_FOUND

Déploiement sur un autre Mac
----------------------------
1. Copiez l'application (ou le .zip) sur le Mac cible.
2. Si macOS refuse le lancement à cause de Gatekeeper, ouvrez un
   Terminal sur le Mac cible et exécutez :

      xattr -dr com.apple.quarantine /Applications/Objective-Chess.app

   (adaptez le chemin si l'application n'est pas dans /Applications)

3. Lancez ensuite l'application normalement, ou faites un clic droit
   sur l'icône puis "Ouvrir" pour le premier lancement.

Pour copier directement l'application vers un support ou un dossier :

      ./build_universal.sh --dest /Volumes/MON_SUPPORT

Sans le paramètre --dest, l'application reste dans dist/.
============================================================
EOF
