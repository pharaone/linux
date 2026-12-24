# Reinstallare tutto sul Redmi 4 Prime (markw)

Dal telefono vuoto a Nura 26.12 con kernel 7.4, fotocamere con autofocus, torcia, GPS
nelle app e interfaccia veloce. Serve un Mac e un cavo USB.

**Solo per la versione con pannello EBBG e touchscreen Atmel.** Su un altro Redmi 4 Prime
questo kernel lascia il telefono senza touch.

**Attenzione:** il passo 3 cancella tutto quello che c'è nel telefono.

I comandi vanno dati uno alla volta. `TELEFONO` è l'indirizzo del telefono sulla rete, per
esempio 192.168.1.20: si legge in Impostazioni > Wi-Fi, toccando la rete collegata.

## 1. Salvare ciò che non sta su GitHub

Da fare adesso, con il telefono che funziona, e di nuovo ogni tanto. Sul Mac:

    ssh user@TELEFONO 'wget -qO- https://codeload.github.com/pharaone/linux/tar.gz/refs/heads/markw-setup | tar xz && sh linux-markw-setup/save.sh'

    scp user@TELEFONO:markw-private.tar.gz ~/Downloads/

`markw-private.tar.gz` contiene i colori e l'autofocus della fotocamera posteriore (hanno
dentro dati di quel singolo telefono), l'elenco delle app, alcune impostazioni e le chiavi SSH
pubbliche. **Tienine una copia anche fuori dal Mac.** Non va pubblicato.

Foto, documenti, contatti, messaggi, account, password del Wi-Fi e dati di Firefox **non** ci
sono. Le cartelle personali si copiano a parte, aggiungendo le altre che usi (per esempio
`Projects`). Prima si guarda quanto occupano:

    ssh user@TELEFONO 'du -sh */'

    scp -r user@TELEFONO:Pictures user@TELEFONO:Documents user@TELEFONO:Projects ~/Desktop/

## 2. Preparare il Mac

Servono circa 5 GB liberi. Se manca `fastboot`:

    brew install --cask android-platform-tools

Poi si scaricano Nura e il bootloader, con il controllo che siano integri. Finiscono nella
cartella `markw`:

    curl -fLO https://raw.githubusercontent.com/pharaone/linux/markw-setup/prepare-mac.sh

    sh prepare-mac.sh

    cd ~/markw

## 3. Mettere Nura sul telefono

Il bootloader è già sbloccato e lk2nd è già installato: di solito non vanno toccati.

1. Batteria almeno a metà. Spegni il telefono e collega il cavo.
2. Accendilo e, **appena vibra**, tieni premuto Volume giù: si apre la schermata di lk2nd.
3. Controlla che il Mac lo veda. Deve rispondere con una versione, per esempio
   `23.1-r0-postmarketos`:

       fastboot getvar lk2nd:version

4. **Questo cancella il telefono** e installa Nura. Ci mette qualche minuto:

       fastboot flash userdata 20261213-2324-nura-v26.12-phosh-qcom-msm8953.img

5. **Non riavviare.** Nura appena installata non riconosce il touchscreen. Dalla stessa
   schermata si avvia, solo per questa volta, il bootloader con il touch corretto:

       fastboot boot lk2nd-atmel-patched.img

   Non viene scritto nulla: al riavvio successivo torna quello normale. Se per sbaglio
   riavvii e il touch non va, riapri lk2nd (punto 2) e ripeti questo comando.

Se al punto 3 non arriva una versione, il telefono è nel fastboot di Xiaomi: spegnilo e
riprova, premendo il tasto un po' più tardi. Se lk2nd non c'è più, dal fastboot di Xiaomi si
rimette così, poi si riparte dal punto 1:

    fastboot flash boot 20261213-2324-nura-v26.12-phosh-qcom-msm8953-lk2nd.img

Non usare MiFlash e non ribloccare il bootloader.

## 4. Primo avvio

1. Sblocca il telefono: utente `user`, codice `147147`.
2. Collega il Wi-Fi dalle Impostazioni.
3. Apri il terminale (app Console) e attiva l'accesso dal Mac:

       sudo systemctl enable --now sshd

