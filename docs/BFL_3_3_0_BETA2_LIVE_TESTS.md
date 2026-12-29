# BetterFriendlist 3.3.0-beta2 · Kurzer Nachtest

## Spezialisierungen und Rollen auf Retail

Ein kurzer Durchlauf mit einem Battle.net-Freund reicht. Es muss niemand eingeladen oder angeschrieben werden.

- [ ] „Bekannte Charaktere“ in den Einstellungen aktivieren. Den Eintrag im BetterFriendlist-Freundesmenü öffnen. Es erscheint direkt das Charakterfenster. Den aktuellen Charakter bei Bedarf per Klick verknüpfen. Zwei Specs anhaken und eine mit dem Stern bevorzugen. Einen anderen Charakter zum Hauptcharakter machen. Die Auswahl bleibt im Fenster.
- [ ] Für einen manuell verknüpften Charakter die Klasse wählen, Specs setzen, einen Klassenwechsel abbrechen und dann bestätigen. Beim Abbrechen bleibt die Auswahl erhalten. Beim Bestätigen werden die bisherigen Specs entfernt.
- [ ] In den Einstellungen unter „Bekannte Charaktere“ die Farbe einer Spec ändern und zurücksetzen. Mit JiberishIcons einen Klassenstil auswählen. Klassen- und Spec-Symbole sowie Blizzard-Fallback ohne Paket prüfen.
- [ ] Im Tooltip und in den drei optionalen Tabellenspalten Charakter, Account und Rollen prüfen. Der Stern steht beim Charakter, die Account-Rollen sind eindeutig. Nach `/reload` bleiben Häkchen, Stern und Farben erhalten. Im Streamer-Modus verschwindet das Fenster. Beim Kampfstart darf es keine geschützte Aktion auslösen.
- [ ] Nur mit Testdaten einen Twink trennen. Andere Charaktere werden weiter beobachtet. „Charaktere dieses Kontakts vergessen“ erst nach Bestätigung ausführen und die Beobachtung gezielt wieder aufnehmen.

## Direkte Rollen auf Forever, Classic Era und Anniversary

- [ ] Bei einem verknüpften Charakter „Tank“ und „Heiler“ anhaken. Alle drei Rollen stehen direkt zur Auswahl. Es gibt keinen Stern für eine bevorzugte Spezialisierung und in den Einstellungen keine Spezialisierungsfarben. Nach `/reload` bleiben beide Rollen im Fenster und im Tooltip sichtbar.
- [ ] Auf Forever die Spalten „Charakterrollen“ und „Account-Rollen“ einblenden. Bei einem zweiten Charakter desselben Kontakts nur „Schaden“ setzen. Beim Charakterwechsel wechseln die Charakterrollen mit. Die Account-Spalte zeigt alle drei Rollen jeweils einmal.

## Vorheriger Nachtest auf Retail

Für die zwei Korrekturen am ersten Teststand war ein gemeinsamer Durchlauf vorgesehen. Falls die Einstellungen gerade angedockt sind, vorher einmal abdocken.

- [ ] **C2** · `/reload`, dann als Erstes `/bfl settings`. Nur die Einstellungen öffnen sich, ohne Warnung über `BetterFriendsFrame`. Beim anschließenden Andocken öffnet sich die Freundesliste und die Einstellungen sitzen daneben.
- [ ] **N6 · #165** · Freundesliste → Anzeigeoptionen → „Eigenen Charakter anzeigen“ ein- und wieder ausschalten. Die Zeile „Du“ oder „You“ erscheint und verschwindet oben in der Vorschau, auch bei angehefteter Hilfe. Im Vergleich darunter steht sie nur im Beispiel „Aktiviert“.

Bei einem Fehler helfen der betroffene Schritt und die erste Meldung.

## Stand nach dem ersten Retail-Durchlauf

