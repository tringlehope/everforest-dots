#!/usr/bin/env bash
THEME="${1:-Everforest-BL-MB-Dark-Soft}"
IS_ADAPTIVE=0
if [ "$THEME" = "Adaptive" ]; then
    IS_ADAPTIVE=1
    THEME="Graphite-Dark"
fi

rm -rf "$HOME/.config/gtk-4.0/gtk.css" "$HOME/.config/gtk-4.0/gtk-dark.css" "$HOME/.config/gtk-4.0/assets"
rm -rf "$HOME/.config/gtk-3.0/gtk.css"

THEME_DIR4=""
THEME_DIR3=""
for base in "$HOME/.themes" "$HOME/.local/share/themes" "/usr/share/themes"; do
    if [ -z "$THEME_DIR4" ] && [ -d "$base/$THEME/gtk-4.0" ]; then
        THEME_DIR4="$base/$THEME/gtk-4.0"
    fi
    if [ -z "$THEME_DIR3" ] && [ -d "$base/$THEME/gtk-3.0" ]; then
        THEME_DIR3="$base/$THEME/gtk-3.0"
    fi
done

mkdir -p "$HOME/.config/gtk-4.0" "$HOME/.config/gtk-3.0"

if [ "$IS_ADAPTIVE" -eq 1 ]; then
    if [ -f "$HOME/.local/state/qs-adaptive-gtk.css" ]; then
        cp -f "$HOME/.local/state/qs-adaptive-gtk.css" "$HOME/.config/gtk-4.0/gtk.css"
    fi
    {
        [ -n "$THEME_DIR3" ] && [ -f "$THEME_DIR3/gtk.css" ] && printf "@import url(\"file://%s/gtk.css\");\n" "$THEME_DIR3"
        [ -f "$HOME/.local/state/qs-adaptive-gtk.css" ] && cat "$HOME/.local/state/qs-adaptive-gtk.css"
    } > "$HOME/.config/gtk-3.0/gtk.css"
else
    if [ -n "$THEME_DIR4" ]; then
        for item in gtk.css gtk-dark.css assets; do
            if [ -e "$THEME_DIR4/$item" ]; then
                ln -s "$THEME_DIR4/$item" "$HOME/.config/gtk-4.0/$item"
            fi
        done
    fi
fi

ICON_THEME="Gruvbox-Plus-Dark"

for ini in "$HOME/.config/gtk-3.0/settings.ini" "$HOME/.config/gtk-4.0/settings.ini"; do
    mkdir -p "$(dirname "$ini")"
    if [ -f "$ini" ]; then
        grep -q "^gtk-theme-name=" "$ini" && sed -i "s|^gtk-theme-name=.*|gtk-theme-name=$THEME|" "$ini" || printf "\ngtk-theme-name=%s\n" "$THEME" >> "$ini"
        grep -q "^gtk-icon-theme-name=" "$ini" && sed -i "s|^gtk-icon-theme-name=.*|gtk-icon-theme-name=$ICON_THEME|" "$ini" || printf "gtk-icon-theme-name=%s\n" "$ICON_THEME" >> "$ini"
    else
        printf "[Settings]\ngtk-theme-name=%s\ngtk-icon-theme-name=%s\n" "$THEME" "$ICON_THEME" > "$ini"
    fi
done

QT6CT="$HOME/.config/qt6ct/qt6ct.conf"
QT_SCHEME="$HOME/.config/qt6ct/colors/everforest.conf"
case "$THEME" in
    Catppuccin-*) QT_SCHEME="$HOME/.config/qt6ct/colors/catppuccin-macchiato.conf" ;;
    Graphite-*)   QT_SCHEME="$HOME/.config/qt6ct/colors/graphite.conf" ;;
esac
OLD_QT_ICON=""
OLD_QT_SCHEME=""
if [ -f "$QT6CT" ]; then
    OLD_QT_ICON="$(grep "^icon_theme=" "$QT6CT" | cut -d= -f2)"
    OLD_QT_SCHEME="$(grep "^color_scheme_path=" "$QT6CT" | cut -d= -f2)"
    if grep -q "^icon_theme=" "$QT6CT"; then
        sed -i "s|^icon_theme=.*|icon_theme=$ICON_THEME|" "$QT6CT"
    else
        sed -i "/^\[Appearance\]/a icon_theme=$ICON_THEME" "$QT6CT"
    fi
    if grep -q "^color_scheme_path=" "$QT6CT"; then
        sed -i "s|^color_scheme_path=.*|color_scheme_path=$QT_SCHEME|" "$QT6CT"
    else
        sed -i "/^\[Appearance\]/a color_scheme_path=$QT_SCHEME" "$QT6CT"
    fi
fi

gsettings set org.gnome.desktop.interface gtk-theme "$THEME" 2>/dev/null || true
gsettings set org.gnome.desktop.interface icon-theme "$ICON_THEME" 2>/dev/null || true
gsettings set org.gnome.desktop.interface color-scheme "prefer-dark" 2>/dev/null || true

if { [ "$OLD_QT_ICON" != "$ICON_THEME" ] || [ "$OLD_QT_SCHEME" != "$QT_SCHEME" ]; } && pgrep -x qs >/dev/null; then
    (sleep 0.2; pkill -x qs; sleep 0.2; nohup qs > /tmp/qs.log 2>&1 &) &
fi

KITTY_THEME="everforest"
if [ "$IS_ADAPTIVE" -eq 1 ]; then
    KITTY_THEME="adaptive"
else
    case "$THEME" in
        Catppuccin-*) KITTY_THEME="catppuccin-macchiato" ;;
        Graphite-*)   KITTY_THEME="graphite" ;;
        *)            KITTY_THEME="everforest" ;;
    esac
fi
if [ -f "$HOME/.config/kitty/themes/$KITTY_THEME.conf" ]; then
    cp -f "$HOME/.config/kitty/themes/$KITTY_THEME.conf" "$HOME/.config/kitty/current-theme.conf"
    pkill -USR1 -x kitty 2>/dev/null || true
fi
