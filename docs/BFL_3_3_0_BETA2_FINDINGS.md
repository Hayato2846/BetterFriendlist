# BetterFriendlist 3.3.0-beta2 – Prüfung der Beta-1-Meldungen

Ausgangspunkt ist `v3.3.0-beta1` (`db3439f`). Die sechs offenen GitHub-Issues #164 bis #169 entsprechen den ersten sechs Einträgen in `BetterFriendlist-3.3.0-beta1-Findings.md`. Zum Prüfzeitpunkt enthielten sie keine weiteren Kommentare. Es gibt damit **58 unterschiedliche Meldungen**. Für 56 ließ sich ein konkreter Fehler im Code, mit Testdaten oder im Simulator bestätigen und korrigieren. Für C3 wurde vorsorglich der fragliche Schreibzugriff entfernt. D6 erhielt eine automatische Migration und einen Schutz vor falschen Zuordnungen. Damit sind alle 58 Meldungen bearbeitet. Die ursprünglichen IDs sind beibehalten, auch bei Lücken in der Nummerierung.

Diese Auswertung bezieht sich auf den lokalen Entwicklungsstand. Die Tests haben weder einen WoW-Client bedient noch Kontakte, Notizen oder Gruppenzuordnungen eines echten Accounts geändert. Kein GitHub-Issue wurde bearbeitet.

## Nachtrag zum Retail-Protokoll vom 26.12.2026

Auf Retail 12.1.7.71586 bestanden C3, Liste und Flüstern sowie S10. Die drei D6-Szenarien entfielen im Testbestand. N6 und C2 wurden im ersten Durchlauf beanstandet. Die ursprüngliche Meldung zum Klickskript in N6 trat dabei nicht erneut auf. Der [kurze Nachtest](BFL_3_3_0_BETA2_LIVE_TESTS.md) beschränkt sich auf diese beiden nachgebesserten Stellen. Für die anderen 52 Schritte liegt aus diesem Durchlauf kein Live-Ergebnis vor.

- **C2** · Die XML-Datei des Einstellungsfensters setzte beim Laden bereits `BetterFriendsFrame` voraus. Sie startet jetzt verborgen unter `UIParent`. Die vorhandene Fenstersteuerung wählt den tatsächlichen Elternrahmen vor dem Anzeigen. Ein abgedockter Direktaufruf öffnet nur die Einstellungen. Erst beim Andocken wird die Freundesliste bei Bedarf geöffnet. Ist das Öffnen blockiert, bleibt die Einstellung abgedockt. Die Prüfung umfasst den XML-Elternrahmen, das Andocken ohne vorhandenes Hauptfenster, den blockierten Fall, das Wiederöffnen und die Position. Die Warnungsfreiheit im echten Client steht noch aus.
- **N6** · Die Hilfe erzwang die eigene Beispielzeile unabhängig vom gespeicherten Schalter. In der Vorschau entscheidet jetzt der Schalter. Der Vergleich in der Hilfe zeigt dieselbe Beispielperson in beiden Zuständen und die eigene Zeile zusätzlich nur unter „Aktiviert“. Der Simulator prüfte die Folge aus → ein → aus mit angehefteter Hilfe. Der bestehende Aktualisierungstimer und die Wiederverwendung der Zeilen bleiben erhalten. Nur die aktive Vergleichsansicht benötigt die zusätzliche Zeile.
- **P1, P2, P3, P5 und P6** · Eine zusätzliche Simulatorsequenz mit englischer Oberfläche prüfte das Entsperren von Whisper Click, Enter und Escape, die Felder beim Wechsel Table → Modern sowie den Filter und die Priorität dynamischer Tag-Gruppen. Alle fünf Zustandswechsel bestanden. Der Durchlauf testete die Bedienelemente und gespeicherten Werte, keine echten Nachrichten.
- **S6, I5 und I6** · Zusätzliche Lua-Prüfungen führen den deutschen Rezept-Tooltip aus, unterscheiden eingeklappte von leeren Gildengruppen und prüfen die Ersatzspalte bei fehlendem Zugriff auf Offiziersnotizen.

Die erweiterte Suite `BFL-Beta2RegressionSmoke.lua` umfasst 39 Fälle. Die Simulatorbilder liegen unter `diagnostics/bfl-beta2-retail-feedback-20261226-190325`. In beiden Breiten verschwand die eigene Zeile bei deaktivierter Option. Die Einstellungen blieben an derselben Position. Rechts im schmalen Fenster ist der untere Vergleich über die vorhandene Bildlaufleiste erreichbar. Bei der separaten Andockprüfung blieben Position, Sichtbarkeit und Rückkehr zur Freundesliste erhalten.

