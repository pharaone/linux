# Mobian per il Redmi 4 Prime (markw), da microSD

Debian testing ("forky") con Phosh e il kernel 7.4 del ramo `7.4.0/markw`, su una microSD. Nura resta
nella memoria interna: senza la scheda, il telefono avvia Nura.

**Solo per la versione con pannello EBBG e touchscreen Atmel**, con lk2nd già installato e Nura nella
memoria interna. È un progetto personale fatto con l'aiuto di un'AI (Claude), non un prodotto di
Mobian, Debian o Nura: non segnalare a loro i problemi.

## Installazione, dal telefono con Nura acceso

Serve una microSD da almeno 8 GB (meglio 16 o più, A1/A2). **Viene cancellata tutta.** Servono anche
circa 1,2 GB liberi nel telefono. Nella Console, un comando alla volta:

    mkdir -p ~/mobian && cd ~/mobian

    for f in mobian-markw.img.xz mobian-markw.img.xz.sha256 write-sd.sh; do wget -c "https://github.com/pharaone/linux/releases/download/mobian-markw-2/$f"; done

    sudo sh write-sd.sh mobian-markw.img.xz

Lo script accetta solo una scheda SD, mai la memoria interna, e rilegge quello che ha scritto. Poi copia
da Nura tre cose che nell'immagine non ci sono:

- il firmware del chip grafico, che è di Xiaomi (senza, lo schermo resta nero);
- le chiavi SSH;
- colori e autofocus della fotocamera posteriore, se ci sono: contengono dati di quel singolo telefono.

Dopo `RESULT: OK` si riavvia. Il primo ingresso è con il codice `1234` (utente `mobian`), **da cambiare subito
con `passwd`**. SSH accetta solo le chiavi, mai la password.

Lingua italiana e ora di Roma: si cambiano nelle Impostazioni. Mappe usa il GPS solo se lì, sotto Privacy, è accesa la Posizione.
La prima posizione del GPS richiede 5-10 minuti all'aperto.

## Tornare a Nura

Spegnere, togliere la microSD, accendere.

## Aggiornare

    sudo apt update

    sudo apt upgrade

I kernel nuovi non arrivano da soli. Si scarica il file `linux-image-...deb` da una
[versione pubblicata](https://github.com/pharaone/linux/releases) e si installa con
`sudo apt install ./linux-image-...deb`. Conviene tenere da parte il file di quello che funziona.
Se `apt` propone di sostituire i pacchetti `libcamera` con quelli di Debian, l'autofocus si perde.

**Non installare mai** `qcom-support-common`, `qcom-phone-utils` o `droid-juicer`: a ogni kernel nuovo
scrivono un'immagine nella partizione `boot` del telefono, dove c'è lk2nd.

## Che cosa c'è

| Parte | Dove |
|---|---|
| Avvio per lk2nd, firmware letto dalle partizioni del telefono, audio, scelta della SIM, GPS senza SIM, crescita della scheda, liste più leggere | `device/`, pacchetto `markw-support` |
| Fotocamere: autofocus, sensore posteriore, colori di quella anteriore | `libcamera/`, con le modifiche del ramo `libcamera-markw` |
| Immagine e scheda | `scripts/`, `write-sd.sh` |
| Kernel usato nell'immagine | `KERNEL` |

Su un telefono funzionano grafica, touch, Wi-Fi, ricarica, altoparlante, capsula, microfoni, fotocamere, sensori, standby e GPS
senza SIM. Lo standby parte dopo 15 minuti a schermo spento e usa circa l'1% di batteria all'ora; al risveglio il Wi-Fi
torna in circa 3 secondi e il modem in circa 16. Il Bluetooth si accende e trova i dispositivi, ma l'audio Bluetooth non è
ancora provato, come chiamate, rete mobile e cuffie. La bussola parte, ma le app non la usano.

## Rifare l'immagine

GitHub la rifà a ogni modifica di questo ramo, la controlla con `scripts/test-image.sh` e la pubblica quando
cambia il numero in `VERSION`. A mano, su Debian o Ubuntu: si mettono in `debs/` il pacchetto del kernel e quelli
fatti da `libcamera/build.sh`, poi

    sudo scripts/build-image.sh mobian-markw.img

La licenza è GPL 3, salvo dove un file dice altro: `msm-firmware-loader` (MIT) e `markw-sim` vengono da
postmarketOS, i file audio UCM dal progetto ALSA (BSD).
