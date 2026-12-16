# BetterFriendlist 3.3.0 · Ladezeit und Speicher

## Abschluss der RAM-Optimierung · 15. Dezember 2026

Die aktive Optimierungsphase endet mit dem gemessenen 3.3.0-Stand. Im jüngsten Retail-Kandidaten `f84ee10b` lag die BetterFriendlist-Familie nach GC bei **5,98 MiB beim Start**, **8,09 MiB bei vollständiger Modern-Liste** und **6,92 MiB nach dem Schließen**. Nach dem erneuten Schließen blieb der Wert bei 6,92 MiB. Das letzte A/B spart **55,38 KiB** je Schließpunkt gegenüber `b5eb3ef9`.

Die bisherige Zusatzmarke von **6.770,16 KiB** nach dem Schließen ist als Freigabevorgabe aufgehoben. Die beobachteten **7.085,20 KiB** dienen als Referenz für Regressionen unter denselben Testbedingungen. Die hier dokumentierten früheren Zielbudgets und Arbeitsschritte bleiben als Verlauf erhalten. Die Funktionsabnahme je Client bleibt Teil der normalen Freigabe. [Abschlussbericht mit Versionsvergleich und Messquellen](../../../../../perf-results/BetterFriendlist/3-3-0-lean-modern-full/ABSCHLUSSBERICHT-3.3.0.md)

## Abschluss der Performance-Tests · 16. Dezember 2026

Die Retail-Abnahme ist abgeschlossen. 3.3.0 lädt den Fenster-Companion beim ersten Bedarf. Im passenden A/B `e48cab71` gegen `4a8876b1` kostete das Vorladen **306,75 KiB Startspeicher nach GC** und **19,53 ms im Login-Handler**. Der Median des längsten Frames lag bei **20 ms** beim Laden bei Bedarf und **21 ms** beim Vorladen. Die vollständige Liste erschien nach **120,45 bzw. 129,83 ms**. Drei Bedarfsläufe blieben beim längsten Frame bei **20–22 ms**. Der frühere 38-ms-Ausreißer im nativen Ladeaufruf bleibt ein dokumentierter Einzelbefund. Der Retail-CleanCopy verwendet den Bedarfspfad ohne Messhelfer. [Abschlussbericht](../../../../../perf-results/BetterFriendlist/3-3-0-lean-modern-full/ABSCHLUSSBERICHT-3.3.0.md) · [Letztes A/B](../../../../../perf-results/BetterFriendlist/3-3-0-first-open-hitch-20261215-preload/repeat-e48cab71/comparison.tsv)

## Historischer Projektstand · 6. Dezember 2026

**Aktiv · Phase 4 zur Startbasis.** Das gemessene Ansichts-Paket `5958ef1f` bleibt in 3.3.0 und ist ohne Messhelfer in Retail installiert. Es spart **426 KiB Start-RAM nach GC** gegenüber `98a7dbb1`. Der vorangegangene Settings-Umbau sparte im Paar `2608c456` und `e9913e63` **284 KiB**. Die Reservefreigabe ist in Phase 3b/3c gemessen. Das Retail-Messpaar `187c24e4` und `db11df1a` zeigt rund **635 KiB weniger bei offenem Table** nach GC. Nach dem Schließen ist der Speicherverbrauch praktisch gleich. Die aktive Zeit des Folgescans liegt in beiden Läufen bei gut 27 ms. Der Retail-Export `a3b9ee96` zeigte **654,18 KiB für 137 Reserve-Datensätze** und **0 KiB für den Reserveindex** bei unverändertem veröffentlichtem Roster. Das Retail-Messpaar `0fe37674` und `23a5d079` zeigte nach GC rund **286 KiB weniger nach Raid** und **283 KiB weniger nach Modern**, auch nach dem Schließen. Phase 3a ist mit `83cdd101` abgeschlossen. Der bestätigte Fix für RAF, Raid und Quick Join bleibt in 3.3.0.

| Phase | Status | Nachweis oder nächstes Ergebnis |
|---|---|---|
| **1 · Freundesliste und Settings** | Im Worktree | A2, C/D, KnownCharacters, der vereinfachte Öffnungspfad und die sichere Roster-Wiederverwendung sind integriert. Der spätere Fensterumbau gibt den Reservepuffer beim Schließen frei. Settings laden über den bestehenden Companion und verwenden Controls beim Kategorienwechsel erneut. Der finale Vergleich wiederholt den Ablauf. |
| **2 · Start entlasten und unnötige Arbeit vermeiden** | Im Worktree, betroffene Retail-Pfade live verglichen | Broker, Settings und Release-Notizen laden über Companions. Alter Settings-Code wurde entfernt, Who und der Modern-Aufbau wurden aus dem Startpfad gezogen. Gemeinsames Fenster und RAF-, Raid- und Quick-Join-UI laden bei Bedarf. Der verschobene Roster-Aufbau ist in `8958ee0f` für RAF und in `ea03f71a` für Raid und Quick Join belegt. |
| **3a · Fenster-Companion zuordnen** | Abgeschlossen | `83cdd101` trennt Laden, Fenstererstellung, Initialisierung und ersten Raid-Aufruf. Beide Schließmessungen liegen nach GC bei 9,25 MiB zusammen. |
| **3b · Ruhespeicher senken** | **Aktiv · erstes Messpaar ausgewertet** | `0fe37674` bestätigt, dass Renderer und Editor bei Raid und beiden Modern-Runden ungeladen bleiben. Die Gegenmessung `23a5d079` bestätigt den kleineren Speicher in diesen Pfaden. Die Wiederholungen und die isolierte Editor-Prüfung gehören zu 3c. |
| **4 · Verbleibende Startbasis senken** | **Retail-Ziel erreicht · 5,85 MiB nach GC** | Das Paket für Menüs, Dialoge, Tooltips und Recent Allies spart 722 KiB nach GC. Die TOC-Zeit sinkt um 7,17 ms. Die Kosten der weiteren Erstaufrufe und des Schließens bleiben eigene Messpunkte. |
| **5 · Gesamtvergleich und Freigabe** | Offen | Die vollständige 3.3.0 gegen die kombinierte 3.2.1 auf demselben WoW-Build prüfen. Ergebnisse getrennt für Start, ersten Aufruf, Schließen und Wiederbesuch ausweisen. Relevante Flavors, QA-Befehle und Ladegrenzen abdecken. |

Bei jedem Abschluss den Plan um Mess-ID, Ergebnis, Entscheidung und nächsten offenen Schritt ergänzen. Die kombinierte 3.2.1 bleibt die Referenz für den Gesamtvergleich. Für einen Kandidaten dient der unmittelbar vorherige vollständige Stand auf demselben Client und Profil als Referenz. Die ursprünglichen Retail-Screenshots von 10,75 MB beim Start und 24,61 bzw. 20,61 MB nach Settings bleiben historische Orientierung. Xepheris’ A1-Ersparnis von 1,49 MB gilt für den Prototyp und sein Profil mit 254 Battle.net-Freunden.

## Zwischenbilanz zur frühen 3.2.2

Für Startspeicher nach GC ist `481a32b4` die frühe Referenz auf demselben Retail-Build 71319 wie der aktuelle Kandidat `0fe37674`. Beide Broker sind aktiv, Textsprache und Erscheinungsbild sind enUS, Modern und Blizzard. Die Referenz enthält drei Reloads vor dem Entfernen des alten Settings-Codes und der Who-Änderung. Die Vor-Broker-Messung `2c1f2e78` dient der Perfy-Auswertung.

| Start nach GC | Frühe 3.2.2 | Aktueller Stand | Ersparnis |
|---|---:|---:|---:|
| Hauptaddon | 9,83 MiB | 7,76 MiB | 2,07 MiB · 21 % |
| Hauptaddon und beide Broker | 10,12 MiB | 8,05 MiB | 2,07 MiB · 20 % |

Die frühere komplette Addon-Familie lag in `bc657b33` auf Build 71263 bei 10,11 MiB, im aktuellen Lauf einschließlich Menu Bridge bei 8,06 MiB. Das ergibt als Querprüfung rund 2,05 MiB weniger. Die A/B-Paare verorten die größten Startgewinne beim nachgeladenen Hauptfenster mit Reservefreigabe (909 KiB), bei der Auslagerung von Ansichtslogik (649 KiB) sowie beim Entfernen des alten Settings-Codes und beim verzögerten Who-Aufbau (327 KiB). Die getrennten Tabs brachten weitere 199 KiB. Der Modern-Umbau brachte in seinem Paar 31 KiB. Für die Gesamtersparnis zählt der Endpunktvergleich oben.

Nach dem Schließen misst der aktuelle Lauf **8,96 MiB nach direktem Raid** und **10,09 MiB nach Modern**. Die frühe Startreferenz hat keine gleichen Öffnungs- und Schließszenarien. Die belegten Einzelvergleiche umfassen rund 1,12 MiB weniger nach direktem RAF ohne Roster, 612 KiB weniger nach dem zweiten Gilden-Schließen und 283–286 KiB weniger bei Modern/Raid durch die Table-Auslagerung. Diese Ergebnisse gehören jeweils zu ihrem eigenen Szenario.

Die frühe TOC-Zeit auf Build 71319 betrug im Median 99,7 ms (`ce2d99a5`). Der letzte Kombilauf erfasste einzeln 69,2 ms. Der große Fensterumbau verkürzte in seinem Messpaar die TOC-Zeit von 93,4 auf 73,6 ms. Der erste Friends-Aufruf brauchte dort bis zur ersten Anzeige 76,4 → 113,0 ms, der Wiederbesuch 12,4 → 12,9 ms. Die Zeit für einen kompletten Reload wird im Abschlussvergleich separat bewertet.

## Phase 3 · Ruhespeicher nach dem Schließen

### Gemessen und im Code nachvollzogen

