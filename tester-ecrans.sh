#!/bin/zsh
# Rejoue les tests d'écran (.argent/e2e) dans l'iPhone 17 Pro Max du simulateur.
# Autre simulateur : SIMULATEUR=<UDID>. Autre commande Argent : ARGENT=<chemin>.
# L'app doit y être installée. Pour un seul test : ./tester-ecrans.sh changer-de-vue
# La fenêtre s'ouvre et reste ouverte. Sans fenêtre : SANS_FENETRE=1 ./tester-ecrans.sh
cd "${0:A:h}"
N=${SIMULATEUR:-4E3E6067-F779-4A4F-9268-ADEADD45E313}
A=${ARGENT:-../argent/argent.sh}
off=0; xcrun simctl list devices booted | grep -q $N || { off=1; xcrun simctl boot $N }
xcrun simctl bootstatus $N >/dev/null
if [ -z "$SANS_FENETRE" ]; then
  open -a "$(xcode-select -p)/Applications/Simulator.app" --args -CurrentDeviceUDID $N
  sleep 3
fi
$A e2e run "${1:-.argent/e2e}" --device $N; r=$?
[ -n "$SANS_FENETRE" ] && [ $off = 1 ] && xcrun simctl shutdown $N
exit $r
