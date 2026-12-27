about="access to the sound processor of a Shure MV7+ microphone (only useful with that microphone)"
recommended=no
# Graphics, fingerprint reader and keyboard are set up by Omarchy's own installer.
rule=/etc/udev/rules.d/62-shure-mv7plus.rules
rules_has() { rootfile_has shure-mv7plus.rules "$rule"; }
rules_there() { [[ -e $rule ]]; }
rules_do() { rootfile_do shure-mv7plus.rules "$rule" && root udevadm control --reload && root udevadm trigger --subsystem-match=hidraw; }
rules_undo() { rootfile_undo shure-mv7plus.rules "$rule"; }
steps() { step "Shure MV7+ for the user at the desk" rules; }