Das Protokoll vom 26.12.2026 für Retail 12.1.7.71586 enthält drei bestandene Schritte (C3, Liste und Flüstern, S10), zwei Fehler (C2, N6) und drei entfallene D6-Szenarien. Die übrigen 52 Schritte wurden auf Retail nicht im Spiel ausgeführt. Die Testschritte bündeln teils mehrere der [58 Meldungen](BFL_3_3_0_BETA2_FINDINGS.md), teils prüfen sie dieselbe Meldung unter verschiedenen Bedingungen.

**Für die übrigen Fälle** gibt es lokale Tests, Quellprüfungen und Simulatorergebnisse mit unterschiedlicher Abdeckung. Im Spiel weiterhin offen bleiben insbesondere serverseitige Reaktionen, geschützte Aktionen im Kampf, seltene Kontokonstellationen und die erste Freundesmeldung auf einer leeren Liste. Diese Fälle nur bei passender Gelegenheit beobachten. Ein fehlender Testfall zählt weder als Fehler noch als bestandener Live-Test.

<details>
<summary>Vollständiger Prüfkatalog für gezielte Fehlersuche und spätere Tests</summary>

Die folgenden Szenarien dokumentieren die ursprünglichen Prüfschritte. Ihr Status beschreibt den Ausgangspunkt vor dem ersten Protokoll. Sie sind keine Aufgabenliste für diesen Nachtest.

## 1. Kurztest je Client

WoW vollständig starten. Im Addon-Menü die Version **3.3.0-beta2** und die zugehörigen Module prüfen. Die Buildnummern unten stammen vom Installationszeitpunkt. Nach einem Update den tatsächlichen Build festhalten.

| Client | Build | Start und Einstellungen | Liste und Flüstern | Nach /reload |
| --- | --- | --- | --- | --- |
| Retail | 12.1.7.71586 | offen | offen | offen |
| Forever | 1.60.1.71619 | offen | offen | offen |
| Classic | 5.5.4.71089 | offen | offen | offen |
| Classic Era | 1.15.9.71313 | offen | offen | offen |
| Anniversary | 2.5.6.71321 | offen | offen | offen |
| PTR | 12.1.7.71238 | offen | offen | offen |
| XPTR | 12.2.0.71601 | offen | offen | offen |
| Beta | 12.0.1.66220 | offen | offen | offen |
| Classic PTR | Programmdatei fehlt | blockiert | blockiert | blockiert |
| Classic Beta | Programmdatei fehlt | blockiert | blockiert | blockiert |

**Vor dem ersten Login mit einem alten Notizbestand** lies Abschnitt 2. Die Migration läuft bereits beim Laden. Bei unbekannten Notizen, unerwarteten Zuordnungen oder Lua-Fehlern den ersten Fehler sichern und weitere Schreibtests auslassen.

- [ ] **C3 · Erster Aufruf.** Eigene Figur für diesen Durchgang ausgeblendet lassen. Nach frischem Login `/bfl`, dann `/bfl settings` → Freundesliste → Anzeigeoptionen. Klassenfarben und Fraktionssymbole einzeln umschalten. Seite wechseln und wieder öffnen. Beide Texte bleiben lesbar und genau einmal sichtbar, beide Häkchen reagieren. Kein „Font not set“. Mit Standardtheme und dem sonst verwendeten Skin vergleichen.
- [ ] **N6 · #165.** Erst jetzt rechts die Vorschau öffnen, die eigene Figur einblenden und mehrfach umschalten. Die Vorschau baut sich fehlerfrei auf. Normale Freunde bleiben anklickbar.
- [ ] **Liste und Flüstern.** Einen vorhandenen Onlinekontakt suchen, Filter zurücksetzen, eine Gruppe auf- und zuklappen. Das native Spielermenü bei Charakter- und Battle.net-Links öffnen. Flüstern wählen und nur das Ziel im Eingabefeld prüfen. Mit Escape schließen. Bei Gelegenheit im Kampf wiederholen und auf blockierte Aktionen achten.
- [ ] **C2 · Direktaufruf.** Nach `/reload` als Erstes `/bfl settings` eingeben, ohne die Freundesliste zu öffnen. Angedockt und abgedockt jeweils mit eigenem Reload prüfen. Das Fenster öffnet sich vollständig und lässt sich schließen.
- [ ] **S10 · #164.** Nochmals `/reload`, dann `/bfl` auf Freunde lassen. Vor dem ersten Besuch des Schlachtzug-Tabs über `/bfl settings` → Wer, Gilde und Schlachtzug → Schlachtzug-Kürzel „Main Tank“ umschalten. Die Bereitschaftscheck-Vorschau dabei nicht berühren. Einstellung bleibt nach erneutem Öffnen erhalten. Ausgangswert wiederherstellen.