- **Gemeinsamer Companion.** `83cdd101` auf Retail-Build 71319 misst **494,59 KiB** für den heutigen Companion ohne Fenster. Friends-Renderer und Fensterstil belegen beim Laden zusammen 106,08 KiB, Who und Gilden-Renderer 93,06 KiB, Table 226,57 KiB und der Table-Editor 63,27 KiB. Die übrigen 5,61 KiB fallen während der anderen TOC-Marken an. Der ältere reine Ladevorgang in `e7cfcc40` belegte 397,37 KiB für den damaligen Companion.
- **Fenster und Schließen.** Auf die reine Frame-Erstellung entfallen 132,39 KiB zusätzlich in der Addon-Familie. Einrichtung von Controls und Hooks bindet weitere 127,60 KiB. Zusammen sind es 259,99 KiB, davon 152,53 KiB im gemeinsamen Companion. Die erste Raid-Anzeige bindet weitere 467,52 KiB, davon 410,50 KiB im Hauptaddon und 39,49 KiB im Raid-Paket. Nach beiden Schließungen bleiben zusammen 9.470,33 KiB (9,25 MiB), rund 1,19 MiB über dem Start. Dem gemeinsamen Companion werden nach dem ersten Schließen 664,66 KiB und nach dem zweiten 657,98 KiB zugerechnet. Die Differenz von 6,68 KiB taucht im Hauptaddon wieder auf. Der Roster bleibt durchgehend leer.
- **Was beim Öffnen geladen wird.** In Phase 3a lud das gemeinsame Manifest Methoden aus Who, Gilde, Table und TableSettings auch bei einem reinen Raid- oder Quick-Join-Aufruf. Table und Editor haben inzwischen eigene Ladepfade. Beim Erzeugen von `BFLFriendsWindowTemplate` entstehen weiterhin versteckte Kinder wie Recent Allies, die Ignore-Liste und Raid-Info. Die Hintergrundlogik dieser Ansichten ist davon getrennt zu bewerten.
- **Was der Close-Pfad freigeben kann.** Der geladene Lua-Code, registrierte XML-Templates und die für Wiederverwendung gehaltenen Frames bleiben beim Schließen verfügbar. Der direkt freigebbare Anteil besteht aus Lua-Ansichtsreferenzen wie DataProvider-Zeilen, aufbereiteten Snapshots, Tabellen für sortierte oder formatierte Zeilen sowie Datenreferenzen in wiederverwendeten Buttons. Gilde gibt diese Daten bereits frei und behält den separaten Hintergrund-Roster. Der Vergleich `b4b62bfd` gegen `1df9bb74` ergab nach dem zweiten Schließen rund 612 KiB weniger für die Addon-Familie im dortigen Profil. Beim bisherigen RAF-Kontrollexperiment brachte das Entfernen der Friends-Anzeigedaten nach bereits aufgebautem Roster rund 17 KiB. Ein pauschaler Flush der Freundesliste ist damit für diesen Block nachrangig.

### Nächste Schritte und Entscheidung

1. **3a · Zuordnung abgeschlossen.** Der gespeicherte Export `83cdd101` enthält alle 17 Messpunkte. WoW hat auch an den TOC-Marken Addon-Werte geliefert. Der wichtigste belegte Block, der beim Öffnen von Modern/Legacy oder eines anderen Tabs entfallen kann, ist Table mit Editor (289,84 KiB).
2. **3b · Table als erstes Paket.** Der Renderer lädt über `LoadOnDemandAddOn` zum gespeicherten Table-Stil vor dem ersten Rendern, beim Stilwechsel und bei Bedarf in der Table-Vorschau bzw. im Editor. Der Editor liegt in der bestehenden Settings-Identität. Die Smoke-Tests prüfen die Ladepfade und die bestehenden Controls. Der Kombilauf startet einmalig mit `/bfltableprobe` aus Modern nach einem Reload. Er misst die Anzeigezeit vor der erzwungenen GC und danach den Speicher aller Companions. Who/Gilde und der im Hauptaddon zugerechnete Zuwachs bei der ersten Darstellung bleiben die folgenden Kandidaten.
3. **3c · Kandidat gegen Referenz.** Verglichen werden der Cold-Start, Modern-Öffnung und Raid ohne Table, dazu erster Table-Aufruf, Table-Editor bzw. Vorschau, Schließwerte nach GC und Wiederbesuch. Gespeicherten Table-Stil und Rückwechsel zwischen Modern, Legacy und Table prüfen. Bei geänderten Ansichtsreferenzen per Keybind/Escape schließen und nach Datenereignis zurückkehren. Die reine Zeitmessung hält GC aus dem gemessenen Intervall heraus.

### Table · erstes Live-Messpaar

Retail-Build 71319, Modern, Blizzard-Theme und enUS. In beiden Läufen sind 136 Battle.net-Freunde vorhanden. 59 sind in der Referenz online, 60 im Kandidaten. Der direkte Raid-Aufruf lässt in beiden Läufen den Roster leer. Die erste Modern-Öffnung veröffentlicht jeweils dieselbe Anzahl von 137 Datensätzen.

| Phase | Änderung der Addon-Familie offen / geschlossen nach GC | Zeit bis zum nächsten Frame, Referenz → Kandidat |
|---|---:|---:|
| Start | +1,3 KiB | TOC 99,5 → 69,2 ms, erster Frame nach Ladebildschirm 967,4 → 981,3 ms |
| Raid | −285,8 / −285,8 KiB | 53,9 → 47,9 ms |
| Modern | −283,2 / −283,2 KiB | 21,8 → 21,2 ms |
| Modern-Wiederbesuch | −283,2 / −283,2 KiB | 17,1 → 15,2 ms |
| Table | −55,4 / −57,3 KiB | 26,3 → 26,3 ms |
| Table-Editor | +844,2 / +4,9 KiB | 53,5 → 56,5 ms |

Die Editor-Phase enthält im Kandidaten eine weitere Roster-Veröffentlichung (Version 2 → 3), während die Referenz bei Version 2 bleibt. Bis zur Beruhigung vergehen dort 53,5 → 246,8 ms. Dieser Kombilauf öffnet den Editor bei zuvor geschlossenem Hauptfenster. `1d44facc` misst den anderen Fall mit durchgehend sichtbarem Table-Fenster. Die Login-Zeiten kommen aus einem Messpaar und dienen bis zu den Wiederholungen als Einzelwerte.

### Editor bei offenem Table · `1d44facc`

Retail-Build 71319, 136 Battle.net-Freunde, davon 65 online. Table bleibt während beider Editor-Runden sichtbar. Der veröffentlichte Roster bleibt bei Version 1 und 137 Datensätzen. Der Referenzpunkt vor dem ersten Editor-Aufruf liegt nach GC bei 10.703,69 KiB (10,45 MiB) für die Addon-Familie.

| Editor-Runde | Bis zum nächsten Frame | Speicher nach Schließen und GC | Roster während der Runde |
|---|---:|---:|---|
| Erster Aufruf | 34,06 ms, davon 26,90 ms synchron | 12,01 MiB (+1.597,20 KiB gegenüber offenem Table) | 0 Scan-Starts, 0 Veröffentlichungen, 0 Freundeslistenereignisse |
| Wiederbesuch | 17,16 ms, davon 10,71 ms synchron | 12,66 MiB (+2.263,38 KiB gegenüber offenem Table) | 2 Scan-Starts, 0 Veröffentlichungen, 24 Freundeslistenereignisse |

Beim ersten isolierten Aufruf bindet der offene Editor 1.603,83 KiB zusätzlich. Nach dem Schließen gehören rund 1.302 KiB davon zum geladenen Settings-Companion. Nach dem zweiten Schließen steigt die Familiensumme um weitere 666,19 KiB, fast vollständig im Hauptaddon. Der Settings-Companion bleibt am Schließpunkt gleich groß. Der zweite Schließwert beschreibt einen Wiederbesuch mit Hintergrundarbeit.

Die Zahl der Scan-Starts aus `1d44facc` umfasst auch den Aufruf, der den Chunk-Worker startet. Im Table-Pfad kann der Worker neue Datensätze im Reservepuffer sammeln und bei identischem Snapshot die veröffentlichte Version und den Provider beibehalten. Der Index-Aufbau liegt hinter dieser Rückgabe. Solange das Hauptfenster sichtbar ist, behält BetterFriendlist den Reservepuffer. Der Smoke mit 150 Battle.net-Datensätzen reproduziert den gefüllten Reservepuffer bei unverändertem veröffentlichtem Roster. `1d44facc` misst den Anteil des Puffers an den 666,19 KiB noch nicht. Im älteren separaten Test `8d4d2f5a` gab das Lösen der Reserve rund 494 KiB für Datensätze und weitere 6 KiB für den Index frei.

In `a3b9ee96` bleiben Reserve und Scan-Zähler in beiden Editor-Runden unverändert. Zwischen den zwei Schließpunkten nimmt der Speicher um **4,34 KiB** zu. Der danach gezielt ausgelöste Table-Scan erhöht die Summe nach GC um **659,88 KiB**. Der Chunk-Worker legt 137 Reserve-Datensätze ab und erkennt den veröffentlichten Table-Snapshot als unverändert. Beim Lösen der Reserve-Datensätze werden **654,18 KiB** frei. Der Reserveindex ist leer und bringt **0 KiB**. Die Differenz zum unmittelbar vorherigen Editor-Schließpunkt beträgt danach **5,70 KiB**. Veröffentlichter Roster, aktiver Index und DataProvider bleiben bei der Freigabe erhalten. Damit ist der Reservepuffer als Hauptursache für einen Zuwachs derselben Größenordnung reproduziert. Der genaue Anteil im ursprünglichen Lauf `1d44facc` bleibt eine Einordnung aus diesem kontrollierten Vergleich.

Der Kandidat löst die Reserve-Referenzen nach einem bestätigten, unveränderten Table-Snapshot bereits bei offenem Fenster. Der kurze `/bflreservescan`-Lauf hält Table offen und stößt zwei unveränderte Scans an. Er misst die Gesamtdauer und die Zeit in den Worker-Slices vor der erzwungenen GC. Der zweite Scan erfasst die Kosten ohne die alte Reserve. Die Abnahme vergleicht den Speicher nach beiden Scans und die Dauer des Folgescans mit `db11df1a`. Die veröffentlichten Roster- und Provider-Referenzen müssen in beiden Scans gleich bleiben.

Im Kandidatenlauf `187c24e4` bleiben veröffentlichter Roster und Provider in beiden Scans identisch. Die Reserve enthält danach 0 Datensätze und 0 Indexeinträge. BetterFriendlist und geladene Companions belegen nach GC nach beiden Scans **10.699,45 KiB** und nach dem Schließen **10.679,24 KiB**. Bei offenem Table-Fenster liegt der Wert nach beiden Scans **5,63 KiB** über dem Wert vor den Scans. Der Folgescan dauerte **54,82 ms** insgesamt und **27,32 ms** in den Worker-Slices. In `db11df1a` hält die Referenz bei offenem Table nach beiden Scans 137 Reserve-Datensätze und 0 Indexeinträge. Der Kandidat spart dort **634,79 KiB** nach GC. Gegen den jeweiligen Wert vor den Scans gerechnet sind es **637,21 KiB**. Beim Schließen geben beide Builds die Reserve frei. Der Kandidat liegt danach 2,42 KiB höher, genau wie vor den Scans. Der Folgescan dauerte **52,38 ms** in der Referenz und **54,82 ms** im Kandidaten. Davon entfielen **27,25 ms** und **27,32 ms** auf die Worker-Slices, jeweils verteilt auf 12 Slices. Beide Läufe nutzten Retail-Build 71319 und lieferten unveränderte Snapshots bei 136 Battle.net-Freunden. In der Referenz waren 60 davon online, im Kandidaten 63. Das einzelne Messpaar lässt die Schwankung der Gesamtdauer offen. Der Befund gilt für Speicher bei offenem Table nach einem unveränderten Scan. Start- und Schließspeicher adressiert dieser Schritt nicht.

