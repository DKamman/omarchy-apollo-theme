# Apollo: ontwerpspecificatie

Een macOS-geïnspireerd thema voor Omarchy 4.x (Hyprland + omarchy-shell). De interactieve mockup staat in [`omarchy-theme-lab.html`](omarchy-theme-lab.html). Open hem in een browser: `L` = vergrendelen, `W` = vensters open/dicht, `1`–`5` = workspace, `H` = paneel. Het lock screen valt buiten deze versie en staat dus ook niet in de mockup.

Onder elk onderdeel staat **Besluit** voor wat er tijdens het bouwen is besloten, en **Benadering** waar de uitvoering afwijkt van de spec.

## Algemeen

- **Lettertype**: Inter voor alle shell-UI. De terminals houden het monospace-font van Omarchy.
  - **Besluit**: Apollo's eigen widgets (app-naam, klok, dock, bureaubladklok) zetten Inter zelf. Het Omarchy-menu, polkit, het klembord en de emoji-kiezer krijgen Inter via `OMARCHY_MENU_FONT` (actief na opnieuw inloggen).
  - **Benadering**: de ingebouwde bar-iconen en de instellingenpanelen volgen in Omarchy het systeembrede `monospace`-alias. Dat alias aanpassen zou ook de terminals veranderen, dus die panelen blijven monospace.
- **Tekstkleur**: `#ededed`.
- **Geen schaduwen** op tekst of iconen in de bar. Het contrast komt alleen uit gradients.
- **Easing**: `cubic-bezier(.2,.8,.2,1)`.

## Kleurenpalet (`colors.toml`)

- **Besluit**: de 16 terminalkleuren zijn gebaseerd op macOS. De gewone kleuren zijn Apple's systeemkleuren in dark mode (rood `#ff453a`, oranje `#ff9f0a`, geel `#ffd60a`, groen `#30d158`, cyaan `#64d2ff`, blauw `#0a84ff`, paars `#bf5af2`, bruin `#ac8e68`). De `bright_`-kleuren zijn de varianten met verhoogd contrast.
- De achtergrond is `#202028` (= rgb(32,32,40), de glaskleur), de voorgrond `#ededed`, het accent macOS-blauw `#0a84ff`.

## Glasstijl

Voor vensters, menu's en shellpanelen:

- achtergrond `rgb(32,32,40)` op 78%, met een blur van de achtergrond;
- rand 1px `#ededed` op 16%, het actieve venster op 40%;
- hoekradius 9px;
- schaduw `0 14px 40px rgba(0,0,0,.3)`.

**Besluit**: de shellpanelen, menu's, tooltips, meldingen en polkit krijgen deze stijl via de `shell.toml` van het thema (achtergrond 0.78, rand `#ededed` op 0.16, 1px).

## Vensters (Hyprland)

- `gaps_out = 0`, `gaps_in = 1` (2px tussen vensters), `border_size = 1`, `rounding = 9`.
- Randen: `rgba(ededed66)` voor actief, `rgba(ededed29)` voor inactief.
- Een zachte schaduw: range 30, offset 0 14, `rgba(0000004d)`.
- **Besluit**: de doorzichtigheid komt uit Omarchy's eigen **Glassy Windows**-modus.
  - **Benadering**: die modus geeft 75% dekking (spec: 78%) en een blur van 4×2. Hij laadt na het thema, dus de blur van 8×3 uit het thema wordt overschreven.
- **Workspace wisselen**: horizontale slide, ongeveer 0,6 s, `cubic-bezier(.25,.9,.3,1)`.
  - **Besluit**: zonder tussenruimte tussen workspaces. Die zat alleen in de mockup.

## Topbalk

- 26px hoog, Inter Medium 12px, `#ededed`, zonder achtergrond of randen.
  - **Besluit**: de bar staat op "opaque" met `background-alpha = 0` in het thema. De clear-modus van Omarchy kiest zijn tekstkleur zelf op basis van de wallpaper (en wordt op een lichte wallpaper donker); zo blijft de tekst altijd `#ededed`.
- **Gradient**: van `rgba(0,0,0,.65)` naar 0, met stops op 0/28/58/82/100%. Normaal 46px onder de bar, op een lege workspace 230px.
  - **Besluit**: de plugin `apollo.desktop` tekent de gradient op de bureaubladlaag. Vensters liggen er dus overheen in plaats van eronder: op de bar zelf is hij altijd zichtbaar, over vensterinhoud nooit.
  - **Besluit**: de gradient is vast: altijd 230px onder de bar, zonder animatie. Een gradient die van hoogte veranderde of overfadede was achter de bar en door de doorzichtige vensters heen te zien als beweging.