## 2. Private Notizen und erster neuer Freund

**D6 läuft automatisch.** Eine bisher nur unter einer Zahl gespeicherte private Notiz wandert ins lokale Archiv. Eine manuelle Zuordnung entfällt. Bekannte Notizen unter BattleTag und Charaktername bleiben aktiv. Eine leere Archivliste ist normal, wenn keine alten Zahlenschlüssel mit Notiz vorhanden waren.

- [ ] **D6 · Erster Start und Wiederholung.** Auf einem isolierten Altbestand mit bekannten Testnotizen nach dem Login die Anzahl aktiver und archivierter Notizen in der Vorschau einer eigenen Vollsicherung prüfen. Vorschau abbrechen. Nach `/reload` und nach einem Neustart jeweils eine frische Sicherung vergleichen. Nur die rein numerischen Altnotizen sind archiviert, keine wurde doppelt übernommen oder einer anderen Person angezeigt. Es erscheint kein Dialog zur Zuordnung.
- [ ] **D6 · Forever.** In einem isolierten Testbestand bei einem bereits verknüpften Title Friend ohne BattleTag eine private Testnotiz öffnen, nach Neustart erneut aufrufen. Bei eindeutigem Marker bleibt sie verfügbar. Bei bereits fehlendem oder mehrdeutigem Marker wird keine Zuordnung über die Nummer angeboten. Keine Blizzard-Notiz verändern.
- [ ] **D6 · Importgrenzen.** Nur mit Wegwerfprofilen aus Abschnitt 6 testen. Abbrechen, ein Gruppenimport und ein Profil ohne Archiv erhalten das lokale Archiv. Ein bestätigter Vollimport mit eigenem Archiv übernimmt dessen Bestand. Ein vor dem Profilwechsel geöffneter Editor darf danach keine Notiz mehr ändern.

Optional zeigt dieser lokale Befehl nur die Datenversion und die Anzahl der Archiveinträge. Nach der Migration ist die Version `2`.

```lua
/run local m=BetterFriendlistDB.contactMemory print(m.version,#(m.archivedNotes or {}))
```

- [ ] **F9 · Bestehende Liste.** „Kürzlich hinzugefügt“ aktivieren. Nach Login und `/reload` darf der vorhandene Bestand kein neues gemeinsames Datum erhalten. Spätes Nachladen und Global Sync dürfen ihn ebenfalls nicht gesammelt als neu markieren.
- [ ] **F9 · Bereits leere Charakterliste.** Nur beim nächsten ohnehin geplanten ersten direkten WoW-Freund prüfen. Gruppe vorher aktivieren. Client, Sprache und zeitlichen Abstand zwischen lokalisierter Erfolgsmeldung und sichtbarem Eintrag festhalten. Stimmen beide innerhalb von fünf Sekunden eindeutig überein, erscheint genau dieser Charakter einmal als neu. Nach `/reload` bleibt das Datum gleich. Möglichst auf Mainline und Classic vergleichen.
- [ ] **F9 · Schutzfall.** Fehlt die lesbare Bestätigung, ist sie verspätet oder ist der Name mehrdeutig, bleibt der erste Listenbestand ohne neue Markierung. Das ist beabsichtigt. Battle.net- und Title-Friend-Zugänge zählen für diesen Test nicht. Keine Kontakte zum Herstellen einer leeren Liste entfernen.