## Phase 4 · Startbasis

Die Minimal-/Vollmessungen sind abgeschlossen. Auf dem damaligen Layout lagen Minimalstart und Vollstart mit aktuellem Profil bei **4,18 und 8,20 MiB**, mit frischem Profil bei **3,51 und 7,53 MiB**. Damit entfallen rund 0,67 MiB auf den Profilunterschied und rund 4,02 MiB auf den Unterschied zwischen Minimal- und Vollstart dieser Messserie. Die TOC-Aufteilung `1ccee91b` weist unter den zusätzlichen Gruppen rund **1.280 KiB Ansichten**, **882 KiB Freundesfenster**, **635 KiB Themes/Integrationen** und **489 KiB Settings/Dialoge** aus. Diese Zuordnung stammt aus dem Stand vor den späteren Tab-Auslagerungen.

Die jüngste geschlossene Startmessung `187c24e4` liegt auf Retail-Build 71319 nach GC bei **7,77 MiB im Hauptaddon** und **8,07 MiB für die Addon-Familie**. Beide Werte stammen aus dem Zustand vor dem ersten Öffnen. Der veröffentlichte Freundes-Roster ist an diesem Messpunkt leer.

1. **Voranalyse abgeschlossen.** Der gemeinsame Startpfad ist der größte noch geladene Bereich. `1ccee91b` ordnete ihm am TOC-Ende **3,20 MiB** zu. Darin ist der zusammenhängende Block aus Core, Bibliotheken, Lokalisierung, Hilfsfunktionen und gemeinsamen Daten mit **1,63 MiB** der größte Einzelabschnitt. Die heutigen Manifeste laden diesen Abschnitt weiterhin vor der Fensterlogik. Von 24 auf enUS geladenen direkten TOC-Einträgen dieses Abschnitts stimmt der Inhalt bei 23 mit der alten Messkopie überein. Core hat sich geändert. Die ältere Detailmessung `b4899410` ordnete Datenbank-, Kontakt-, Tag- und Filtercode in ihrer eigenen Gruppierung **1,02 MiB** zu. Der Profilanteil von rund 0,67 MiB stammt aus dem separaten Minimal-/Vollvergleich. Die historischen Werte begründen die Priorität der Untersuchung. Aktuelle Einzelwerte und Einsparpotenziale bleiben offen.
2. **Aktuellen Vollstart gemessen.** `6ebb5348` enthält drei vollständige Reloads auf Retail-Build 71319 mit enUS, Modern, Blizzard-Theme und beiden Brokern. Nach GC belegt das Hauptaddon im Median **7.974,59 KiB (7,79 MiB)**, die Addon-Familie **8.279,46 KiB (8,09 MiB)**. Die Spanne der Familiensumme beträgt 0,04 KiB. Von den Companions sind nur Menübrücke und Broker geladen. Die Zuordnung beschreibt die Veränderung zwischen zwei GC-Marken auf dem Ladepfad.

| Größere Startabschnitte | Median nach GC |
|---|---:|
| Core, Bibliotheken, Lokalisierung, Helfer und gemeinsame Daten | 1.674,83 KiB |
| Davon Lokalisierung | 661,15 KiB |
| Davon Core / QTip | 199,09 / 100,96 KiB |
| Datenbank-, Kontakt-, Tag- und Filtercode | 846,95 KiB |
| TOC-Ende bis Beginn der Datenbankinitialisierung, inklusive Profilübernahme | 673,83 KiB |
| Theme-Code | 584,96 KiB |
| FriendsUI | 578,70 KiB |
| Settings-Helfer und Auto-Assist | 533,01 KiB |
| FriendsList-Code | 506,50 KiB |

Die Datenbankinitialisierung selbst legt in diesem Profil 0,38 KiB zu. Zwischen der Datenbankinitialisierung und dem Companion-Laden sinkt der Wert um 159,93 KiB. Das Intervall umfasst unter anderem die Locale-Finalisierung. Danach legt die Modulinitialisierung im Hauptaddon 283,54 KiB zu. Die beiden Broker belegen am Endpunkt zusammen 298,93 KiB. Die vollständige Aufstellung liegt in `phase4-ram.tsv` neben dem Export.

3. **Fenster- und Theme-Code als erstes Paket prüfen.** FriendsUI und Themes kommen zusammen auf **1.163,66 KiB** beim Laden mit Blizzard-Theme. Den Umfang des tatsächlich verschiebbaren Codes über die Aufrufer bestimmen. Fensterlayout und fenstereigene Skin-Methoden kommen für das vorhandene Fensterpaket infrage. Native Redirects, Social-Events und die Theme-Auswahl laufen früh. Settings und Broker können gemeinsame Theme-Daten vor dem Hauptfenster anfragen. Die 1.163,66 KiB bezeichnen die beiden Ladeintervalle insgesamt. Mindestens 512 KiB weniger Startspeicher im Median bleiben das Ziel für ein größeres Paket. Startup-Zeit ohne GC während der Zeitmessung erfassen und Erstaufruf sowie Schließzustand gegenprüfen.

Der Kandidat `de22da0c` und die Referenz `70074682` verwenden dieselbe Messfolge. Drei Reloads mit geschlossenen Fenstern messen Ladezeit und Startspeicher nach GC. Nach dem dritten Start öffnet und schließt `/bflwindowprobe` die Freundesliste zweimal. Der Helfer erfasst erste Darstellung, vollständigen Roster und Speicher nach GC. Der Kandidatenexport ist vollständig. In allen drei Läufen bleibt der Fenster-Companion beim Start ungeladen. BetterFriendlist samt geladenen Companions belegt nach GC im Median 8.097,51 KiB. Der TOC-Abschnitt liegt im Median bei 69,88 ms. Die erste Darstellung benötigt bei den zwei Öffnungen 129,43 ms und 15,08 ms. Die 68 QA-Smokes sind durch, das Warning-Delta ist null.

Der Vergleich mit `70074682` ist ausgewertet. Beide Varianten haben drei gültige Starts auf Retail-Build 71319 mit enUS, Modern, Blizzard-Theme und beiden Brokern. Der Fenster-Companion bleibt beim Start in beiden Varianten ungeladen. Der Kandidat spart im Median **165,34 KiB für die Addon-Familie** (8.262,84 → 8.097,51 KiB) und **165,43 KiB im Hauptaddon**. Der TOC-Abschnitt liegt bei **70,83 → 69,88 ms**. Bis zum ersten Spiel-Frame sind es **848,69 → 825,42 ms**, bei überlappenden Spannen (837–851 ms und 823–845 ms).

Beim ersten Öffnen erscheint die Liste nach **132,58 → 129,43 ms**. Der vollständige Aufbau endet nach **146,97 → 143,69 ms**. Nach dem ersten Schließen liegen beide Varianten nach GC bis auf 2,12 KiB gleichauf. Beim Wiederöffnen erscheint die Liste nach **15,04 → 15,08 ms**. Die Referenz verwendet den Roster wieder. Im Kandidaten stieg der Ereigniszähler zwischen den Öffnungen von 12 auf 17 und der Roster wurde erneut gescannt. Daher liegt der vollständige Aufbau bei **15,04 → 93,65 ms** unter verschiedenen Datenbedingungen. Die Start-RAM-Ersparnis ist reproduziert und liegt unter dem Phase-4-Ziel von 512 KiB für ein größeres Paket.

### Datenbank, Kontakte, Tags und Filter

Der Lauf `6ebb5348` misst **158,53 KiB Datenbank-Code** und **688,42 KiB** für acht Module von Title Friend Notes bis zur Filter-/Sortierregistrierung. Die beiden Ladeintervalle ergeben 846,95 KiB. Profilübernahme und Datenbankinitialisierung haben eigene Messpunkte. In `1ccee91b` war `TagChips.lua` separat messbar und belegte 83,25 KiB nach GC. Die Datei stimmt mit dem aktuellen Stand überein. Verbrauch und Einsparung der einzelnen übrigen Teile brauchen einen A/B-Vergleich.

| Ladegrenze | Code für den späteren Aufruf | Vertrag am normalen Einstieg |
|---|---|---|
| Bestehender Settings-Companion | Profil-Importvalidator aus `DB:PrepareImportedProfile` mitsamt den ausschließlich dafür verwendeten Prüfungen. Filter- und Sortiereditor mit Vorlagen, Editor-Vorschau, Trefferzählung und Erstellen, Ändern und Löschen eigener Definitionen. | Start mit vorhandenen Filtern und Sortierungen versorgt den Broker weiterhin. Gemeinsame Schema- und AST-Prüfungen bleiben für gespeicherte Filter verfügbar. Import und fehlgeschlagener Import erhalten die vorhandene transaktionale Anwendung und den Schutz lokaler privater Daten. |
| Bestehender Tag-Editor und die Einstellungen | Symbolkatalog, Label-Beispiele und reine Editor-Methoden. Methoden mit Zugriff aus Freundesmenü, dynamischen Gruppen und Broker bleiben an diesen Einstiegspunkten verfügbar. | Direkt geöffneten Tag-Editor, Tag-Anlage per Kontextmenü, native Tag-Synchronisation und Reihenfolge der Gruppen prüfen. |
| Bestehender Fenster-Companion | Freundeslisten-Zeilen, Höhenberechnung, Zeilen-Cache und Gruppenkopf-Icon. Das gemeinsame Zelllayout wird von Broker, Table und Tooltips genutzt. | Broker, Settings- und Tag-Editor-Vorschau vor dem Hauptfenster sowie Classic beim ersten Anzeigen prüfen. |
| Kontakt- und Charakterdialoge | Fensteraufbau und Popup-Registrierung für private Notizen und die Bearbeitung bekannter Charaktere bei der ersten Aktion. | Menüeinträge, Datenschutz und Combat-Schließen weiterhin über die regulären Einstiege prüfen. Kontaktidentität bleibt für Auto-Assist und native Menüs verfügbar. Beobachtung und Suchabgleich bleiben Teil des Roster-Pfads. |
| Client-Grenze | Title Friend Notes auf Retail und Classic früh überspringen, sobald der vor dem Modul gesetzte Client-Typ feststeht. | Forever behält Event-Abos, Queue, lokale Backups und Reconnect-Verarbeitung ab Login. |

