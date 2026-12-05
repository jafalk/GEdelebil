# GE Delebil – testprogram (Windows)

Bruger Tesla-appen **GE Delebil Test** på **test.ge-delebil.dk** (origin `https://test.ge-delebil.dk`, redirect `https://test.ge-delebil.dk/auth/callback`). Kun Asger parres med denne nøgle.

Et lille vindue med knapper til at koble foreningens Teslaer på og teste **lås op / lås** fra din PC.
Programmet taler kun med Tesla. Hemmeligheder ligger i `C:\GEdelebil\noegleboks` og aldrig i koden.

> Første version – ikke afprøvet mod en rigtig bil endnu. Skriv fejlbeskeden fra loggen, hvis noget driller (men aldrig nøgler, secret eller tokens).

## Engangsopsætning på PC'en

1. **Mappe:** opret `C:\GEdelebil\noegleboks`. Den må **ikke** ligge i OneDrive.
2. **Konfiguration:** kopiér `config.eksempel.json` til `C:\GEdelebil\noegleboks\config.json` og udfyld `client_id` og `client_secret` fra Tesla developer.
3. **Teslas kommandoværktøj** (bruges til lås op/lås, fordi kommandoer skal signeres). Åbn PowerShell:
   ```
   winget install GoLang.Go
   ```
   og `winget install Git.Git`. Luk og åbn PowerShell igen, og kør én linje ad gangen:
   ```
   git clone https://github.com/teslamotors/vehicle-command.git
   cd vehicle-command
   mkdir $HOME\go\bin -Force
   go build -o $HOME\go\bin\tesla-control.exe ./cmd/tesla-control
   ```
   (`go install …@latest` virker ikke for Teslas nuværende version pga. en replace-linje i deres go.mod.)
   Så ligger `tesla-control.exe` i `%USERPROFILE%\go\bin`, hvor programmet selv finder den.
4. **Start programmet:** dobbeltklik `Start-GE-Test.cmd`.

## Trinene i vinduet

| Trin | Hvem | Hvad |
|---|---|---|
| **0. Lav nøglepar** | dig, én gang | Laver den private nøgle i `noegleboks` og den offentlige i `C:\GEdelebil\til-webhotel`. Tag backup af den private i din adgangskode-manager. Laver aldrig en ny, hvis der findes en. |
| *Upload* | dig, én gang | Upload mappen `.well-known` (fra `til-webhotel`) og mappen `auth` (callback-siden fra repoets `web`) til roden af **test.ge-delebil.dk** (hos one.com: undermappen /webroots/… for subdomænet test). |
| **1. Tjek og registrér** | dig, én gang | Tjekker at nøglen kan hentes på https, og registrerer domænet hos Tesla. |
| **2. Kopiér link til ejer** | dig → ejeren | Send loginlinket på sms. Ejeren logger ind på sin egen telefon, trykker Tillad og sender koden tilbage på sms. |
| **3. Hent tokens** | dig | Indsæt koden fra callback-siden med det samme. |
| **4. Hent liste** | dig | Viser biler, VIN og om nøglen er parret. Sammenlign VIN med Motorregistret. |
| *Parring* | ejeren i bilen | Åbn parringslinket på telefonen i bilen, godkend og læg nøglekortet på konsollen. Tryk så **Hent liste** igen. |
| **5. Test** | dig | Væk → Batteri → Lås op → Lås. |

**Forny tokens:** tryk på knappen en gang om ugen, indtil serveren kører. Programmet fornyer også selv, når adgangen er udløbet.

## Sikkerhed
- Del aldrig mappen `C:\GEdelebil\noegleboks`, og send aldrig dens indhold i chat, mail eller GitHub.
- Slå diskkryptering til (BitLocker / Enhedskryptering).
- Nødbremse: foreningens Tesla-konto kan fjerne tredjepartsadgangen, og nøglen kan slettes i hver bil under **Betjening → Låse**.