- **Links**:
  - het Omarchy-logo (`omarchy.menu`), dat het Omarchy-menu opent. **Besluit**: het tandwiel uit de mockup is vervangen door het logo;
  - de naam van de gefocuste app in vet (Inter 700), "Bureaublad" op een lege workspace.
  - **Besluit**: de app-menu's uit het ontwerp (Bestand, Wijzig, Venster...) en hun dropdowns zijn geschrapt. Wayland-apps geven hun menu's niet door en Hyprland heeft geen global-menu-ondersteuning, dus de menu's konden alleen vaste stand-ins zijn.
- **Geen workspace-switcher** in de bar.
- **Rechts**: de systeemiconen en daarna de klok. De klok toont `vr 18 dec` op een lege workspace en rolt in 0,5 s omhoog naar `vr 18 dec 20:19` zodra er een venster is.
  - **Besluit**: de bestaande widgets in het midden (indicators, elsewhen, weer, updates) blijven in het midden. De ingebouwde klok in het midden is vervangen door de Apollo-klok rechts.

## Klok-widget op het bureaublad
- **Flip-klok** (rolodex): uren en minuten staan op twee glazen kaarten (`rgb(32,32,40)` op 78%, rand 16%, radius 14) met een scheidingslijn in het midden. Bij een nieuwe waarde klapt de bovenste helft in 0,26 s omlaag en valt de onderste helft van de nieuwe waarde in 0,32 s op zijn plek; de klappende helft wordt daarbij iets donkerder.

- HH:MM, gecentreerd, 58px van de bovenrand, Inter Medium, ~104px (schaalt mee met de schermbreedte), letter-spacing -0.03em, cijfers met vaste breedte.
- Hij ligt op de bureaubladlaag, onder de vensters, en vervaagt in 0,45 s zodra er een venster op de workspace staat.

## Dock

- Onderaan in het midden, 8px van de rand, zonder vergroting bij hover.
- Apps gegroepeerd per workspace:
  - elke groep is een vak (radius 13, wit op 6%, rand op 8%);
  - de actieve workspace krijgt een rand op 30% en een stipje;
  - iconen van 40px in tegels van 44px;
  - dividers van 1×36px op 16%;
  - een frosted tooltip "Terminal · workspace 1";
  - een lege actieve workspace toont als een vak met het nummer.
- Zichtbaarheid: zichtbaar op een lege workspace. Met vensters schuift het omlaag en vervaagt het in 0,45 s; het komt terug als de muis de onderrand raakt.
- Stijl op een lege workspace: geen container, met daaronder een gradient van 130px vanaf de onderrand. Bij open vensters een frosted container: `rgb(30,30,38)` op 34%, rand op 16%, radius 18, padding 6.
- **Besluit**:
  - het is een eigen plugin (`apollo.dock`) en het native dock staat uit;
  - de vakken per workspace hebben ook op een lege workspace een frosted blur (eigen layer-regel met `ignore_alpha` 0.03);
  - een klik focust het venster van die app, wat ook naar de workspace wisselt;
  - per workspace staat elke app één keer in het dock;
  - Omarchy nummert workspaces per monitor in blokken van tien (11–20, ...); het dock toont ze als 1–10.
- **Benadering**: geen pinnen, geen apps starten vanuit het dock, geen app-grid en geen minimaliseren. Daarvoor blijft het Omarchy-menu (logo) of Super+Space.

## Bewegende wallpaper

- Een trage aerial-video. De afspeelsnelheid wordt via IPC aangestuurd, nooit met harde play/pause:

  | Moment | Overgang |
  | --- | --- |
  | lock | in 1,4 s naar 0,35× (ease-in-out) |
  | slaap | in 0,45 s naar stilstand |
  | wakker worden | in 1,8 s terug naar 0,35× |
  | unlock | in 350 ms naar 2,4×, daarna in 3200 ms naar 0 (ease-out cubic) |

  Het frame waarop hij stilvalt blijft de achtergrond, en de positie blijft bewaard tussen sessies.
- **Besluit**:
  - geen mpvpaper: Omarchy 4.6 speelt video-wallpapers zelf af met `owe` (libmpv). Een drop-in voor `owed.service` geeft die mpv een IPC-socket (`OWE_MPV_OPTIONS=input-ipc-server=...`);
  - `apollo-wallpaperd` leest de lock-status uit `owe status` en de DPMS-status uit Hyprland, en past het lock screen dus niet aan;
  - de waarden staan in `~/.config/apollo-theme/wallpaper.toml`.
- **Benadering**: tijdens het slapen herkent de daemon "scherm uit" alleen als het scherm vergrendeld is (zo is de sequentie lock → slaap → wake → unlock ontworpen).
- **Bekend**: het huidige lock screen (een plugin) toont de wallpaper als afbeelding en kan geen video tonen. Daardoor is de slow motion achter het lock screen pas te zien als het lock screen doorzichtig is. Dat hoort bij de volgende iteratie (het lock screen).