Erstes zusammenhängendes Paket sind Profilimport und Filter-/Sortiereditor im bestehenden Settings-Companion. Den Forever-Guard je Client separat prüfen. Für den Vergleich beide Broker mit einem gespeicherten individuellen Filter testen, dann direkt Settings und den Import aufrufen. Start-RAM nach GC, TOC-Zeit und die erste Nutzung des verschobenen Codes festhalten.

Der Kandidat `236d6ce8` enthält den Profiltransfer samt Codec und den Filter-/Sortiereditor im bestehenden Settings-Companion. Die Referenz `8084c673` enthält den vorherigen Fensterumbau. Beide Messkopien erfassen bei geschlossenen Fenstern drei vollständige Starts. Der Helfer aktiviert bei Bedarf einen bereits gespeicherten eigenen Filter für das Messintervall, prüft den Filteraufruf des Friends-Brokers und die beiden Broker-Objekte, erfasst die Prüfsumme der ausgewählten Regel und stellt Auswahl und Sichtbarkeit wieder her. Beim frühzeitigen Reload werden die Werte ebenfalls zurückgesetzt. Kombiniert ausgewertet werden TOC-Zeit, Zeit bis zum ersten Frame und Start-RAM nach GC bei ungeladenem Settings-Companion. Die drei Durchläufe und die Wiederherstellung sind im Offline-Harness geprüft. Alle 68 Smokes sowie Package- und Warning-Delta-Prüfung sind durch. Der Kandidatenexport ist vollständig. Drei Starts mit beiden Broker-Objekten, derselben gespeicherten Filterregel im Friends-Broker und ungeladenem Settings-Companion ergeben im Median 7.994,33 KiB nach GC für die Addon-Familie und 67,78 ms TOC-Zeit. Referenz `8084c673` ist in Retail installiert.

Das Messpaar `236d6ce8` und `8084c673` hat je drei gültige Starts auf Retail-Build 71319 mit enUS, Modern, Blizzard-Theme, denselben beiden Brokern und derselben gespeicherten Filterregel im Friends-Broker. Settings und Fenster-Companion bleiben in beiden Varianten ungeladen. Der Median nach GC sinkt für die Addon-Familie von **8.090,73 auf 7.994,33 KiB** und im Hauptaddon von **7.792,31 auf 7.695,92 KiB**. Das sind jeweils **96,40 KiB**. Die TOC-Zeit sinkt im Median von **71,46 auf 67,78 ms**. Alle drei Vergleichspaare zeigen weniger Start-RAM und kürzere TOC-Zeit. Bis zum ersten Spiel-Frame steigt der Median von **831,95 auf 847,91 ms** bei überlappenden Spannen von 825–844 und 825–849 ms. Die drei Starts messen den kalten Ladepfad mit geschlossenem Settings-Fenster. Der Zeitpunkt der ersten Nutzung von Profiltransfer und Editor bleibt für diesen Vergleich offen.

### TagChips · Broker vor dem Fenster

`1ccee91b` hat **83,25 KiB nach GC für die komplette Datei** gemessen. Die Datei ist bytegleich mit dem aktuellen Stand. Die Auslagerung der Zeilenlogik betrifft nur einen Teil davon. Der konkrete Gewinn bleibt bis zum A/B-Lauf offen.

| Code | Ladepunkt |
|---|---|
| `EnsureRow`, `GetRowData`, `GetRowExtraHeight`, `GetAvailableRowWidth`, `GetRowAnchor`, `UpdateRowChips` und `ShowGroupHeaderIcon` mit Zeilen-Cache, Identitäts- und Höhenlogik | Bestehender Fenster-Companion. Auf Mainline lädt er vor dem Erzeugen des Fensters. Auf Classic und für Settings-/Tag-Editor-Zeilenproben muss die Erweiterung vor der ersten Höhenberechnung bereitstehen. Eine bloße Context-Erstellung für eine Broker-Vorschau benötigt diese Erweiterung noch nicht. |
| `GetVisibleRowTags`, `LayoutCellTags`, Chip-Erstellung, Layout-Metriken und Tooltip-Einbettung | Gemeinsam verfügbar. Beim Advanced-Friends-Broker ruft die sichtbare Tags-Spalte `GetVisibleRowTags(..., "broker")` und anschließend `LayoutCellTags` auf. Table benutzt dieselben Methoden. Der eingebettete Freundes-Tooltip nutzt denselben internen Layout-Renderer. Der Broker-Detailtooltip gibt Tags als Text aus. |
| `CreateStandaloneChip` und `UpdateStandaloneChip` | Nur der Tag-Editor nutzt diese beiden Methoden für die Symbolvorschau. Seine beiden Aufrufer können die gemeinsamen Chip-Grundfunktionen bei Bedarf verwenden. |

Die Zeilen-Erweiterung ergänzt die bestehende TagChips-Modultabelle, damit bereits angelegte Vorschau-Kontexte dieselben Methoden sehen. Die Ladegrenze sitzt vor der ersten Darstellung oder Zeilenhöhenmessung. Settings erzeugt auch für eine Broker-Vorschau einen Listen-Kontext. An dieser Stelle würde ein bedingungsloses Laden des Renderers den falschen Companion aufwecken. Die Gruppen- und Streamer-Filterung sowie die versionsgebundenen Zeilen-Caches gelten auf den späteren Pfaden weiter.

Abnahme zuerst nach Reload am Advanced-Friends-Broker mit sichtbarer Tags-Spalte und einem tatsächlich getaggten Kontakt. Chips anzeigen und messen, ob Fenster, Table und Settings ungeladen bleiben. Danach Freundesliste mit dynamischer Tag-Gruppe sowie direkte Settings- und Tag-Editor-Zeilenproben, Table und den ersten Classic-Listenaufbau prüfen. Start- und Hover-RAM nach GC sowie Zeit bis zur ersten Chips-Anzeige vergleichen. Der erste Schnitt verwendet bestehende Addon-Identitäten.

### Produktionsstart Richtung 6 MiB

| Start nach GC mit dem aktuellen Profil | Hauptaddon | Addon-Familie |
|---|---:|---:|
| Historischer Minimalstart `1d8b3d19` | 3,89 MiB | 4,18 MiB |
| Historische Vollreferenz `65fce739` | 7,91 MiB | 8,20 MiB |
| Jüngster vollständiger Stand `236d6ce8` mit beiden Brokern und gespeichertem eigenen Filter | 7,52 MiB | 7,81 MiB |

Der historische Minimalstart schloss zusätzlich zu Ansichten auch Teile des Hintergrundpfads aus. Die **3,63 MiB** Abstand zum aktuellen Vollstand zeigen den Unterschied zwischen den gemessenen Startkonfigurationen. Für 6 MiB bei unverändertem Login-Verhalten fehlen gegenüber `236d6ce8` rund **1,81 MiB** für die gesamte Addon-Familie. Die 6 MiB sind ein Zielwert. Der Minimalstart liefert dafür keine belastbare Untergrenze.

Als zusammenhängendes Paket gehen die restliche Settings-Oberfläche mit Kategorien, Fenster-Callbacks und UI-spezifischen Methoden sowie die internen FriendsUI-Tests aus dem Login-Pfad. Die Oberfläche lädt im bestehenden Settings-Companion. Die Tests laden im DevTools-Companion des QA-Builds. Die Broker, der gespeicherte Filter, Auto-Assist, Quick-Join-Toasts und die bestehenden Hintergrund-Events behalten ihre Login-Einstiege. Gemeinsame Settings-Helfer für weitere Fenster und Broker-Vorschauen bleiben verfügbar.

`2608c456` und `e9913e63` messen je drei Starts im selben Profil mit beiden Brokern und derselben gespeicherten Filterregel. Der Helfer erfasst den Speicher der gesamten Addon-Familie nach drei Sekunden und GC sowie die TOC-Zeit und die Zeit bis zum ersten Spielframe. Settings und Fenster bleiben geschlossen. PackageCheck, Warning-Delta und alle 68 Smokes sind durch. Der QA-CleanCopy registriert beim Nachladen von DevTools dieselben 37 FriendsUI-Tests.

Beide archivierten Exporte enthalten je drei gültige Starts auf Retail-Build 71319 mit enUS, Modern, Blizzard-Theme, beiden Brokern und derselben vom Friends-Broker verwendeten eigenen Filterregel. Settings und Fenster-Companion bleiben in allen Runden ungeladen.

| Median | Referenz `e9913e63` | Kandidat `2608c456` | Änderung |
|---|---:|---:|---:|
| Hauptaddon nach GC | 7.695,92 KiB | 7.411,65 KiB | −284,27 KiB |
| Addon-Familie nach GC | 7.994,33 KiB | 7.710,09 KiB | −284,24 KiB |
| TOC-Zeit | 68,95 ms | 68,28 ms | −0,66 ms |
| Bis zum ersten Spielframe | 838,75 ms | 853,13 ms | +14,38 ms |

Der RAM-Gewinn liegt in allen drei Runden bei rund 284 KiB und senkt die Familiensumme auf 7,53 MiB. Die TOC-Spannen (66,86–77,43 bzw. 65,73–80,78 ms) und die Spannen bis zum ersten Spielframe (832,44–919,64 bzw. 835,79–918,69 ms) überlappen deutlich. Die erste Settings-Nutzung im Client steht aus. Der Kandidatenstand ist als CleanCopy in Retail installiert. Alle 576 Dateien wurden anhand der geprüften Kopie verifiziert.

### Nächster größerer Block · Ansichtslogik vom Hintergrund trennen

Auf dem aktuellen Stand ist die zusammenhängende nächste Ladegrenze der verbliebene Code für die geschlossenen Ansichten. Der lokale Lua-5.4-Vergleich ersetzt ausgewählte Funktionskörper in temporären Kopien durch leere Methoden und misst nur die Kosten der kompilierten Funktionen. Die Ergebnisse dienen zur Priorisierung. Die WoW-Ersparnis nach GC wird im A/B-Test gemessen. Gemeinsame Helfer, XML und Frame-Instanzen sind in diesen Zahlen nicht enthalten.

