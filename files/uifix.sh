#!/bin/sh
# Makes GTK4 apps scroll more smoothly on the Redmi 4 Prime.
#   sudo sh uifix.sh           draw with the graphics chip, without soft shadows
#   sudo sh uifix.sh square    the same, and square corners: faster, looks different
#   sudo sh uifix.sh undo      back to how it was
# Restart the phone after each of them.
[ "$(id -u)" = 0 ] || { echo "Run it with sudo"; exit 1; }
U=${SUDO_USER:-user}; H=$(eval echo "~$U"); G=$(id -g "$U")
E=/etc/profile.d/zz-gtk-renderer.sh       # read after Nura's adreno-a506-quirks.sh
D=$H/.config/gtk-4.0; C=$D/gtk.css
case "${1:-on}" in on|square|undo) ;; *) echo "Use: on, square or undo"; exit 1;; esac

# take out our own part, keep anything else that is in the file
if [ -f "$C" ]; then
  sed -i '/^\/\* uifix start \*\/$/,/^\/\* uifix end \*\/$/d' "$C"
  [ -s "$C" ] || rm -f "$C"
fi
if [ "$1" = undo ]; then rm -f "$E"; echo "Undone. Restart the phone."; exit 0; fi

cat > "$E" <<'S' || exit 1
# GTK4 apps draw with the graphics chip instead of the processor.
# Made by uifix.sh; delete this file to go back to Nura's setting.
export GSK_RENDERER=gl
S
chmod 644 "$E"
for d in "$H/.config" "$D"; do [ -d "$d" ] || { mkdir "$d" && chown "$U:$G" "$d"; }; done
{
  echo "/* uifix start */"
  echo "* { box-shadow: none; text-shadow: none; -gtk-icon-shadow: none; }"
  [ "$1" = square ] && echo "* { border-radius: 0; }"
  echo "/* uifix end */"
} >> "$C"
chown "$U:$G" "$C"; chmod 644 "$C"
echo "Done:"; grep export "$E"; cat "$C"
echo "Restart the phone."