## 3. Einstellungen und Vorschau

Im selben geöffneten Fenster prüfen. Den ursprünglichen Wert anschließend wiederherstellen.

- [ ] **P1 · #166.** Flüstern aus der Freundesliste deaktivieren, `/reload`, dann unter Verhalten wieder einschalten. „Whisper Click“ ist sofort bedienbar.
- [ ] **P2 · #167.** Eigenes Namensformat mit `%name%` speichern. Seite erneut öffnen, `%character%` mit Enter bestätigen. Dann `%zone%` eingeben und Escape drücken. Es bleibt `%character%`.
- [ ] **P3 · #168.** Benutzerdefinierte Freunde-Info in Modern wählen. Auf Table wechseln, Anzeigeoptionen besuchen und auf Modern zurückstellen. Vorlage und Eingabefeld lassen sich sofort wieder ändern.
- [ ] **P4 · #169.** In den Einstellungen nach `ElvUI` suchen. Kein Treffer führt zur entfernten Checkbox „Enable ElvUI Skin“. Die reguläre Theme-Auswahl bleibt erreichbar.
- [ ] **P5.** Dynamische Tag-Gruppen aus- und einschalten. „Kontakte in Tag-Gruppen“ lässt sich direkt ändern.
- [ ] **P6.** Bei aktiven Tag-Gruppen die globale Beschränkung auf die höchste Gruppe einschalten und die Tag-Optionen aufrufen. Beschränkung wieder ausschalten. Die höchste passende Tag-Gruppe lässt sich nun separat wählen.
- [ ] **P7.** Bei noch sichtbarem NEW-Hinweis am Interface-Stil den einfachen Modus ohne Größenänderung umschalten. Hinweis und Dropdown-Pfeil überdecken sich auch im schmalen Fenster nicht.
- [ ] **C5 · Nur ältere Mainline-Builds.** Wenn Modern wegen fehlender `C_SocialUI.IsSystemEnabled`-API deaktiviert ist, im dunklen Theme den Eintrag überfahren. Der lokalisierte Hinweis erscheint fehlerfrei. Bei verfügbarem Modern als nicht anwendbar vermerken.

## 4. Freundesliste, Gruppen und Filter

Für benutzerdefinierte Filter und Sortierung die entsprechenden Beta-Funktionen einschalten. Vor jedem Vergleich andere Filter und Suchbegriffe leeren.