4. Cambia il codice, che è uguale per tutti:

       passwd

## 5. Installare tutto il resto

Sul Mac. Il telefono è nuovo, quindi prima si dimentica la sua vecchia identità:

    ssh-keygen -R TELEFONO

Si rimette il file del passo 1:

    scp ~/Downloads/markw-private.tar.gz user@TELEFONO:

E si lancia lo script, con lo schermo del telefono sbloccato. Chiede la password una volta:

    ssh -t user@TELEFONO 'wget -qO- https://codeload.github.com/pharaone/linux/tar.gz/refs/heads/markw-setup | tar xz && sudo sh linux-markw-setup/install.sh'

- `RESULT: OK`: riavvia il telefono dal menu di spegnimento.
- Righe `NOTE`: quella parte non è entrata, il resto sì. Lo stesso comando si può ripetere.
- `STOP`: si è fermato. Se dice **Do NOT restart**, non riavviare finché non è risolto.
- `429 Too Many Requests` o un errore di `tar`: GitHub ha limitato i download da questa rete.
  Aspetta qualche minuto e ripeti lo stesso comando.

Dopo il riavvio il touch funziona con il bootloader normale. Controllo finale:

    ssh user@TELEFONO 'sh linux-markw-setup/install.sh check'

Poi, a mano: account, contatti, foto, Firefox. La prima posizione del GPS richiede circa 5
minuti vicino a una finestra.

## Che cosa fa lo script

| Parte | Da dove |
|---|---|
| Kernel 7.4.0-r8: fotocamere, torcia, video, sospensione, avvio più rapido | [versione v7.4.0-markw-r8](https://github.com/pharaone/linux/releases/tag/v7.4.0-markw-r8), sorgenti nel ramo `7.4.0/markw` |
| libcamera 99990.8.0-r103: esposizione e autofocus | [versione markw-setup-1](https://github.com/pharaone/linux/releases/tag/markw-setup-1), sorgenti nel ramo `libcamera-markw` |
| Colori della fotocamera anteriore | `files/ov5670.yaml` |
| Colori e autofocus della posteriore | il tuo `markw-private.tar.gz` |
| GPS nelle app | `files/gps`, dal ramo `gps-markw` |
| Interfaccia disegnata dal chip grafico, senza ombre, angoli squadrati, liste più leggere | `files/uifix.sh` |
| ffmpeg, le tue app e LibreOffice | i server di Nura, Alpine e Flathub |

I pacchetti sono controllati con le impronte in `packages.txt`. Il kernel di prima viene
salvato in `kernel-before.tgz` nella cartella dell'utente.

## Tornare indietro, una parte alla volta

Sul telefono, dalla cartella `linux-markw-setup`, poi si riavvia:

    sudo sh files/uifix.sh undo

    sudo sh files/gps/install.sh undo

## Se qualcosa non è più online

- **L'immagine di Nura:** le versioni vecchie prima o poi vengono tolte. Prendi la più recente
  da <https://images.nura.eco/bpo/v26.12/qcom-msm8953/phosh/> (il file `.img.xz`), aprila con
  `xz -dk` e usa il suo nome al passo 3. Lo script accetta solo Nura 26.12.
- **Meglio ancora:** conserva la cartella `markw` del passo 2 su un disco esterno.
- `lk2nd-atmel-patched.img` si ricrea da `lk2nd-msm8953.img` di
  [lk2nd 23.1](https://github.com/msm8916-mainline/lk2nd/releases/tag/23.1) con
  `patch_lk2nd.py`: cambia solo il nome del touchscreen.

## Che cosa è stato provato

Ogni parte è installata e funziona sul telefono, e il primo avvio con questo bootloader è
quello usato la prima volta. Lo script è provato su GitHub con i
pacchetti veri, in un sistema Alpine pulito e a ogni modifica. Lì il GPS e l'avvio del
telefono non si possono provare.
**La reinstallazione completa, dall'inizio alla fine, non è ancora stata fatta su un telefono.**