| Gruppe | Lokal zugeordnete Funktionskörper |
|---|---:|
| Who und Gilde · Suche, Layout, Zeilen, Gilden-News und Mitgliederfenster | 152 KiB |
| Freundesliste · Scroll- und Navigationssteuerung, Layout und Zeilen | 52 KiB |
| Raid und Quick Join · UI-Controls und sichtbare Zeilen | 38 KiB |
| Raid und Quick Join · Test-Presets und Simulation | 38 KiB |
| **Zusammen** | **280 KiB** |

- **Who und Gilde.** Die Renderer in `BetterFriendlist_DeferredViews` übernehmen den verbleibenden Ansichtsaufbau, inklusive Classic-Varianten. Who behält die Anfragezuordnung, den Timeout und die Behandlung von `WHO_LIST_UPDATE` bei geschlossenem Fenster. Gilden-Roster, MOTD-/News-Invalidierung und Ereignisse bleiben für Broker und Hintergrund verfügbar. Theme- und Daten-Callbacks behalten einen Einstieg mit Sichtbarkeitsprüfung.
- **Raid und Quick Join.** Sichtbare Controls und Zeilen kommen in die bestehenden Tab-Companions. Die Mock-Presets und Simulationen laden über DevTools. Auto-Assist, Gruppenstatus, Ready-Check-Ereignisse und Quick-Join-Toasts behalten ihre Login-Einstiege.
- **Freundesliste.** Fenster-, Navigations- und Scrollmethoden kommen in den vorhandenen Fenster-Companion. Abfragen, Filter, Roster, gemeinsame Formatierung und Tag-Daten bleiben für Broker und Hintergrundpfade verfügbar.

Die frühere Lokalisierungsmarke von 661 KiB enthält den noch registrierten Locale-Loader. Im aktuellen lokalen enUS-Modell ergeben 1.055 Schlüssel mit ausschließlich wörtlichen Verweisen aus Companions rund 118 KiB als Größenordnung. Dynamische Schlüssel und die 10 weiteren Sprachen brauchen vor einem Schnitt eigene Prüfungen. Die aktuellen SavedVariables liegen im isolierten Lua-Modell bei rund 400 KiB. KnownCharacters und ContactMemory sind mit 84 und 69 KiB die größten zugeordneten Tabellen, mit weiterhin benötigten Kontaktdaten. Beides bleibt hinter dem zusammenhängenden Ansichts-Paket.

Das Paket nutzt dieselben Addon-Identitäten. Für die Abnahme drei geschlossene Starts mit beiden Brokern und derselben eigenen Filterregel messen. Danach Broker-Tooltip bei geschlossenem Fenster, erste native Who-Antwort, Gildenereignisse, Gruppenstatus/Auto-Assist und Quick-Join-Toast aus einem frischen Login prüfen. Anschließend die betroffenen Ansichten, Classic-Einstiege und QA-Vorschauen öffnen. Die aktuelle Familiensumme liegt **1,53 MiB über 6 MiB**. Dieses Paket ist ein messbarer nächster Beitrag. Größere Einsparungen über seine Grenze hinaus brauchen eine aktuelle Zuordnung des danach verbleibenden Startspeichers.

Der kurze Kombilauf `5958ef1f` und die Referenz `98a7dbb1` erfassen je drei Starts mit geschlossenen Fenstern. Der Helfer bestätigt beide veröffentlichten Broker-Objekte und dieselbe gespeicherte Filterregel im Freunde-Broker. Er misst die TOC-Zeit und die Zeit bis zum ersten Spielframe, danach den Start-RAM nach drei Sekunden und GC. Die verschobenen Test-Presets bleiben im QA-Paket über ihre internen Slash-Befehle erreichbar. Auf Classic wartet der Renderer bei geschlossenem Fenster bis zum ersten Anzeigen. Ein Smoke prüft dabei den aktuellen ausstehenden Renderzustand.

Der erste Kandidat `e34a6778` traf beim Login auf den bereits geladenen nativen Dialog `FriendsFriendsFrame`. Dessen Styling gehört zum Startpfad. Auch der gemeinsame Layout-Einstieg bleibt für separat geöffnete Settings verfügbar. Der Regressionstest führt den Login-Callback, den Blizzard-Lade- und Anzeigepfad sowie den Settings-Einstieg mit ungeladenem Fenster-Companion aus. PackageCheck, Warning-Delta und alle 68 Smokes sind durch. Für den Vergleich zählt `5958ef1f`.

Der Kandidatenexport `5958ef1f` enthält drei vollständige Starts ohne berichtete Lua-Fehler. Beide Läufe verwenden Retail-Build 71319 mit enUS, Modern, Blizzard-Theme, beiden Brokern und derselben gespeicherten Filterregel. Fenster-, Tab- und Settings-Companions bleiben in allen sechs Runden ungeladen.

| Median | Referenz `98a7dbb1` | Kandidat `5958ef1f` | Änderung |
|---|---:|---:|---:|
| Hauptaddon nach GC | 7.411,65 KiB | 6.985,20 KiB | −426,45 KiB |
| Addon-Familie nach GC | 7.710,09 KiB | 7.283,89 KiB | −426,20 KiB |
| TOC-Zeit | 67,38 ms | 61,02 ms | −6,36 ms |
| Bis zum ersten Spielframe | 855,31 ms | 816,16 ms | −39,15 ms |

Der Start-RAM sinkt in allen drei Vergleichspaaren auf rund 7,11 MiB für die Addon-Familie. Bis 6 MiB bleiben 1,11 MiB. Die TOC-Zeit sinkt in zwei der drei Paare bei überlappenden Spannen von 66,04–79,92 und 60,32–71,49 ms. Bis zum ersten Spielframe ist der Kandidat in allen drei Paaren schneller (Referenz 850,72–863,46 ms, Kandidat 803,25–844,01 ms). Der Lauf erfasst den geschlossenen Startzustand. Die erste Darstellung der betroffenen Ansichten bleibt ein eigener Messpunkt.

### Bedingter Skin-Start und verbliebene UI-Methoden

Der stärkste neue Hebel für das gemessene Blizzard-Profil ist der bereits zum Login geladene eingebaute Skin. `SkinEngine.lua` und `DarkTheme.lua` sind seit der historischen TOC-Gruppenmessung unverändert. `DarkTheme:Initialize` und `OnPlayerLogin` aktivieren den Skin für Dark, Custom, Atrocity und MSUF. Blizzard ruft den Deaktivierungs- und Wiederherstellungspfad auf. Im isolierten lokalen Lua-5.4-Lauf halten die beiden ausgeführten Module nach GC zusammen **311 KiB**. Die separat geladene Standardpalette hält **8 KiB**. Das beschreibt die lokale Modulgröße. Die 585 KiB der alten TOC-Theme-Gruppe enthalten weitere Dateien.

| Teil des nächsten Pakets | Konkrete Ladegrenze |
|---|---|
| Eingebauter Skin | Theme-Auswahl, Standardfarben und gemeinsame Palette bleiben im Startpfad. `SkinEngine` und `DarkTheme` laden beim Start, wenn der gewählte Skin sie braucht, oder beim späteren Theme-Wechsel vor dem erstmaligen Anwenden. Die Datenschutzvorschau greift heute direkt auf `SkinEngine.colors` zu und braucht Zugriff auf dieselben Standardfarben bei Blizzard-Theme. Die Broker behalten ihre vorhandenen Tooltip-Pfade und ihre Farben. |
| Freundesliste | Anzeigeliste, Provider, Zeilenformatierung und Menüs der eigenen Liste laden im Fenster-Companion. Der Kern hält den Render-Einstieg für Ereignisse bei geschlossenem Fenster sowie Roster, gespeicherten Filter, gemeinsame Namen und native Menüanbindung. Settings- und Tag-Editor-Zeilenproben sichern die benötigten Renderer vor Erstellung ihrer Beispielzeilen. |
| Settings und Auto-Assist | Settings-spezifische Controls und den Editor samt Vorschlagsliste in den Settings-Companion ziehen. Zielauflösung, Gruppenereignisse und Promotion-Queue behalten ihre bisherigen Login-Einstiege. Die gemeinsam genutzten Controls für andere Fenster bleiben verfügbar. |

Im gemeinsamen Kompiliermodell ergeben die ausgewählten Freundeslisten- und Settings-Methoden **229 KiB**. Das Paket einschließlich bedingt geladener Skin-Module ergibt nach Verrechnung geteilter Lua-Strings **488 KiB auf dem Blizzard-Pfad**. Beide Angaben stammen aus kompilierten lokalen Kopien des aktuellen Stands. Sie enthalten keine WoW-Laufzeitzuordnung und sind kein Freigabewert. Für die gesamten fehlenden **1,11 MiB** liegt damit noch kein belegter Schnitt vor. Die letzten geprüften enUS-Texte mit ausschließlich Verweisen aus Companions ergeben rund 118 KiB im lokalen Datenmodell. Das aktuelle gespeicherte Profil umfasst im lokalen Modell rund 400 KiB einschließlich weiter benötigter Kontaktdaten.

Ein A/B-Paar auf demselben Blizzard-Profil erfasst in einem Paket Start-RAM nach GC und Ladezeit mit aktiven Brokern und derselben Filterregel. Danach die ersten Broker-Tooltips, den nativen Freunde-von-Freunden-Dialog, separat geöffnete Settings samt Datenschutzvorschau, den ersten Freundeslistenaufbau und den Auto-Assist-Editor prüfen. Den Gegenpfad mit bereits gespeichertem Dark oder Custom separat abnehmen. Bei diesen Themes muss die vorhandene Darstellung schon vor der ersten Nutzung verfügbar sein. Eine zusätzliche Addon-Identität für den eingebauten Skin kommt nur infrage, wenn die vorhandenen Companions die Ladegrenze ohne Mitladen von Settings oder Freundesliste nicht abbilden können.

### Paket umgesetzt · Skin, Zeilen und Settings-Editoren

Der Start lädt den eingebauten Skin nur für Dark, Custom, Atrocity und MSUF. Die Standardfarben bleiben im Kern. Der eigene Companion kann den Skin bereitstellen, ohne dafür das Freundesfenster oder Settings zu laden. Das fügt eine installierte Addon-Identität hinzu, die im Blizzard-Vergleich ungeladen bleibt. Das Fenster lädt seinen Zeilenaufbau, seine Zeilenformatierung und die DataProvider-Aktualisierung beim ersten Aufruf. Der Settings-Companion übernimmt die zusätzlichen Settings-Controls und den Auto-Assist-Editor. Die laufende Auto-Assist-Logik, Filter und Broker behalten ihre Login-Einstiege.