- [ ] **N5 · Classic zuerst.** Lange Gruppe aufklappen, Fensterhöhe beibehalten. Normal und kompakt jeweils per Mausrad und Scrollbalken bis zum Ende scrollen. Mit großer Schrift und sichtbaren Tags wiederholen. Der letzte Kontakt ist vollständig erreichbar, darunter entsteht keine leere Seite.
- [ ] **N1.** In Modern ohne Kompaktmodus `%name% %level% %zone%` als Name und `%zone% %level%` als Info einstellen. Bei natürlichem Gebiets- oder Stufenwechsel aktualisieren sich beide Zeilen. Farboptionen wirken ohne erneutes Öffnen.
- [ ] **N2.** „Mobil als AFK anzeigen“ bei deaktiviertem „Mobil als offline“ umschalten. In Liste und Table erhält nur die mobile App den zusätzlichen AFK-Status. Die Desktop-App ohne echten AFK-Status bleibt unverändert.
- [ ] **N3.** `%name% (%level%)` und `%level%, %zone%` verwenden. „Maximalstufe ausblenden“ wirkt in Liste und Broker. Niedrigere Stufen bleiben sichtbar.
- [ ] **N4.** Direkten WoW-Freund und Battle.net-Spieler mit `%character% · %realm%` sowie `%character% - %level%` vergleichen. Der Charaktername erscheint und kein Realm wird verdoppelt.
- [ ] **F5.** Akkordeon aus. In Modern zwei Kontakte per Strg auswählen, eine andere Gruppe einklappen. Auswahl und Ausgangspunkt für die nächste Bereichsauswahl bleiben bestehen.
- [ ] **F6.** Normale, dynamische Tag- und Smart-Gruppen in wechselnder Reihenfolge öffnen. Mit Akkordeon schließt jeweils die vorherige Gruppe, ohne Akkordeon bleiben mehrere offen.
- [ ] **F7.** Ausschließlich eine neue, leere Testgruppe einfärben, einklappen, löschen und gleichnamig neu anlegen. Nach `/reload` gelten die Standardwerte. Reihenfolge und Aussehen der Nachbargruppen bleiben erhalten.
- [ ] **F2, F4, F10.** „Name“ und „Anzeigename“ sind unterscheidbar. Bei zwei gleich online stehenden Battle.net-Freunden kehrt die Sortierrichtung „Favorit“ die Reihenfolge um. Danach mit Status → Name zwei Nichtfavoriten vergleichen. Ein direkter WoW-Freund und ein Battle.net-Kontakt mit gleichem Status folgen der Namenssortierung.
- [ ] **F1.** Bei verfügbarer Gildeninformation „Gilde enthält“ mit eindeutigem Teilnamen als Schnellfilter und Smart-Gruppe prüfen. Beide finden denselben Kontakt. Fehlende Gildendaten getrennt vermerken.
- [ ] **F3.** Bei einem Kontakt mit Blizzard- und eigenem Tag beide Quellen einzeln und zusammen auswählen. Positive Regeln erkennen beide Quellen, negative schließen die jeweilige Quelle aus. Mit einem Kontakt mit nur einer Quelle vergleichen.
- [ ] **F8.** Bei sieben Tagen Gruppendauer und aktiven Beta-Filtern einen vor 8–13 Tagen erfassten Freund prüfen. Er fehlt in der Gruppe, bleibt aber nach erneutem Öffnen im 14-Tage-Filter sichtbar. Dafür keine Systemzeit ändern.
- [ ] **F11.** Ohne Identitätsmaskierung ein unkritisches Wort suchen, das nur in der WoW-Notiz eines direkten Freundes steht. Freitext und „Notiz enthält“ finden ihn.
- [ ] **F12.** „Client ist WoW“ als einzige Bedingung verwenden. Derselbe direkte Charakterfreund erscheint in Liste, Smart-Gruppe und erweitertem Broker-Tooltip.

## 5. Broker, Gilde und weitere Ansichten

Ein vorhandenes Broker-Anzeigeaddon verwenden. Falls beim Aktivieren ein Neuladen verlangt wird, zuerst `/reload` ausführen.