| Vorschau mit angehefteter Hilfe | Maße | SHA-256 vorher | SHA-256 nachher |
| --- | --- | --- | --- |
| Englisch | 1078 × 800 | `E78C828427F945B31B2AA3DE53D366C54E834B374675BD709287C5F28B254981` | `A624EFDF55BB4FA73A36543EE5CD83015C5272040C8097C67D0D05EE6CD112C8` |
| Deutsch | 760 × 620 | `4BC986020B7A65F274EE0C01D3AAFE451A698A7D19D324DB917BAF5656A1E17F` | `35E6AEACDEF3834591C881386CD6CA57DA672B06BFA5CA7B6E575462B55DACF3` |

## GitHub und Einstellungen

| ID | Ursache und Korrektur | Nachweis oder gezielter Test |
| --- | --- | --- |
| S10 [#164](https://github.com/Hayato2846/BetterFriendlist/issues/164) | Drei Aktualisierungen in `SettingsTabs` setzen die noch ungeladene Raid-Ansicht voraus. Sie laufen nur, wenn der jeweilige Callback existiert. | Nach Login vor dem ersten Öffnen von Raid die Zuweisung für Main Tank ändern. Anschließend die gespeicherte Zuweisung kontrollieren. |
| N6 [#165](https://github.com/Hayato2846/BetterFriendlist/issues/165) | Die Vorschau der eigenen Figur ist ein Frame ohne Button-Klickskripte. `FriendsListPresentation` überspringt dort die Click- und DoubleClick-Bindung. | Eigene Figur einblenden und Vorschau mehrfach neu aufbauen. Normale Freunde behalten ihre Aktionen. |
| P1 [#166](https://github.com/Hayato2846/BetterFriendlist/issues/166) | Wiederverwendete Steuerelemente behielten den deaktivierten Zustand. `ControlReuse` setzt Status und Deckkraft vor der neuen Bindung zurück. | Whisper from Friend List einschalten und Whisper Click direkt ändern. |
| P2 [#167](https://github.com/Hayato2846/BetterFriendlist/issues/167) | Enter und Fokusverlust konnten getrennt speichern. Der Fokusverlust speichert jetzt einmal. Escape verwendet den zuletzt übernommenen, ggf. normalisierten Wert. | A mit Enter übernehmen, B eingeben, Escape drücken. Test prüft A und die Anzahl der Speicheraufrufe. |
| P3 [#168](https://github.com/Hayato2846/BetterFriendlist/issues/168) | Die Eingabe- und Dropdown-Sperren aus Table überlebten den Wechsel. Die neue Bindung setzt sie passend zur aktiven Ansicht. | Von Table nach Modern wechseln und Friend Info Formatting bearbeiten. |
| P4 [#169](https://github.com/Hayato2846/BetterFriendlist/issues/169) | Suchkatalog und Einstellungsvergleich verwiesen auf die entfallene ElvUI-Checkbox. Beide Verweise wurden entfernt. Die Theme-Auswahl bleibt bestehen. | `BFL-LegacySettingsReviewSmoke.lua` prüft Suchziele und Vergleichsschlüssel. |
| P5 | Die Option für Kontakte in dynamischen Tag-Gruppen blieb gesperrt. Der gemeinsame Reset umfasst das innere Bedienelement. | Dynamische Gruppen im geöffneten Panel aktivieren und die Kontaktoption ändern. |
| P6 | Das Entfernen der globalen Einschränkung entsperrte die Tag-Option nicht. Auch wiederverwendete Checkboxen werden neu aktiviert, bevor aktuelle Abhängigkeiten greifen. | „Nur höchste Gruppe“ deaktivieren und die eigenständige Tag-Option prüfen. |
| P7 | Ein neu gebundenes Größen-Skript verlor die reservierte NEW-Spalte. `SettingsNewFlags` vergleicht den tatsächlichen Handler und bindet ihn nach Bedarf neu. | Größenänderung und erneuter Aufbau im Badge-Test. Live Simple Mode ohne Fensteränderung umschalten und Pfeil neben Interface Style prüfen. |
| C2 | Beim ersten Öffnen konnte der angedockte Elternrahmen fehlen. `Settings:ShowLegacy` lädt ihn rechtzeitig, `FrameSettings` hat einen sicheren Ersatz. | Der nil-Zugriff ist belegt. Der spätere Retail-Befund betraf zusätzlich die XML-Ladereihenfolge im abgedockten Zustand, siehe Nachtrag. Nach `/reload` direkt `/bfl settings` testen, einmal angedockt und einmal abgedockt. |
| C3 | Vorsorglicher Schutz bei Doppelcheckboxen. BetterFriendlist blendet das vorhandene native Textfeld aus und beschriftet die Zeile selbst. Beide Checkboxen lassen alle weiteren Textregionen unberührt. Ein echter „Font not set“-Fehler ist weiterhin unbestätigt. | Beide Vorlagen beim ersten Aufbau und nach Wiederverwendung mit simulierten Widgets geprüft. Live nach Login die Anzeigeoptionen bei ausgeblendeter eigener Figur öffnen und erneut aufrufen. Beschriftung, Klicks und angepasste Skins prüfen. Bei Fehlern den ersten vollständigen Stack mit Client, Build, Sprache und Theme sichern. |
| C5 | Der Hinweis bei fehlender Modern-API las ein globales `L`. `FriendsUI` nutzt die eigene Lokalisierung. | Quellprüfung des Zweigs für ältere Mainline-APIs. Die geprüften aktuellen Mainline-Builds stellen die API bereit. |

## Daten, Notizen und Profile

| ID | Ursache und Korrektur | Nachweis oder Grenze |
| --- | --- | --- |
| D1 | Der alte Namensschlüssel wurde bei jedem Laden erneut ausgewertet. Alte Schalter und Formate migrieren einmal vor den Standardwerten. Auch der Profilimport entfernt den Altwert. | Altprofil, Standardauswahl, erneutes Laden, beschädigte Felder und Import geprüft. |
| D2 | Die Warteschlange las nach der Bestätigung veränderliche Zeilen. Sie übernimmt bestätigte Ziele, Originale und neuen Text. Währenddessen sind die Eingaben gesperrt. | Der Notiztest verändert die noch wartende Zeile und prüft das simulierte Schreibziel. |
| D3 | Verwaltete Title Friends zählten im Nenner der Sicherung mit. Die Zielzahl schließt sie aus. | Der Test trennt übersprungene verwaltete Einträge von tatsächlich unvollständigen Daten. |
| D4 | Der Tooltip legte beim Überfahren Kontakte an oder aktualisierte sie. Bei deaktivierten privaten Notizen unterbleiben diese Zugriffe auch in der Ignorierliste. | Neuer und bestehender Eintrag geprüft. Bereits gespeicherte Daten werden nicht gelöscht. |
| D5 | Die gekürzte Vorschau konnte ein UTF-8-Zeichen teilen. Der Schnitt geht bis zur letzten vollständigen Zeichengrenze zurück. | Mehrbyte-Test einschließlich Auslassungspunkten innerhalb von 260 Bytes. |
| D6 | Zwei Testkontakte mit derselben numerischen ID zeigten nach einem Vollimport dieselbe private Notiz. Alte rein numerische Notizen werden automatisch archiviert und private Notizen nicht mehr über die Nummer aufgelöst. | Anzeige, Bearbeiten, Löschen, Markerwechsel, Archiv und Profilwechsel mit Testdaten geprüft. Die Wiedervergabe einer Nummer durch Blizzard im konkreten Importfall ist weiterhin unbelegt. |
| D7 | Das Speicherlimit zählte Bytes. Die Normalisierung akzeptiert bis zu 32 vollständige UTF-8-Zeichen wie der Editor. | Tag-Persistenztest mit Mehrbyte-Text an der Grenze. |
| D8 | Der Tag-Editor meldete einzelne Tags auch in der reinen Zähleransicht als sichtbar. Die Erklärung berücksichtigt nun den Basic-Modus. | Basic und erweiterte Darstellung im Editor vergleichen. |
| D9 | Ein Listenexport ersetzte die gespeicherte Tabelle unter einem offenen Dialog. Bei unveränderter GUID bleibt der Eintrag stabil. Die Entfernung prüft die Identität erneut. | Simulierte Aktualisierung mit gleicher, geänderter, fehlender und geschützter GUID. Keine echte Löschung. |
| D10 | Nach Import oder Rücknahme blieben formatierte Namen im Cache. Die Aktualisierung erhöht die Version des Spitznamen-Caches. | Profiltest prüft die erste Anzeige nach dem Wechsel. |
| D12 | Escape rief die Migration über `OnCancel` auf. Abbrechen ist jetzt die zweite Schaltfläche. Die zusätzliche Migration läuft ausschließlich über die explizite dritte Aktion. | Popup-Verträge der lokalen Blizzard-Quellen und simulierte Auswahl inklusive Escape. |

## Migration privater Notizen

Beim ersten Start mit einem alten Notizbestand durchsucht BetterFriendlist einmal `contactMemory.contacts`. Es verschiebt ausschließlich private Notizen unter Schlüsseln wie `bnet:17` mit ihrem ursprünglichen Schlüssel und den Kontaktdaten in die Liste `contactMemory.archivedNotes`. Die Tags stehen weiter für ihre eigene Migration zur Verfügung. Einträge unter BattleTags und WoW-Charakternamen bleiben erhalten. Die Datenversion 2 verhindert eine erneute Migration beim nächsten Start.

Für archivierte Texte gibt es keine automatische Zuordnung zu einer Person und keinen Zuordnungsdialog. Ein früherer Menüaufruf kann den gespeicherten Namen bereits überschrieben haben. Im synthetischen Test ergaben sich so für zwei verschiedene ursprüngliche Besitzer identische Kontaktdaten. Eine heutige Übereinstimmung der Nummer würde den damaligen Besitzer nicht belegen.

Bei Forever-Title-Friends ohne BattleTag nutzt BetterFriendlist für neue private Notizen denselben verifizierten Marker wie bei den Gruppen. Der Schlüssel berücksichtigt Projekt und Region. Die Zahl der aktuellen Sitzung dient nur der Prüfung einer laufenden Aktion. Beim Öffnen des Editors sowie vor dem Speichern oder Löschen wird die Bindung erneut geprüft. Fehlt der Marker, ist er doppelt vorhanden oder sind die relevanten Daten geschützt, wird keine dauerhafte Zuordnung hergestellt. Eine bereits über den Marker gespeicherte Notiz erscheint mit derselben verifizierten Identität auch nach einem Wechsel der Nummer. Die Migration schreibt keine Blizzard-Notizen.

Vollsicherungen enthalten das Archiv. Die Importvorschau zeigt aktive und archivierte Notizen getrennt als Anzahl. Gruppenimporte und Profile ohne Archivdaten lassen das lokale Archiv bestehen. Ein Vollimport mit einem eigenen oder aus alten Nummern erzeugten Archiv ersetzt es nach der Bestätigung. Dabei gelten die Größen- und Strukturgrenzen für das vollständige spätere Backup. Ein abgebrochener oder fehlgeschlagener Import ersetzt die bisherigen Daten nicht. Bei erfolgreichem Profilwechsel verlieren alte Menüs und Dialoge ihre Schreibberechtigung.

## Anzeige, Gruppen und Filter

| ID | Ursache und Korrektur | Nachweis oder Grenze |
| --- | --- | --- |
| N1 | Dem Cache der Namenszeile fehlten Stufe, Gebiet und Farboptionen. Ein Wechsel verwirft den veralteten Text. | Derselbe Kontakt wechselt von Stufe 41 in Durotar auf 42 in Feralas. |
| N2 | Beide Listen behandelten den Desktop-Code `App` wie die mobile App. Nur `BSAp` löst die mobile AFK-Option aus. | Renderer und Table mit den Clientcodes `App`, `CLNT` und `BSAp` abgeglichen. |
| N3 | Die Namensvorlage ignorierte die ausgeblendete Maximalstufe. Liste und Broker beachten die Option beim Level-Token. | Formatierung mit und ohne Stufe geprüft. Die Maximalstufe wird in der Liste erst bei Bedarf abgefragt. |
| N4 | Direkten WoW-Freunden fehlte das Feld für `%character%`. Die Vorlagen verwenden den Charakternamen und vermeiden doppelte Namen und Realm-Zusätze. | Reiner Charakter, Name, fehlender Spitzname, BattleTag-Ersatz, expliziter Realm und regionale Namen getestet. |
| N5 | Classic verwendete für Reichweite und Callback verschiedene Zeilenhöhen. Beide nutzen denselben Schritt. Die sichtbaren Zeilen am Listenende werden anhand ihrer Höhe gezählt. | 50 Zeilen, 360 Einheiten Höhe, Zeilenhöhen 24, 28 und 41. Die letzten Offsets sind 35, 38 und 42. Live mit Scrollrad und Schieberegler prüfen. |
| F1 | Gildenregeln lasen nur das oft leere Feld der Hauptzeile. Die gemeinsame Regel nutzt auch auflösbare verbundene WoW-Freunde und ggf. gelieferte Gildendaten des Spielkontos. | Hauptliste und Smart Groups nutzen dieselbe Regel. Die geprüften Battle.net-API-Schemata garantieren kein `guildName`. Ohne lesbare Gildeninformation bleibt ein Treffer unmöglich. |
| F2 | Der Vergleich für Favoriten bekam Zahlen statt boolescher Werte. Er beachtet jetzt beide Richtungen. | Auf- und absteigende Sortierung mit Favorit und normalem Kontakt getestet. |
| F3 | Gemischte Tag-Quellen wurden als ein Wert verglichen. Jede Quelle ist jetzt getrennt prüfbar. | `is`, `in`, `isnot` und `notin` mit Blizzard- und eigenen Tags am selben Kontakt getestet. |
| F4 | Fehlende und explizit falsche Favoritenkennzeichen blockierten die zweite Sortierung. Beide Vergleichswege behandeln sie gleich. | Bei identischem Status sortieren direkte und Battle.net-Freunde nach dem zweiten Kriterium. |
| F5 | Das Einklappen leerte die Zeilen vor dem Abgleich der Auswahl. Dieser erfolgt jetzt direkt nach dem Wechsel der Datenquelle. | Auswahl und Anker bleiben beim Einklappen einer anderen Gruppe erhalten. |
| F6 | Der Akkordeonmodus schloss Tag-Gruppen und normale Gruppen nur teilweise gegenseitig. Jetzt berücksichtigt er beide Richtungen und Smart Groups. | Öffnen in wechselnder Reihenfolge mit ein- und ausgeschaltetem Akkordeonmodus prüfen. |
| F7 | Die Löschung ließ Status, Farben, Hintergrund und Reihenfolge zurück. Die Gruppe verliert nur ihre eigenen Einträge in diesen Tabellen. | Test mit mehrfacher ID im Gruppenindex und unveränderter Nachbargruppe. |
| F8 | Die kürzere Gruppendauer löschte den Zeitstempel vor Ablauf des 14-Tage-Filters. Bei aktiven Beta-Funktionen bleibt er mindestens 14 Tage erhalten. Der Gruppen-Cache verfällt getrennt. | Tagesgrenzen, erneute Abfrage und warmen Anzeige-Cache geprüft. Früher gelöschte Zeitstempel lassen sich nicht rekonstruieren. |
| F9 | Bei einer anfangs leeren WoW-Liste fehlte der erste Zugang. BetterFriendlist datiert jetzt nur einen zuvor unbekannten Charakter, wenn eine lesbare lokalisierte Erfolgsmeldung und ein vollständiger Listenstand innerhalb von fünf Sekunden eindeutig übereinstimmen. Ohne diesen Nachweis bleibt der erste Bestand geschützt. | Beide Reihenfolgen, Namenskonflikte, Global Sync, Kampf, Profilwechsel und ausgeblendete Kontakte simuliert. Ob die Meldung bei jeder Sprache und jedem Client lesbar ankommt, ist im Spiel offen. |
| F10 | Zwei Sortierfelder hießen gleich. Der formatierte Anzeigename ist in allen elf Sprachen eigenständig beschriftet. | Sprachprüfung und Auswahl der Felder Name und Anzeigename. |
| F11 | Die Freitextsuche erwartete `note`. Sie liest bei direkten WoW-Freunden `notes`. | Suche mit einem Wort, das ausschließlich in der Notiz vorkommt. |
| F12 | Direkte Charakterfreunde hatten keinen Clientcode. Die Regel ordnet sie dem Client WoW zu. | Vergleich von Listen- und Broker-Datensätzen mit der Bedingung Client = WoW. |

## Raid und weitere Ansichten

| ID | Ursache und Korrektur | Nachweis oder Grenze |
| --- | --- | --- |
| S1 | Der Kampf-Callback erreichte die lokale Stoppfunktion nicht. Beim Unterbrechen während der Umsortierung konnten zudem Spieler in Gruppe 8 zurückbleiben. Der laufende Plan bleibt für die Wiederaufnahme erhalten, wenn Besetzung und Zielgruppen noch passen. | Ein und zwei aufeinanderfolgende Kampfunterbrechungen mit zwei Spielern und temporärer Gruppe 8 geprüft. Bei einem ausgetauschten Spieler stoppt die Wiederaufnahme. Der Kampfstatus ist simuliert. |
| S2 | Der Sicherheitstimer sah den lokalen Verarbeitungsschritt nicht. Nach Ablauf des Zeit- oder Schrittlimits erscheint nun ein Abbruchhinweis. | Verzögerten Callback und abgelaufenen Timer separat aufgerufen. |
| S3 | Beim Abbilden virtueller Plätze auf freie Gruppen konnte ein Spieler entfallen. Unvollständige Pläne werden vor der ersten Bewegung mit Hinweis verworfen. | Zwölf Spieler mit drei freien Gruppen in beiden Modi ergeben keinen vollständigen 6/6-Plan. Mit vier freien Gruppen werden alle zwölf genau einmal eingeplant. |
| S4 | Lokalisierte Volksnamen passten nicht zum englischen Klassenindex. Die Zuordnung nutzt die Namen des Clients und lässt bei unbekanntem Volk die Auswahl offen. | Deutscher und englischer Volksname liefern dieselben Klassen. |
| S5 | TBC und Wrath übernahmen neuere Völker. Sie verwenden jetzt die passenden Erweiterungen der Classic-Liste. | Draenei und Blutelfen sind verfügbar, Worgen und Pandaren fehlen dort. |
| S6 | Ein Teil des Rezept-Tooltips las den falschen Sprachkontext. Die Gildenansicht nutzt die aktive BetterFriendlist-Lokalisierung. | Quellprüfung und simulierter deutscher Rezept-Tooltip. |
| S7 | Beim Abruf der Theme-Farben ging der zweite Rückgabewert verloren. Recent Allies übernimmt den aktiven Akzent. | Gemockter Header prüft den tatsächlich gesetzten Farbwert. |
| S8 | Das Symbol hing von der formatierten, übersetzten Überschrift ab. Quick Join meldet die Raid-Kategorie anhand des LFG-Untertyps. | Dungeon, Raid und Flex-Raid mit deutscher Formatvorlage geprüft. |
| S9 | Die Reihenfolge der Modifikatoren stimmte nicht mit Blizzards sicherer Attributsuche überein. Beide Raid-Pfade setzen und löschen die kanonischen Präfixe. | Abgleich mit den lokalen SecureTemplates und Raid-Menütests. Hardwareklicks und Taint bleiben live zu prüfen. |

## Broker und Diagnose

| ID | Ursache und Korrektur | Nachweis oder Grenze |
| --- | --- | --- |
| I1 | Broker, Liste und Tooltip bewerteten Kontotyp, Projekt und Zweitlogin unterschiedlich. Die Broker verwenden die gemeinsame Filterlogik und berücksichtigen eine zweite Spielsitzung bei mobilem Fokus. | Getrennte Konten für Retail, Forever, mobile App und Zweitlogin. Zähler, erweiterte Liste und GameTooltip einschließlich Online, Offline und AFK geprüft. Der normale Broker-Zähler zählt weiterhin online sichtbare Kontakte. |
| I2 | Feste Zeilenabstände reichten bei Schriftgröße 24 nicht aus. Beide Fußzeilen reservieren zusätzlichen Platz je Zeile. Der Gildenbroker berücksichtigt die Textbreite. | Größen 12 und 24 mit und ohne Hinweise berechnet. Die tatsächliche Schrift und Bildschirmränder sind im Spiel zu prüfen. |
| I3 | Der Linksklick-Hinweis zeigte immer die Standardaktion. Beide Broker beziehen die Aktion aus der jeweiligen Einstellung, auch in einfachen Tooltips und Vorschauen. | Standardaktion, Einstellungen und bei Freunden die Blizzard-Liste geprüft. |
| I4 | Gildenmitglieder wurden in der persönlichen Freundesliste gesucht. Der native Flüsterweg prüft den Gildenindex, Namen, Online-Status und eine vorhandene GUID erneut. | Simulierter Gildenkontakt ohne persönlichen Freundeseintrag. Der Test sendet keine Nachricht. |
| I5 | Eingeklappte Zeilen wurden als fehlende Treffer gezählt. Der Leerzustand verwendet die Anzahl vor dem Einklappen. | Der Lua-Test unterscheidet eingeklappte Online-Treffer von einer Liste ohne Online-Treffer. |
| I6 | Ohne lesbare Spalten wurde der oft leere Spitzname gewählt. Als Rückfall dient die Namensspalte. | Die Lua-Prüfung umfasst eine leere Auswahl, eine gesperrte Offiziersnotiz und eine lesbare Spitznamenspalte. |
| I7 | Die bloße Unterstützung geschützter Werte unterdrückte alle Berufe. Der Broker verwendet die einzeln geprüften Felder des Gildenmoduls und aktualisiert den Cache beim Einblenden. | Simulierte eingeschränkte API mit lesbarem Beruf. Fehlende oder geschützte Werte bleiben leer. |
| I8 | Ohne Gilde wurde nur der Text aktualisiert. Auch das registrierte Symbol folgt der Option sofort. | Symbol mit simuliertem gildenlosem Konto aus- und wieder eingeschaltet. |
| C1 | Zwei Befehle erreichten den lokalen Antwort-Handler nicht. Er ist jetzt gemeinsam erreichbar. Die Diagnose verwendet die Kompatibilitätsschicht und bleibt bei aktiver Identitätsmaskierung gesperrt. | Ausschließlich isolierte Lua-Daten, einschließlich geschützter Werte. Die Bereinigung kann Daten löschen und gehört nicht zu den Live-Prüfschritten. |

## Prüfumfang und Grenzen

Die lokale Prüfung umfasst Lua-Tests mit simulierten Blizzard-APIs und Widgets, XML- und Quellabgleich sowie den UI-Simulator. Als Referenz dienten unter anderem Retail 12.1.7.71586, Forever 1.60.1.71619, Classic 5.5.4.71317, Era 1.15.9.71313 und Anniversary 2.5.6.71321. Forever gehört zur Mainline-Familie. Die Ergebnisse sind keine Messung im laufenden Spiel.

### Ursprüngliches Ergebnis vor dem Retail-Protokoll

`pwsh -NoProfile -File tools/BFL-ReadyForQA.ps1 -BaseRef v3.3.0-beta1 -Compact` lief ohne Deployment erfolgreich durch. Der Paketcheck, der Vergleich der Warnungen und alle 82 Testsuiten bestanden. Keine Suite wurde ausgelassen. `BFL-Beta2RegressionSmoke.lua` umfasst 32 gezielte Fälle. Zu den weiteren Prüfungen zählen 361 Filterprüfungen, 1.181 Prüfungen für soziale Aktionen und 684 Prüfungen der nachgeladenen Fenster und Broker. Der Profiltest umfasst 509 Prüfungen, darunter Mehrfachstart, gleichlautende alte Schlüssel, neue Sicherungen, unlesbare Daten, veraltete Dialoge und Rücknahme eines fehlgeschlagenen Imports. Ein separater Grenztest mit je 2 MiB lokalem Archiv und eingehenden Notizen lehnte die zu große Kombination unter dem regulären 4-MiB-Limit ab. Die lokale Sicherung blieb bytegenau unverändert. Die Lokalisierungsprüfung deckte alle vier geänderten englischen Schlüssel in elf Sprachen ab.

Der Paketcheck gibt weiterhin bestehende Warnungen aus. Der Abgleich ergab 643 aktuelle, 13 entfallene und keine neue Warnung. In der Vergleichsdatei wurden ausschließlich 40 verschobene Zeilenangaben korrigiert. Der Vergleich mit dem Ausgangsstand bestätigte für alle 656 Einträge unveränderte Warnungsarten und betroffene Anweisungen. Eine unabhängige Prüfung bestätigte auch die Korrektur der doppelten Kampfunterbrechung.

### Simulatorbilder

Die Dateien liegen lokal unter `diagnostics/bfl-ui-tests/beta2-01a2aeab` im BFL-Arbeitsbereich, getrennt nach `before` und `after`. Angegeben sind die Fenstermaße in UI-Einheiten und die SHA-256-Prüfsummen der PNG-Dateien. Identische Prüfsummen bezeichnen dieselbe Ansicht in beiden Durchläufen.

| Szenario und Variante | Fenster | Vorher | Nachher |
| --- | --- | --- | --- |
| friends / normal | 410 × 675 | `CD1FE9F8E80B54CAFECD4DB7413196A8282FE13E5237A69FD2F9BA88CDE45BA1` | identisch |
| friends / narrow | 380 × 675 | `2FA5CCCD37E56F4787B27DDEF662068CDAE535B1E3109434F2F60367CD42CF58` | identisch |
| settings_feedback / theme | 1078 × 800 | `436D26652AFB8565B3FEF40FE0D766A8698E5E4288648300AD78290DBC0F26C0` | `2961C3ABEA6FA1C3D36DAF5036596C8E66C4B7E6A671B9896E7A80E933EB06D9` |
| settings_feedback / narrow | 760 × 620 | `DCE37326CE832112E8D3277A802E10B2132EA44923090A6843E80A078D5E91ED` | identisch |
| settings_feedback / behavior | 1078 × 800 | `77130B4800D314DA7969FF9C5E73069CB2CA199948BFF6CC2A7CC20A60A73D05` | identisch |
| settings_feedback / behavior-narrow | 760 × 620 | `97F621B065072896532BFE4C27E6C0428F04AAD54500554A32772B55FAD8E5B0` | identisch |

Beim Theme steht das Dropdown nach dem erneuten Aufbau um 50 Einheiten weiter links. Die eigentliche Freundesvorschau bleibt gleich. Der Pfeil bleibt innerhalb der Steuerspalte und die NEW-Markierungen haben Platz. Die übrigen Bilder zeigen keine visuelle Änderung. Im schmalen Fenster bleiben der letzte angeschnittene Scroll-Eintrag, simulierte Texturen und einzelne Platzhalter für Symbole oder CJK-Zeichen sichtbar. Die Szenarien decken weder das konkrete Interface-Style-Dropdown nach dem Umschalten noch die Classic-Scrollleiste oder echte Broker-Hover ab. Dafür gibt es gezielte Lua-Prüfungen und die unten beschriebenen Live-Schritte.

### C3 im Simulator

Der zusätzliche Test unter `diagnostics/bfl-c3-3.3.0-beta2` öffnete die Anzeigeoptionen, wechselte zu Verhalten und kehrte zurück. Die Szene prüfte beim ersten und zweiten Aufruf beide Beschriftungen für Klassenfarben und Fraktionssymbole.

| Ansicht | Fenster | SHA-256 vorher | SHA-256 nachher |
| --- | --- | --- | --- |
| Englisch, Blizzard | 1078 × 800 | `96FA2555C59B38AFC18CF6E1B1F428A5C5BF27C4237EC79F7F64C8E11A784347` | identisch |
| Deutsch, Dunkel | 760 × 620 | `56AF0FCDCBFB80632AC95917D74FD1C9EF89EFE12DD2EA2AAC4FB62E5C6E4B64` | `F7C2A42E384CA1588CEFC6861B5FB6D32732D674ED2A3D55AF09CC7494398B03` |

In beiden Ansichten blieben die eigenen Beschriftungen lesbar und an derselben Stelle, ohne Überlagerung oder doppelte Texte. In der schmalen Ansicht zeigt der Simulator jetzt Häkchen und leere Kästchen anstelle von Dropdown-Pfeilen in den Doppelzeilen. Vorher enthielt der simulierte linke Button eine zusätzliche sichtbare Textregion ohne Schrift und einen `BFL_DarkDropdownIndicator`. Nachher fehlen beide. Die anklickbaren Felder behalten ihre Position und ihre Größe von 30 × 29. Der Simulator hat den Lua-Fehler selbst nicht ausgelöst. Darstellung und Verhalten im echten Client sowie mit Fremdskins sind offen.

### Wiederholte Nutzung

- Der Archivdurchlauf entfällt nach der Migration. Bei 2.000 synthetischen Kontakten blieben 1.000 BattleTag-Notizen am jeweiligen Kontakt und 1.000 rein numerische Einträge im Archiv. Drei weitere Initialisierungen und zwei Backup-Rundläufe behielten alle Zuordnungen und Texte bei. Importvorschau und Anwendung prüfen das eingehende Profil jeweils getrennt. Bei einem Archiv wird die spätere Exportform einmal pro Prüfung im Speicher erzeugt und danach freigegeben. Für zehn aufeinanderfolgende Tooltip-Abfragen eines verifizierten Title Friends waren im Test keine weiteren nativen Listenabfragen erforderlich.
- Die Namenszeile prüft zusätzliche Felder am vorhandenen Cache-Eintrag. Der nächste Abruf ohne Änderung verwendet weiter den Cache. Eigene Profilimporte invalidieren den Spitznamenstand.
- Die Prüfung der Gruppendauer nutzt den bestehenden Snapshot-Durchlauf und einen nächsten Ablaufzeitpunkt. Ein Folgedurchlauf ohne weiteren Ablauf erhöht die Anzeigeversion nicht. Es gibt keinen zusätzlichen Timer.
- Beim Start mit leerer Charakterliste und aktivierter Gruppe prüft ein wiederverwendeter Ereignisrahmen die Systemmeldungen, wenn eine passende Vorlage existiert. Unbeteiligte Meldungen lösen keine Listenabfrage aus. Für den Abgleich hält das Modul nur Kennungen und Status im Arbeitsspeicher. Ein gemeinsamer Timer verwirft die Daten nach fünf Sekunden. Sobald der erste Bestand feststeht und keine Zuordnung mehr aussteht, meldet sich der Rahmen ab. Abschalten und Profilwechsel verwerfen offene Zuordnungen sofort. Beim Versand einer Wiederherstellung durch Global Sync werden die betreffenden Kennungen unabhängig vom Zustand der Gruppe für die Wiederholungsfrist von 30 Sekunden separat gesperrt. Diese Sperren können nur eine Datierung verhindern und werden von einem eigenen Timer freigegeben.
- Der Broker prüft weitere Spielkonten bei Bedarf, z. B. bei mobilem Fokus oder einem nicht passenden Hauptlogin. Die normalen Zähler behalten ihre Ereignis- und Cache-Logik. Der Gilden-Test prüft eine Abfrage für elf Abrufe und einen erneuten Abruf nach dem Wechsel der Berufsspalte.
- Ein unterbrochener Raid-Plan für temporär umgruppierte Spieler bleibt nur während der Pause im Arbeitsspeicher. Fortsetzen, eine neue Aktion oder Schließen der Ansicht löst die Bindung. Bei einem Konflikt mit der Besetzung wird der alte Plan verworfen.
- Die angegebenen Abrufzahlen stammen aus Testdaten. Es gibt keine Schätzung von Speicherverbrauch oder Bildrate im WoW-Client.

### Ursprünglicher Live-Prüfumfang

Der [kurze Nachtest für Beta 2](BFL_3_3_0_BETA2_LIVE_TESTS.md) steht vor dem vollständigen, eingeklappten Prüfkatalog.

1. Direkt nach `/reload` zuerst die Einstellungen öffnen, vor dem Besuch des Raid-Tabs einen Shortcut ändern, die eigene Figur einblenden und die Ansichten wechseln. Bei einem Fehler den ersten vollständigen Stack mit Build, UI-Sprache und Theme sichern.
2. In einem bestehenden langen Classic-Bestand Compact Mode umschalten und mit Scrollrad sowie Schieberegler bis zum letzten Kontakt navigieren. Mit großen Schriften und sichtbaren Tags wiederholen.
3. Broker bei Schriftgrößen 12 und 24 mit und ohne Hinweise vergleichen. Bei vorhandenen Sitzungen mit mobilem Fokus und zusätzlichem Spiel den Zähler und beide Tooltip-Modi prüfen. Im Gildenbroker Spalten und Gruppen ein- und ausblenden. Bei der Flüsterprüfung lediglich das Ziel im Eingabefeld prüfen und mit Escape schließen.
4. In der lokalisierten Wer-Suche ein Volk auswählen und verfügbare Klassen prüfen. Rezept-Hinweis, Akzent der letzten Verbündeten und ein vorhandenes Raid-Finder-Angebot kontrollieren.
5. Sichere Raid-Shortcuts, Kampfunterbrechung und tatsächliche Serverbestätigungen bleiben einer kontrollierten Testgruppe vorbehalten. Keine ungefragten Einladungen oder Änderungen in einer laufenden Gruppe. Import, Migration, Notizschreibvorgänge und Löschungen ausschließlich an isolierten Testdaten prüfen.
6. Bei einer ohnehin leeren WoW-Charakterliste „Kürzlich hinzugefügt“ aktivieren. Beim nächsten regulären Zugang den Eintrag und nach `/reload` sein unverändertes Datum prüfen. Auf einem Charakter mit bestehender Liste nach dem Login auf fälschlich als neu markierte Einträge achten. Keine Kontakte für den Test entfernen.
7. Ausschließlich mit isolierten Testdaten vor und nach einem Neustart die Anzahl archivierter privater Notizen in der Importvorschau vergleichen. Für Forever auch den erneuten Aufruf einer privaten Notiz bei bereits verknüpftem Title Friend prüfen. Vorhandene Blizzard-Notizen unverändert lassen.