Das Messpaar `1ae7932a` und `f95b224c` hat je drei gültige Starts auf Retail-Build 71319, Modern, Blizzard-Theme, enUS, mit beiden Brokern und derselben gespeicherten Filterregel. Nach GC sinkt die Addon-Familie von **7.283,89 auf 6.707,15 KiB** (−576,74 KiB). Die TOC-Zeit liegt bei 64,72 und 63,59 ms. Die Zeit bis zum ersten Spielframe liegt bei 820,56 und 847,11 ms. Die Ursache der höheren Frame-Zeit bleibt bei dieser clientweiten Messung offen. Der geprüfte Kandidat ist ohne Messhelfer in Retail installiert.

### Verbleibende 563 KiB · Menüs, Dialoge und Tooltips

Der aktuelle Lua-5.4-Vergleich der kompilierten Dateien ordnet der Menü-, Dialog- und Hinweislogik 276 KiB, der Darstellung beider Broker-Tooltips mit QTip 195 KiB und dem Freundeslisten-Tooltip mit der Recent-Allies-Ansicht 139 KiB zu. Gemeinsam ergeben die ausgewählten Schnitte **606 KiB im Modell**. Größen für native Frames, verbleibende Einstiegspunkte, tatsächlichen WoW-Speicher nach GC und Kosten der ersten Nutzung müssen im Client geprüft werden. Der frühere Retail-Lauf `6ebb5348` maß die QTip-Bibliothek separat bei 101 KiB nach GC. Mehrere der betroffenen Dateien stimmen mit dessen Messkopie überein, darunter QTip, Recent Allies, Dialoge, FeatureHints und Freundeslisten-Tooltip.

Die Locale-Tabelle ist ein möglicher Puffer. Der lokale Test mit 1.117 wörtlich ausschließlich in bestehenden Companions gefundenen Schlüsseln spart etwa **121 KiB**. Dynamische Referenzen, alle unterstützten Textsprachen und der QA-Wechsel müssen vor einer Aufteilung geprüft werden. Das gemeinsame Modell für die ausgewählten Code- und Locale-Schnitte kommt nach gemeinsamer String-Zuordnung auf 673 KiB. Der alte TOC-Wert der Lokalisierung umfasste auch den zur Initialisierung gehaltenen Loader.

- Broker-Datenobjekte, Zähler, Ereignisse und gespeicherten Filter ab Login bereitstellen. Die Darstellungslogik und QTip beim ersten Hover, beim ersten Broker-Kontextmenü oder bei der Settings-Vorschau laden. Den Fenster-Companion beim reinen Broker-Hover kalt lassen. Die vorhandene Broker-Addon-Identität als möglichen Einstieg für die spätere Darstellung prüfen.
- Native Menü-Registrierungen, Auswahl- und Datenschutzprüfungen ab Login verfügbar halten. Den Aufbau zusätzlicher Menüeinträge, die Dialoge und die Hinweise erst beim tatsächlichen Aufruf laden. Beim ersten nativen Menü auch außerhalb von BetterFriendlist, im Kampf sowie auf Forever mit Title Friends prüfen, dass bestehende Aktionen und Schutzprüfungen greifen.
- Den Friend-Tooltip und Recent Allies bei Bedarf über vorhandene Ladegrenzen bereitstellen. Recent-Allies-Verfügbarkeit und Navigation im Kern behalten. Den ersten Tab-Aufruf über Blizzard- und BetterFriendlist-Einstiege prüfen.
- Das Paket in einem kurzen A/B-Lauf mit drei Starts messen und den Renderer beim Login per Export kontrollieren. Danach erste Broker-Tooltips, natives Menü und Recent Allies auf Öffnungszeit und Speicher nach GC prüfen. Bei 6,55 MiB Basis beträgt das Ziel 563 KiB weniger RAM nach GC.

Das Paket ist im Worktree umgesetzt. Der gemeinsame Companion `BetterFriendlist_Interactions` wird beim ersten Menü, Dialog, Broker- oder Freundeslisten-Hover oder beim ersten Recent-Allies-Tab geladen. Beide LibDataBroker-Objekte, ihre Ereignisse und Filter sowie die nativen Menüregistrierungen laufen ab Login. Beim Recent-Allies-Tab bleiben Verfügbarkeit, Navigation und das native Ladeverhalten im Kern. Ein fehlerhafter erster Fenster-Companion-Load gibt außerdem die Erzeugungssperre wieder frei.

Der kurze Startvergleich verwendet den Kandidaten `11f5ed14` und die Referenz `cf0fa0f5`. Der Helfer erfasst nach drei Reloads jeweils Start-RAM nach GC und Ladezeit mit aktiven Brokern und derselben gespeicherten Filterregel. Beim Kandidaten prüft er, ob der Interaction-Companion im Client vorhanden und noch ungeladen ist. Die Live-Funktionsprüfung nach dem Export umfasst beim ersten Öffnen die Freundesliste, einen Broker-Tooltip, ein Kontextmenü und Recent Allies.

Das Messpaar hat je drei gültige Starts auf Retail-Build 71319 mit enUS, Modern, Blizzard-Theme, beiden Brokern und derselben gespeicherten Filterregel. Die Addon-Familie sinkt im Median nach GC von **6.709,59 auf 5.987,28 KiB** (−722,31 KiB). Das sind **5,85 MiB** beim Kandidaten und **156,72 KiB unter 6 MiB**, mit allen drei Runden unter dem Ziel. Das Hauptaddon spart 550,92 KiB, der Broker-Companion 171,39 KiB. Der Interaction-Companion bleibt am Messpunkt ungeladen. Die TOC-Zeit sinkt von **61,00 auf 53,83 ms** bei getrennten Spannen (60,12–61,02 und 51,10–56,30 ms). Bis zum ersten Spielframe steigt der Median von **838,54 auf 849,96 ms** bei überlappenden Spannen. Die Freundesliste wurde anschließend per Keybind ohne Lua-Fehler geöffnet.

### Erstaufrufe und Schließen

Der saubere Kandidatenstand ist in Retail installiert. Für den nächsten kurzen Vergleich sind `37352403` und `234fdaee` vorbereitet. Pro Build folgt auf einen Reload eine geführte Runde mit beiden Broker-Tooltips, Freundesliste, Freundeszeilen-Tooltip, nativem Kontextmenü, Gruppendialog ohne Speichern und Recent Allies. Die Zeit läuft ab dem jeweiligen Addon-Einstieg bis zur ersten sichtbaren Darstellung. Der Helfer erfasst den ersten Ladezeitanteil des gemeinsamen Companions zusätzlich und misst RAM nach GC eine Sekunde nach dem Schließen. Der spätere Aufruf einer anderen Ansicht im selben Lauf enthält weiterhin ihren ersten Aufbau. Der Companion ist bis dahin bereits geladen. Beide Läufe müssen dieselbe Broker-Eingabe und dieselbe Filterregel verwenden. Ein gesonderter Reload speichert die Messdatei.

Der Erstaufrufvergleich `37352403` gegen `234fdaee` enthält auf Retail-Build 71319 je eine vollständige Runde mit Modern, Blizzard-Theme, enUS, derselben Filterregel und beiden Broker-Tooltips per Maus. Der erste Freunde-Broker-Hover steigt von **14,82 auf 24,54 ms**, davon **9,63 ms** für das erstmalige Laden des Interaction-Companions. Die Freundesliste erscheint nach **44,01 → 36,32 ms**. Der vollständige Roster liegt nach **212,16 → 206,58 ms** vor. Die fünf übrigen Erstaufrufe unterscheiden sich in dieser Stichprobe um weniger als 1,4 ms.

Nach Schließen aller Ansichten und GC belegt die Addon-Familie **10,67 → 9,89 MiB** (−798,82 KiB). Nach den Broker-Tooltips allein liegen beide Stände innerhalb von 15 KiB; der Startvorteil wird mit dem ersten Tooltip weitgehend aufgebraucht. Der abschließende Vergleich umfasst die gesamte Sequenz. Eine erneute Runde wäre nötig, um den Beitrag einzelner Aktionen vom normalen Roster- und GC-Verlauf zu trennen.

### Ruhespeicher nach Erstaufrufen · aktueller Befund

Der Lauf 37352403 misst nach dem Schließen aller Ansichten und nach GC 9,89 MiB. Der geschlossene Startzustand desselben Laufs lag bei 5,85 MiB. Die zusätzlich gehaltenen 4,03 MiB verteilen sich laut WoW-Speicherzähler wie folgt.

| Addon | Beim Start (KiB) | Nach Schließen und GC (KiB) | Zuwachs (KiB) |
| --- | ---: | ---: | ---: |
| BetterFriendlist | 5.861,05 | 8.190,03 | 2.328,98 |
| Interactions | 0 | 828,32 | 828,32 |
| DeferredViews | 0 | 790,98 | 790,98 |
| Brokers | 127,94 | 311,16 | 183,22 |
| Menübrücke | 5,94 | 5,94 | 0 |

- **Freundesliste.** Der frühe Fenster-Messpunkt folgt dem ersten Frame nach 36,32 ms. Der Roster ist erst nach 206,58 ms vollständig. Die etwa 1.424 KiB, die beim nächsten Checkpoint im Hauptaddon dazukommen, enthalten daher auch Roster und Darstellung. Die Freigabe des Reserve-Rosters ist bereits Teil des Schließpfads. Die Ansicht hält weiterhin Referenzen über DataProvider, Zeilen und Darstellungscaches. Nächster Kandidat ist die gemeinsame Freigabe dieser Referenzen bei geschlossenem Fenster. Der publizierte Roster bleibt für Hintergrundleser verfügbar. Der frühere isolierte Roster-Test 74096656 ordnete rund 855 KiB dem aktiven Roster zu, davon rund 302 KiB den rohen Kontodetails. Diese Werte stammen aus einem älteren Stand.
- **Gilden-Broker.** Die Broker-Speicherzuordnung steigt nach dem Gilden-Tooltip um 184 KiB und bleibt bis zum Ende auf diesem Stand. Die kopierte Gildenprojektion läuft beim nächsten Zugriff ab oder wird durch ein Gildenereignis invalidiert. Beim endgültigen Schließen des Tooltips kann sie freigegeben werden. Die unabhängige Broker-Zählung und der Hintergrund-Roster bleiben verfügbar.
- **Recent Allies.** Der Schließpfad behält DataProvider und Zeilendaten. Beim nächsten Öffnen wird der Provider neu aufgebaut. Provider, Datenreferenzen der Zeilen und noch aktive Besitzer von Tooltip oder Menü gemeinsam lösen.
- **Companions und QTip.** Die beiden Ansichts-Companions enthalten geladenen Code, aufgebaute Frames und Pools. QTip räumt aktive Tooltip-Referenzen bereits auf und hält Zeilen und Zellen zur Wiederverwendung. Den Anteil der geladenen Companions vor dem ersten Aufbau separat erfassen. Änderungen an Pools oder Frame-Anzahl anhand belegter Kosten entscheiden.