- [ ] **I1.** Liste und Freunde-Broker gleich filtern, Gruppen öffnen. Onlinezähler, erweiterten und einfachen Tooltip mit „Nur Battle.net“, „Nur Retail“ und „WoW online“ vergleichen. Forever zählt nicht als Retail. Bei Mobilfokus und zweitem WoW-Login wird die Spielsitzung berücksichtigt. Der normale Zähler zählt sichtbare Onlinekontakte.
- [ ] **I2.** Bei beiden Brokern Schriftgröße 12 und 24 mit und ohne Hinweise vergleichen. Am Bildschirmrand bleiben Zähler, Filter und Klickhinweise lesbar und getrennt.
- [ ] **I3.** Linksklick auf Einstellungen legen und wieder zurückstellen. Vorschau, einfacher und erweiterter Tooltip nennen die tatsächliche Aktion. Beim Freunde-Broker auch die Blizzard-Liste prüfen.
- [ ] **I4.** Außerhalb des Kampfes im Gildenbroker ein Online-Mitglied ohne persönlichen Freundeseintrag anklicken. Das native Flüsterfeld hat das richtige Ziel. Mit Escape schließen, ohne zu senden.
- [ ] **I5.** Bei vorhandenen Online-Mitgliedern alle Rang- oder Klassengruppen zuklappen. Die Trefferzahl bleibt erhalten, keine falsche Leermeldung. Eine Gruppe wieder öffnen.
- [ ] **I6.** Gildenspalten merken und alle lesbaren Spalten abwählen. Auch ohne Spitznamen bleibt der Name sichtbar. Auswahl zurückstellen.
- [ ] **I7.** Berufe im Gildenbroker aktivieren und mit der Gildenansicht vergleichen. Lesbare Berufe erscheinen nach erneutem Öffnen, geschützte Werte bleiben leer.
- [ ] **I8.** Mit einem bereits gildenlosen Charakter die Symbolanzeige aus- und einschalten. Das Broker-Symbol reagiert unmittelbar.
- [ ] **S4.** In der deutschen Wer-Suche `r-"Mensch"` wählen und den Klassenfilter öffnen. Er bietet die passenden Klassen an. Nach Entfernen des Volkes ist die Auswahl wieder offen. Keine Anfrage absenden.
- [ ] **S5 · Anniversary oder vergleichbarer TBC-/Wrath-Client.** Ohne Klassenfilter die Völker der jeweiligen Fraktion prüfen. Draenei bzw. Blutelfen sind vorhanden, Worgen und Pandaren fehlen.
- [ ] **S6.** In der deutschen Gildenansicht das Werkzeugsymbol eines bekannten Berufs überfahren. Der Rezept-Hinweis erscheint auf Deutsch.
- [ ] **S7.** In Modern oder Table einen deutlich anderen Theme-Akzent wählen. Die Gruppenüberschriften unter „Letzte Verbündete“ übernehmen ihn beim erneuten Öffnen.
- [ ] **S8.** Vorhandene Schnellbeitritts-Karten für einen regulären Raid-Finder-Flügel und einen Dungeon vergleichen. Das passende Symbol erscheint unabhängig von der Sprache. Kein Beitritt nötig.
- [ ] **C1.** Nur die Leseprüfung `/bfl trace bflkeinertest999` mit einem erfundenen Suchwert ausführen. Ohne Maskierung erfolgt eine Antwort ohne Lua-Fehler, mit Streamermodus bleibt die Diagnose gesperrt. Keine Bereinigung ausführen.

## 6. Nur mit isolierten Testdaten

**Eine lokale Sicherung kann Änderungen bei Blizzard nicht rückgängig machen.** Bei echten Kontakten keine Notizen schreiben oder löschen und keine Importe bestätigen. Ohne geeigneten Testbestand diese Fälle offenlassen.

- [ ] **D4.** Private Notizen deaktivieren. Vor und nach dem Überfahren eines bisher unbekannten Testkontakts in Freunde- und Ignorierliste die Anzahl lokal vergleichen. Der Befehl `/run local n=0 for _ in pairs(BetterFriendlistDB.contactMemory.contacts or {}) do n=n+1 end print(n)` zeigt nur die Anzahl. Kein neuer Eintrag und keine Aktualisierung vorhandener Daten durch den Tooltip.
- [ ] **D5.** Private Testnotiz mit 90-mal `猫` speichern und den Tooltip einblenden. Die gekürzte Vorschau endet mit vollständigen Zeichen, der Editor enthält den ganzen Text.
- [ ] **D7, D8.** Ein Test-Tag mit 32 Mehrbyte-Zeichen speichern und erneut öffnen. Der Name bleibt intakt. Im einfachen Broker-Modus mit reinem Zähler meldet der Editor einzelne Tags nicht als sichtbar. Mit erweiterter Anzeige vergleichen.
- [ ] **D1.** Mit altem benutzerdefiniertem Namensformat den Standard wählen und zweimal neu laden. Das alte Format kehrt nicht zurück. Auch nach Import des alten Testprofils und erneuter Standardauswahl prüfen.
- [ ] **D10.** Zwei Testprofile mit unterschiedlichen Spitznamen für dieselbe Person und gleicher Namensvorlage verwenden. Beim Import und beim Rückgängigmachen stimmt bereits die erste sichtbare Zeile.
- [ ] **D12.** Bei angedockten Einstellungen zwei Testgruppen auffällig sortieren. Unter Export/Import die FriendGroups-Migration öffnen. Einmal per Abbrechen, einmal per Escape verlassen. Reihenfolge unverändert, keine Migration gestartet.
- [ ] **D3 · Forever.** Im Notizassistenten eine Sicherung mit regulären Kontakten und einem verwalteten Title Friend anlegen, ohne Bereinigung. Der verwaltete Eintrag zählt nicht zum Soll. Bei vollständigen übrigen Daten wird voller Erfolg gemeldet.
- [ ] **D2 · Serveränderung möglich.** Nur mit entbehrlichen Testkontakten und ausgeschalteter Notizsynchronisierung sieben Änderungen vorbereiten. Nach Bestätigung die letzte Eingabe während der Verarbeitung prüfen. Sie ist gesperrt, nur bestätigte Texte erreichen die bestätigten Ziele.
- [ ] **D9 · Entfernung möglich.** Nur mit entbehrlichem Testkontakt und bereits aktivem Global Sync auf einer klassischen Charakterliste. Die Seite über eine normale Aktualisierung hinweg offen lassen, mindestens drei Sekunden warten und das X der Testzeile prüfen. Jede Rückfrage abbrechen. Die Aktion muss zur unveränderten Identität gehören. Bei Zielwechsel darf keine fremde Zeile betroffen sein.

## 7. Nur im abgesprochenen Testschlachtzug

Als Leiter oder berechtigter Assistent die Ausgangsgruppen, Rollen und Tastenbelegungen festhalten. Pro Durchlauf nur eine Funktion prüfen. Danach den Ausgangszustand wiederherstellen. Keine Aktionen in einer laufenden Spielgruppe erzwingen.

- [ ] **S9 · Echte Klicks.** Außerhalb des Kampfes den Schlachtzug öffnen. Main Tank auf Umschalt+Strg+Maustaste 4 legen, an einer gültigen Zeile mit Umschalt+Maustaste 4 vergleichen. Nur die vollständige Kombination setzt die vorgesehene Rolle. Mit Main Assist wiederholen. Auf geschützte oder blockierte Aktionen achten.
- [ ] **S3 · Aufteilung.** Zwölf Personen in Gruppen 1–3, Gruppen 4–6 geschützt. „Hälften aufteilen“ und „Ungerade/Gerade“ müssen jeweils vor der ersten Bewegung mit Platzhinweis abbrechen. Gruppe 4 freigeben, beide Varianten aus der Ausgangslage wiederholen. Ergebnis jeweils 6/6, alle zwölf genau einmal.
- [ ] **S1 · Kampfunterbrechung.** Zuerst eine Sortierung ohne Kampf abschließen. Beim zweiten Durchgang eine Unterbrechung während noch ausstehender Bewegungen beobachten. Im Kampf pausiert die Sortierung. Bei identischer Besetzung kann sie danach fortsetzen, niemand bleibt in der temporären Gruppe 8 zurück. Bei geänderter Besetzung muss der alte Plan stoppen.
- [ ] **S2 · Verzögerte Serverantwort.** Nur falls eine Gruppenaktualisierung tatsächlich ausbleibt oder verspätet eintrifft. Die Sortierung läuft kontrolliert weiter oder meldet beim Zeitlimit den Abbruch. Kein Lua-Fehler, kein Hängenbleiben. Ohne Verzögerung bleibt dieser Fall offen.

## Ergebnis festhalten

Pro Abweichung oder blockiertem Sonderfall eine Zeile ergänzen. Für C2 und C3 ist der **erste vollständige Fehler samt Stack** besonders wichtig. Namen, BattleTags, Notiztexte und Profilinhalte vor dem Teilen entfernen.

| ID | Client und Build | Sprache, Ansicht, Theme und weitere Addons | Erster Aufruf oder Wiederholung | Erwartet und beobachtet | Status oder fehlende Voraussetzung |
| --- | --- | --- | --- | --- | --- |
| | | | | | |

</details>