**Nächster Vergleich.** Eine kombinierte Variante für Ansichtsfreigabe und Broker-Projektion gegen denselben Stand ohne Freigabe prüfen. Die Messpunkte halten den vollständig aufgebauten Roster, die Schließzustände von Freundesliste, Gilden-Tooltip und Recent Allies sowie den warmen Wiederaufruf auseinander. Im Export den nach GC belegten Speicher je Addon, Zeit bis zur vollständigen Darstellung, Roster-Generation und Scan-Zähler erfassen. Die Startbasis von 5,85 MiB wird weiterhin separat bewertet.

Die drei Freigaben sind gemeinsam in der Messvariante `bd7df5f7` umgesetzt. Die passende Referenz ohne Freigaben ist `92c5b8d1`. Der kurze Kombilauf erfasst zwei Aufrufe von Gilden-Broker, Freundesliste und Recent Allies. Die offene Freundesliste vor Recent Allies liefert den Kontrollpunkt für diese Ansicht. Jeder Schließpunkt wird nach 0,75 Sekunden und GC erfasst. Der Export enthält Zeit bis zum ersten Frame, Zeit bis zur vollständigen Ansicht, Roster-Version, Identität von veröffentlichtem Roster und Index, Scan-Zähler und Speicher je Addon. Die Messkopien messen ohne aktives Perfy-Tracing.

Das gepaarte Retail-Ergebnis für die drei Freigaben liegt bei 9,55 → 9,22 MiB nach dem letzten Schließen und GC (−334,62 KiB). Die Freundesliste erscheint beim Wiederöffnen nach 11,16 → 12,78 ms. Die zum Zeitpunkt des Messens publizierten 137 Einträge waren weiterhin verfügbar. Der saubere Paketstand ist in Retail installiert.

### Aktiver Roster · Battle.net-Kontodetails

Der ältere Lauf `74096656` hat bei 137 Roster-Einträgen 163 unterschiedliche Battle.net-Kontotabellen und 34 Listen erfasst. Nach Entfernen der Referenzen auf `gameAccountInfo`, `knownCharacterPrimary`, `gameAccounts` und `invitableAccounts` sank der im Hauptaddon nach GC belegte Speicher um 301,66 KiB. Der Eingriff entfernte auch benötigte Daten. Die Zahl beziffert den damals gemessenen Block. Der Roster war beim Start leer.

| Lebensdauer | Benötigte Daten |
| --- | --- |
| Veröffentlichter Roster | Freundesidentität, Notes und Tags, Online-/AFK-/DND-Status, fokussierter und bevorzugter Spielaccount, sichtbare Spielaccounts mit Spiel, Projekt, Charakter, Realm, Such-/Filterwerten und Einladungsstatus. Für aus Battle.net-Presence ermittelte Forever-Werte den Regelset- und Ortswert erhalten. `regionID`, `hasRealmInfo`, `realmID` und die getrennten Einladungsprüfungen im ersten Kandidaten weiter abdecken. |
| Außerhalb des UI-Aufrufs verarbeiten | KnownCharacters prüft die opt-in Beobachtung beim Scan auf beiden Seiten der indexbasierten Abfrage. Dafür werden projekt- und regionsgebundene Identität, Offline-Status und lesbare Charaktermetadaten aus dem gerade geholten Detaildatensatz verarbeitet und die benötigten Werte in die Historie übernommen. Den ursprünglichen Fokus für die bestehende Hover-Beobachtung aus einer stabilen Identität auflösen. |
| Tooltip und Menü | Vollständigen Spielaccount erst für den betroffenen Kontakt holen. `raceName` und das native Fokusmerkmal `hasFocus` sind Kandidaten für den Tooltip. Das Account-Auswahlmenü braucht Argumente für Charakterlabels, die zusätzlichen Informationen und eine aktuelle Zielprüfung. `canSummon` taucht im BFL-Rosterpfad nur im Rohdatenvergleich auf. |

**Kandidat.** Pro Spielaccount die für Zeilen, Suche, Filter, Bekanntheitsbeobachtung und Einladungsstatus nötigen Werte einmal übernehmen. Die Verweise für Fokus, bevorzugten Account und einladbare Accounts teilen diese Daten. Fokus und bevorzugter Account bleiben als unterschiedliche Rollen sichtbar. Der Scan verarbeitet die vollständigen Antworten wie bisher und veröffentlicht den kompakten Roster mit seinem Index atomar. Beim UI-Aufruf die existierenden Wege `FriendActions.ResolveGameAccount` und `GetLiveMenuInviteAccount` für ID/GUID-Prüfung nutzen. Indizes bei einem Batch am Ende erneut gegen den Kontakt prüfen. Bei unlesbaren oder veralteten Antworten zeigt die UI die verfügbaren Basisdaten. Für Einladungen gilt weiterhin die aktuelle Zielprüfung. Der Roster-Änderungsvergleich und Table-Snapshot vergleichen dieselben fachlich relevanten Werte wie der neue Datensatz.

**Vergleich.** Denselben Profilstand mit Modern und Table messen. Erster Scan und Wiederöffnen, Tooltip und Account-Menü einer Mehrfachverbindung, geschlossene GC-Probe je Variante und Anzahl dauerhaft referenzierter Kontotabellen. Funktional prüfen: bevorzugter Account, Wechsel des fokussierten Accounts, Offline/Mobile, Custom Filter, Broker und Auto-Assist, KnownCharacters mit aktivierter Beobachtung, eingeschränkte oder wechselnde Identitäten, Classic-Realmprüfung und Forever-Regelsets. Der erste Kandidat zielt auf belegten RAM nach Öffnen und Schließen. Start-RAM und Ladezeit laufen als Kontrolle mit.

Die Messkopie `cbae13da` speichert kompakte Spielaccounts. Der Scan behält seine bestehenden API-Abfragen und verarbeitet die vollständigen Antworten vor der Projektion. Das Feld `raceName` bleibt für die aktivierte KnownCharacters-Beobachtung in der kompakten Momentaufnahme. Tooltip und Menü fragen bei Bedarf den belegten Kontakt und Spielaccount ab. Die Referenz `c3c19b40` verwendet dieselben Messpunkte ohne die Projektion. Der Helfer erfasst nach zwei Öffnungsrunden RAM nach GC, die Anzahl vollständiger und kompakter Accounts, den Scan bis zum Ende der Sammlung und bis zur Veröffentlichung sowie die Zeit bis zur sichtbaren und aufgebauten Liste. Messung ohne aktiven Perfy-Trace.

Der Diagnoselauf `5e7e9cf4` zeigte einen freigegebenen und beim zweiten Öffnen wiederverwendeten Snapshot. Sieben `BN_FRIEND_INFO_CHANGED`-Ereignisse trafen bei geschlossenem Fenster ein und markierten ihn als veraltet. Der dritte Aufruf musste bei einem Snapshot-Alter von 7,63 Sekunden erneut scannen. Der Kandidat `8341b38b` prüft indexbasierte Ereignisse auch bei geschlossener Freundesliste. Bestätigte No-ops lassen den Snapshot gültig. Änderungen, fehlende oder unlesbare Daten und Ereignisse während eines Aufbaus behalten die konservative Aktualisierung. Der kurze Retail-Lauf erfasst die Event-Entscheidung und die tatsächlichen Scan-Starts bei zwei Wiederöffnungen.

Der Lauf `b85ab544` fand bei gleichen Battle.net-Zählern einmal 32 abweichende Zuordnungen am Freundesindex und einmal keine Abweichung in den geprüften Feldern. Der Kandidat `76dfc701` bündelt indexlose Meldungen und nachfolgende Events derselben Phase. Er prüft den publizierten Snapshot anhand der aktuellen Konten. Bei bestätigter Umsortierung veröffentlicht er nur die korrigierten Indizes. Roster-Objekte, Version und angezeigte Reihenfolge bleiben erhalten. Geänderte oder unlesbare Daten lösen den normalen Neuaufbau aus. Der Retail-Export zählt die Abgleiche mit unverändertem Snapshot, reine Indexkorrekturen, Rückfälle und tatsächliche Vollscans je Öffnungsrunde.

## Bestehende Funktionsverträge · Freundesliste

- **A2.** Inaktive Roster-Datensätze leeren und ihre Tabellen wiederverwenden. Der veröffentlichte Roster und sein Index bleiben nutzbar. Worker, aktiver DataProvider, Classic-Liste und Table-Snapshot behalten ihre Datensätze bis zur regulären Ablösung. Beim Vergleich den ersten Aufbau, Schließen mitten im Scan und nach Puffertausch, Wiederöffnen und unveränderte Table-Snapshots testen. Geeignete Listen haben 100, 101 sowie über 300 Battle.net-Freunde. Bei erreichter A2-Freigabe bleibt A1 ein Vergleichsprototyp. A3 erst untersuchen, wenn A2 das Speicherziel verfehlt und der gemessene Vorteil die zusätzliche Pflege rechtfertigt.
- **Öffnen.** Ersten und warmen Aufruf getrennt erfassen. API-Abfragen, Chunk-Resumes, Anzeigeliste, Textformatierung, Höhenberechnung, Sortierung und DataProvider vergleichen. C/D reichen Kontodaten direkt weiter, erzeugen die Einladungstabelle bei Bedarf und formatieren den Offline-Text einmal pro Aufruf. KnownCharacters erhält die Bedeutung von `lastSeen` sowie die BattleTag- und Session-Prüfungen bei indexbasierten Batches. Bei weiteren Eingriffen Indexwechsel, gesperrte Daten, geänderte Metadaten, Title Friends und Menüaktionen prüfen.
- **Wiederbesuch.** Das Ausbleiben des Scans im Trace und über die Zähler verifizieren. Bei ausstehenden Events, unvollständigen Daten, Reconnects oder unklarer Aktualität läuft der vollständige Pfad. Einen zusätzlichen Identitäts-, Text- oder Höhencache nur prüfen, wenn der Resttrace dort einen großen Anteil zeigt und der Gewinn den gehaltenen Speicher rechtfertigt. Ein inkrementeller Roster pro Freund bleibt ein eigenes Vorhaben.

## Bestehende Funktionsverträge · Ladegrenzen und Ansichten

Blizzard kündigt für WoW 12.2 höchstens 300 geladene Benutzer-Addons an. In PTR `12.2.0.71269` war der angekündigte Grund `LoadLimitExceeded` in den generierten API-Dokumenten noch nicht sichtbar. Die tatsächliche Zählung und Reihenfolge bei Login, Abhängigkeiten und späterem `LoadOnDemand` müssen am Client geprüft werden. Die getrennten TOC-Metadatenlimits liegen bei 16 KiB und 64 Variablen je Manifest. [PTR-Auswertung](codex://threads/01a23de2-a4d2-7222-aa2e-28cd07c9d676)

Ein interner Lua-/XML-Bestandteil teilt die Addon-Identität seines Manifests. Für weitere Etappen die installierten Paket-Identitäten und die geladenen Companions pro Szenario erfassen. Bestehende Ladegrenzen und den zentralen Loader verwenden. Einen eigenen Companion dort einsetzen, wo nachgewiesene Kosten und unterschiedliche Auslöser den zusätzlichen geladenen Slot rechtfertigen.

| Bereich | Abnahme |
|---|---|
| 1 · Settings und Changelog | Bestehenden Companion und zentralen `LoadOnDemandAddOn`-Einstieg behalten. Zahnrad, Slash und Direktlink, beide Settings-Runden, Profil-Import und Fensterposition prüfen. Tag-Editor, Icon-Picker und Raid-Hilfe auch vor Settings öffnen. |
| 2 · Freunde- und Gilden-Broker | Ein Companion für beide Module. Bei mindestens einem gespeicherten aktiven Broker lädt er vor der Modulinitialisierung. Die Vorschau verwendet die vorhandenen Beispielprofile und Renderer über denselben Companion, sobald die jeweilige Vorschau benötigt wird. Die Publikation der Live-Broker folgt weiterhin den Schaltern beim Reload. Vier Startkonfigurationen prüfen und beide Vorschauen mit deaktivierten Brokern öffnen. |
| Table und Recent Allies | Table muss bei gespeichertem Table-Stil vor dessen erster Darstellung bereit sein. Recent Allies behält Verfügbarkeit und Navigation. Start mit Modern, Legacy und Table, gespeicherte Ansichten, Stilwechsel und Erstaufruf prüfen. |
| Who, Quick Join, Gilde und Raid | Who-Anfragezuordnung, Quick-Join-Toasts, benötigte Gilden-Roster-Daten sowie Raid-Status und Auto-Assist müssen auch bei geschlossenen Ansichten funktionieren. Native Einstiege und Ereignisse vor dem ersten Öffnen, erste `/who`-Antwort auf Forever sowie Gruppenwechsel und geschützte Raid-Aktionen im Live-QA prüfen. |

Wenn das Limit im PTR aktiv ist, mit bereits laufendem Hauptaddon den Settings-Erstaufruf bei 299 und bei 300 geladenen Benutzer-Addons prüfen. Rückgaben von `C_AddOns.IsAddOnLoadable` und `C_AddOns.LoadAddOn` sowie das Verhalten beim Login erfassen. Bei bestätigter Blockade den tatsächlichen Fehlergrund vom zentralen Loader bis zum Settings-Einstieg weiterreichen und verständlich anzeigen. Danach entscheiden, ob Settings an der Grenze einen anderen Ladepfad brauchen.

## Messung je Etappe

| Messpunkt | CleanCopy | Perfy |
|---|---|---|
| Start | Fenster geschlossen. Speicher je BetterFriendlist-Addon und Summe nach dem gleichen automatischen Stabilitätstest erfassen. Die Wartezeit richtet sich nach dem Messszenario, im kurzen Lauf übernimmt der Helfer die Ruhephase. Geladene Companions erfassen. | Trace vor BetterFriendlist starten und nach dem ersten gerenderten Frame automatisch beenden. CPU und Allokationen der gesamten Addon-Familie ohne doppelte Zählung auswerten. |
| Erstaufruf | Vor Öffnen, höchster abgetasteter Wert beim Aufbau und nach dem Schließen erfassen. Zeit bis zum ersten dargestellten Inhalt und bei Chunking bis zur vollständigen Liste getrennt erfassen. | Eigener kurzer Trace für Companion-Load, API-Abfragen, Chunks, Frame-Aufbau und Render-Arbeit. |
| Wiederbesuch | Dieselben Klicks und Kategorien in derselben Reihenfolge. Speicher im gleichen Fensterzustand messen. | Separater Trace nach erster Runde. Bei Roster-Änderungen zusätzlich nach einem tatsächlichen Datenereignis aufnehmen. |
| Nach GC | Separater Diagnosevergleich für gehaltenen Speicher mit erzwungener GC, sofern der Client sie zulässt. | Allokationen desselben Öffnungszyklus getrennt auswerten. Perfy pausiert während des Traces den Lua-Garbage-Collector. |

Ein kurzer Zuordnungslauf pro Diagnose beantwortet zuerst die Frage, welcher Block weiter untersucht wird. Für eine Implementierungsfreigabe drei vergleichbare Clean-Läufe je Build plus kurze Perfy-Traces für die tatsächlich betroffenen Pfade. Zeit und RAM können im selben Reload gemessen werden, sofern die Zeitmarken vor der erzwungenen GC abgeschlossen sind. Für Perfy-Auswertungen CPU und Allokationen je Pfad berichten. Für den nach GC gehaltenen Speicher die Clean-Messpunkte verwenden. Alle vier Broker-Schalterkombinationen gehören zur Funktionsprüfung der Broker. Bei gleicher Client-Version, Charakter, Textsprache, Addon-Liste, Profil, Stil und Messfolge darf ein Referenzlauf wiederverwendet werden. Für Roster-Vergleiche nur anonyme Freundes-, Online- und Mehrfach-Account-Anzahlen sowie relevante Änderungsereignisse sichern.

Der Messhelfer steuert Zeiten, Zähler und Exporte. Der Maintainer führt `/reload` und die jeweils angezeigten Klicks aus. Einzelaktions-Traces enden spätestens nach 20 Sekunden. Nach „Fertig“ schreibt ein `/reload` den Export, den das Skript mit Build, Szenario, CPU-/Allokations-Stacks und gegebenenfalls Clean-Werten archiviert. Die instrumentierte Messkopie bleibt außerhalb des Worktrees und der Release-/QA-Pakete. Schließpunkte lösen anhand der tatsächlichen Sichtbarkeit der beteiligten Fenster aus. Escape, Tastenkürzel und Schließen-Button verwenden denselben Messpfad. Bei gekoppelten Fenstern wartet der Helfer automatisch, bis beide verborgen sind und ausstehende Arbeit beendet ist.

## Phase 5 · Freigabe und Gesamtvergleich

Der Gesamtvergleich mit 3.2.4 und die Retail-Performance-Abnahme liegen im Abschlussbericht vor. Für die Veröffentlichung folgt die Funktions- und Paketabnahme des integrierten Release-Kandidaten.

### Verlauf und damalige Prüfpunkte · 12. Dezember 2026

Stand am 12. Dezember 2026. Die Ansichtsfreigabe spart im gepaarten Retail-Lauf `013ace27` gegen `4a5b1cb4` **338 KiB** nach dem ersten Schließen und GC. Der Namenscache kostete im Diagnoselauf `eb3249af` **284 KiB**. Der Schließpfad gibt diesen Cache jetzt regulär frei. Die 7 KiB aus dem direkten Leeren der Sortierwerte und das Modell für kleinere Datensätze bleiben ein separater Befund.

1. **Schließpfad im endgültigen 3.3.0-Paket prüfen.** Derselbe kurze Retail-Ablauf mit Kaltstart, drei Öffnungen, Escape und kurzem Leerlauf. Je Schließpunkt Cachegröße, RAM nach GC, Roster und Index erfassen. Vor dem Wiederöffnen einmal den Freunde-Broker öffnen und seinen gespeicherten Filter prüfen. Den Broker-Aufruf als eigenen Messpunkt markieren, damit der Vergleich der Freundesliste nachvollziehbar bleibt.
2. **Gesamtvergleich bündeln.** Die aktuelle 3.3.0 gegen die veröffentlichte 3.2.4 auf demselben WoW-Build und Profil prüfen. Ladezeit, RAM beim Start und nach dem Schließen, Erstaufruf und Wiederöffnungszeit sowie zwei gleiche Settings-Runden erfassen. Eine vorhandene Referenz je Szenario nur bei übereinstimmenden Bedingungen wiederverwenden.
3. **Client- und Feature-Abnahme abschließen.** In Retail und Forever Friend Local Time sowie Gruppenfarben in Liste und Table prüfen. Der zugehörige Forever-Export zur Callback-Freigabe steht bei Stand dieses Eintrags noch aus. Die betroffenen nativen Übergänge auf den unterstützten Classic-Pfaden und die QA-Befehle im QA-Paket prüfen.


- **Startup** · Mindestens 256 KiB weniger Startspeicher oder 5 ms weniger BetterFriendlist-CPU-Zeit im Median. Mindestens zwei der drei Vergleichspaare zeigen denselben Vorteil. Die andere Kennzahl verschlechtert sich höchstens um ihre Toleranz.
- **A2** · Reproduzierbar weniger gehaltener Speicher nach dem Schließen. Auf einem großen Profil ähnlich dem von Xepheris sind mindestens 512 KiB im Median das Ziel. Allokationen und Zeit bis zur vollständigen Liste beim Wiederöffnen mitprüfen.
- **Öffnen und Wiederbesuch** · Höchstens 50 ms zusätzliche Wartezeit für häufige Ansichten und 100 ms für seltene Editoren. Die zweite gleiche Runde liegt beim Speicher höchstens 256 KiB über der ersten. Bei größerer Abweichung die dritte Runde zur Diagnose aufnehmen. Kleine Allokationsgewinne müssen wiederholbar über der zuvor gemessenen Streuung liegen.
- **Funktion und Paket** · PackageCheck, Warning-Delta und betroffene Smokes je Etappe. Bei gemeinsamen XML-, Lade- oder nativen Einstiegspfaden Retail, Forever und die betroffenen Classic-Pfade prüfen. `/bfl test`, `/bfl locale` und `/bfllvldiag` im QA-Build prüfen. Abschließend den vollständigen Ablauf gegen die kombinierte 3.2.1-Referenz wiederholen.
