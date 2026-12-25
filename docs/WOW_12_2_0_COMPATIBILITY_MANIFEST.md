# BetterFriendlist 3.3.0-beta1 und WoW 12.2.0

Stand 23.12.2026 · BetterFriendlist `codex/3.3.0` · Ausgangscommit `59523ff44d1f1d63c434cd735edfc8935bcbeb05` · Retail PTR2 `12.2.0.71601` · Interface `120200`

**Etappen 1 und 2 sind im Worktree umgesetzt und lokal geprüft.** In [Etappe 3](#etappe-3) sind der Performance-Vergleich und der gemeinsame Kurztest auf Retail Live, Retail PTR2, Forever Live und Classic Era abgeschlossen. Die [offenen Ingame-Fälle](#gemeinsame-ingame-abnahme) und die Release-Prüfung des endgültigen Commits bleiben vor dem Tag zu bewerten. Die ursprünglichen Befunde und Zeilenangaben im Analyseteil beziehen sich auf den Ausgangscommit. Die Ergebnisse unter [Automatisierung](#automatisierung) beziehen sich auf die Korrekturen.

Dieses Manifest führt das externe 12.2-Inventar für 71269 und 71330 vom 9. Dezember und den Nachtrag zu 71509 vom 16. Dezember im Worktree fort. Es ersetzt deren Aufgabenstand für 3.3.0. Das [12.1.5-Manifest](WOW_UI_SOURCE_IMPACT_MANIFEST_2026-09-04.md) und die [Forever-Analyse](WOW_FOREVER_COMPATIBILITY_MANIFEST_2026-09-17.md) behalten ihren historischen Bezug. Das [API-Inventar](WOW_12_2_0_API_INVENTORY.csv) enthält die einzelnen Deklarationen und alle Zwischenvergleiche.

## Entscheidung vor dem Release

| Bereich | Stand im Worktree | Nächster Schritt |
|---|---|---|
| P0 · [T1 Tooltip](#t1-tooltip) | Der alte Battle.net-Tooltip funktioniert im Test mit vollständiger, teilweiser und entfallener Broadcast-Vorlage. | Legacy, Modern und Table auf dem PTR kontrollieren. |
| P1 · [T2 Datenschutz](#t2-datenschutz) | Kopfzeile und Kontaktanzeigen beachten Blizzards Maskierung und den eigenen Schutz. Die Änderung umfasst auch Anfragen, Broker, Menüs, Tooltips, Quick Join und RAF. | Ohne Neuladen umschalten. Auch bereits geöffnete Menüs, wiederverwendete Zeilen und die explizite Kopierfunktion prüfen. |
| P1 · [T3 Schutz und Kampf](#t3-schutz-und-kampf) | Gilde und Quick Join prüfen Tabellen und einzelne Felder vor der Verwendung. Die Raid-Ziehvorschau hat einen neutralen Rückfall. | Mit realen Einschränkungen, nach deren Ende und im Taint-Protokoll kontrollieren. |
| P1 · [T4 Paket und Ladegrenzen](#t4-paket-und-ladegrenzen) | Bei gezielten Aufrufen meldet der Chat Ladefehler. Hover und Hintergrundabfragen bleiben still. Das Paket behält neun LoD-Addons. | Deaktivierten Begleiter und Wiederherstellung testen. Das tatsächliche Limit bleibt offen. |
| P1 · [T5 Kontakte](#t5-kontakte-und-einladungen) und [T6 Bedienung](#t6-bedienung-und-regressionen) | Die bisherigen Einladungs- und Bedienwege bleiben bestehen. | Native Bestätigungen, Rulesets, Skalierung und geschützte Klicks ingame prüfen. |
| [Etappe 2](#feature-liste) | Ruleset-Anzeigenamen, BattleTag-Anfragen bei letzten Verbündeten und schreibgeschützte Kopierfelder nutzen die jeweils verfügbaren Funktionen des Clients. | Die drei Ingame-Prüfungen unter [T5](#t5-kontakte-und-einladungen) und [T6](#t6-bedienung-und-regressionen) durchführen. Die [Priorisierung vom 24.12.](#priorisierung-vom-2412) ergänzt die ursprüngliche Liste. |

**Kurzer gemeinsamer Durchlauf auf 12.2.0.71601.** Nach dem Login die Kontakte öffnen, zuerst die beiden Tooltip-Varianten testen und danach die Maskierung bei offener Liste wechseln. Dann Anfragen, Gilde, Quick Join, Raid und Einstellungen in derselben Sitzung durchgehen. Erst für eine Änderung der aktiven Addons oder die Kontrolle nach erneuter Initialisierung ist `/reload` sinnvoll. Die folgenden Checkboxen sind ausschließlich für echte Client-Beobachtungen vorgesehen.

## Etappe 3

### Gezielter Performance-Vergleich

**A** ist der letzte Beta-Kandidat vor den 12.2-Anpassungen (`59523ff`). **B** ist der Worktree nach beiden Etappen. Die ursprüngliche Aufteilung der LoD-Addons bleibt in diesem Vergleich unverändert. Beide Stände umfassen 590 ausgelieferte Dateien in elf Ordnern mit neun LoD-Addons.

Für den Offline-Vergleich laufen die unveränderten [Testdaten und simulierten WoW-Schnittstellen](../tools/BFL-FriendsListStartupSmoke.lua) unter Lua 5.4.6 in separaten Prozessen. Pro Szenario wurden 18 A–B–B–A-Blöcke mit je 100 Kontakten ausgeführt. Die Tabelle zeigt den Median der gepaarten Differenzen B minus A. Der Speicher umfasst den Aufbau der Liste bis nach dem ersten Öffnen und der Speicherbereinigung.

| Kontaktdaten | Speicher | Erstes Öffnen | Vollständiger Vergleich aller 100 Kontakte |
|---|---|---|---|
| Retail, 80 online, kein nativer Ruleset-Name | +5,28 KiB (+0,30 %) | +0,50 ms | +0,071 ms (+5,1 %) |
| Retail, 80 online, 20 native Namen | +5,65 KiB (+0,32 %) | +0,50 ms | +0,096 ms (+6,6 %) |
| Forever, 100 online, 100 native Namen | +6,84 KiB (+0,38 %) | 0,00 ms | +0,134 ms (+8,3 %) |

Die 216 Läufe ergaben 1.296.000 Vergleiche unveränderter Kontakte ohne fälschlich erkannte Änderung. Der vollständige Vergleich kostet etwas mehr Zeit. Einzelne Ereignisse können nur einen Kontakt prüfen. Die Unterschiede beim ersten Öffnen liegen unter der Auflösung der Uhr von rund einer Millisekunde. Die Messung erfasst weder die WoW-Ladezeit noch die gesamte Addon-Belegung.

#### Retail Live am 23.12.2026

Build 71586, enUS, Modern, Blizzard-Skin, beide Broker aus. In allen vier Läufen waren 21 Addons geladen und 136 Battle.net-Kontakte vorhanden. In A waren 63 online, in B 62. Die Mittelwerte je Stand und beide paarweisen Differenzen zeigen, wie stark die Zeiten streuen. Die Zeiten bis zum Ende der TOC und zum ersten Frame beginnen beide an der Startmarke der Hauptaddon-TOC. Der Speicher umfasst nach der Speicherbereinigung das Hauptaddon und die geladenen Deferred Views. Die Menübrücke mit der Messfunktion bleibt ausgeklammert.

| Messpunkt | A | B | B − A | B1 − A1 | B2 − A2 |
|---|---:|---:|---:|---:|---:|
| Vor dem ersten Öffnen | 6.013,11 KiB | 6.039,07 KiB | +25,97 KiB (+0,43 %) | +25,97 KiB | +25,97 KiB |
| Beim ersten Öffnen | 7.818,95 KiB | 7.846,05 KiB | +27,09 KiB (+0,35 %) | +29,02 KiB | +25,17 KiB |
| 16 s nach dem zweiten Schließen | 7.043,51 KiB | 7.068,90 KiB | +25,38 KiB (+0,36 %) | +28,94 KiB | +21,83 KiB |
| Ende der TOC | 54,91 ms | 63,74 ms | +8,83 ms | +2,74 ms | +14,92 ms |
| Erster Frame nach dem Ladebildschirm | 1.588,88 ms | 1.616,11 ms | +27,23 ms | −4,66 ms | +59,12 ms |
| Erste sichtbare Zeile beim ersten Öffnen | 132,53 ms | 118,47 ms | −14,06 ms | −31,63 ms | +3,52 ms |
| Erste sichtbare Zeile beim Wiederöffnen | 10,70 ms | 10,61 ms | −0,09 ms | +0,50 ms | −0,69 ms |

Der zusätzliche Speicher ist schon vor dem Öffnen messbar. Der Zuwachs vom Start bis zum Ende der Ruhephase war in B im Mittel 0,58 KiB kleiner. Die TOC dauerte in beiden Paaren länger. Beim ersten Frame und beim ersten Öffnen wechselte das Vorzeichen. Zwei Paare erlauben nur eine Orientierung für dieses Profil auf Retail Live. Ein Kaltstart und der 12.2-PTR waren nicht Teil dieser Messung.

**Wiederöffnung in B2.** Nur in diesem Lauf wurde die Liste ein zweites Mal aufgebaut. Die erste Zeile erschien nach 10,39 ms. Die erste Folge von drei stabilen Frames begann nach 91,19 ms, der längste einzelne Frame dauerte 13 ms. Gegenüber B1 lagen zu diesem Zeitpunkt 904,68 KiB mehr im Speicher. Der zusätzliche Puffer mit 137 Einträgen war nach 2,5 s leer. Eine Sekunde nach dem Schließen betrug die Differenz noch +1,87 KiB, nach 16 s −3,31 KiB. Beide B-Läufe hatten 62 Online-Kontakte. Die Messung erfasst keinen Grund für die ausgebliebene Wiederverwendung in [`IsRosterCurrentForReuse`](../Modules/FriendsList.lua). Bei erneutem Auftreten die auslösenden Ereignisse und den konkreten Ablehnungsgrund erfassen.

### Gemeinsame Ingame-Abnahme

Die Ergebnisse vom 23.12.2026 gelten für den installierten Stand von Etappe 2. Die während der Abnahme im Worktree hinzugekommenen Änderungen an Einladungen und Kontaktmenüs sind getrennt am aktualisierten Build zu prüfen.

- [x] **Retail Live, Messung.** A1, B1, B2 und A2 vollständig gesichert. Je Lauf liegen 15 Zeitwerte und acht Speicherstände vor. Der CleanCopy von B ist auf Retail wiederhergestellt und für alle 590 Dateien in elf Addon-Ordnern per SHA-256 bestätigt.
- [x] **Retail Live 12.1.7.71586 am 23.12.2026.** Acht von acht korrekten Flüsterzielen in Who über das Kontextmenü, auch bei erneut gewähltem Treffer und Wechsel mit offenem Chatfeld. Keine Fehlermeldung. Statuswechsel im klassischen Tooltip und das Kopieren eines Links aus `/bfl discord` ins Suchfeld funktionierten. Die Prüfung unter Chat-Sperre und das Taint-Protokoll bleiben gesondert offen.
- [x] **Retail PTR2 12.2.0.71601.** Beim Zeilenwechsel und Hover in Legacy, Modern und Table sowie beim Öffnen von Gilde, Quick Join und Raid wurden keine alten Tooltip-Texte, leeren Fenster, Lua-Fehler oder blockierten Aktionen gemeldet. Die Maskierung und beide Varianten des Kopierdialogs funktionierten.
- [ ] **Offene PTR2-Fälle.** Für „Letzte Verbündete“ fehlte ein geeigneter Kontakt oder der Eintrag für die BattleTag-Anfrage. Die native Rückfrage ist damit ungeprüft. Broker, einzelne Kontakttypen, Sonderfälle unter Einschränkungen und Taint separat prüfen.
- [x] **Forever Live 1.60.1.71619.** Acht von acht richtigen Flüsterzielen in Who ohne Fehlermeldung. Grundtest mit Tooltip, Kontextmenü und Einstellungen sowie die Ruleset-Prüfungen waren erfolgreich.
- [x] **Classic Era 1.15.9.71313.** Login, Öffnen der Liste, Hover, Rechtsklick-Menü und Einstellungen waren unauffällig.
- [ ] **Weitere Clients.** Auf Forever PTR den Ruleset-Wechsel einschließlich Suche, Gruppen und gemischter Spielaccounts prüfen. Classic Progression und Anniversary wurden im Kurztest nicht gespielt. Controllerfunktionen nur bei vorhandener Hardware als geprüft markieren.

**Taint.** Für den Durchlauf vom 23.12.2026 lag auf keinem der vier getesteten Clients ein aktuelles Taint-Protokoll vor. Fehlende sichtbare Fehler erlauben keine Aussage über Taint.

## Was seit dem letzten Bericht erledigt ist

| Thema | Befund für 59523ff | Konsequenz für 12.2 |
|---|---|---|
| Paket | Alle zwölf eigenen TOCs enthalten `120200` und `16002`. Das Paket enthält elf Addons einschließlich Hauptaddon und `!BetterFriendlist_MenuBridge`. DevTools bleiben draußen. | Den alten Auftrag zum Nachtragen der Interface-Werte und die frühere Zahl von 20 ausgelieferten TOCs streichen. |
| Statusnachricht schreiben | [ClassicCompat.lua](../Utils/ClassicCompat.lua#L1593) sperrt das Bearbeiten ab Retail 12.2 und nimmt Forever aus. Das [Kontaktmenü](../BetterFriendlist.lua#L3935), [DeferredViews.lua](../Modules/DeferredViews.lua#L99) und [FrameInitializer.lua](../UI/FrameInitializer.lua#L902) prüfen diese Entscheidung. | Der dokumentierte Setter und `BN_CUSTOM_MESSAGE_CHANGED` sowie `BN_CUSTOM_MESSAGE_LOADED` sind entfallen. Die alte Funktion in [Deprecated_BattleNet.lua](https://github.com/BigWigsMods/WoWUI/blob/63da0d977f6b5b37da058819de36571167a4ff17/AddOns/Blizzard_DeprecatedBattleNet/Deprecated_BattleNet.lua#L17) vermittelt keinen funktionierenden Schreibzugriff. Bestehende `customMessage`-Daten können noch lesbar sein. Der **Tooltip** braucht eine eigene Korrektur. |
| Einladungen | [ClassicCompat.lua](../Utils/ClassicCompat.lua#L2189), [FriendsList.lua](../Modules/FriendsList.lua#L1011) und [FriendActions.lua](../Utils/FriendActions.lua#L163) berücksichtigen `hasCompatibleRuleSetForParty` pro Spielaccount. | Der in 71509 beobachtete Konflikt ist im aktuellen Modell bearbeitet. Ein lesbares `false` schließt genau diesen Account aus. `true` ersetzt keine Prüfung von Region, Realm, Fraktion und Spielmodus. Die Anzeige des neuen Namens bleibt separat. |
| Einstellungen | Der alte Bericht bezog sich auf LibSettingsDesigner. 3.3.0 hat eine eigene Oberfläche und einen Einstieg über [Core.lua](../Core.lua#L2840) und [Settings.lua](../Modules/Settings.lua#L81) sowie eine separate [Social-Tastenbelegung](../Modules/SocialKeybinds.lua#L67). | Den aktuellen Einstieg, das Laden und die Tastenbelegung im Kampf prüfen. Keine Migration des früheren Initializers einplanen. |

## T1 Tooltip

**Ursache.** In [Retail Live](https://github.com/BigWigsMods/WoWUI/blob/b47b203e3b2662c0ad4a6b2dfc55715be4f78c80/AddOns/Blizzard_FriendsFrame/Mainline/FriendsFrame.xml#L1147) gibt es `$parentBroadcastIcon` und `$parentBroadcastText`. In [PTR2](https://github.com/BigWigsMods/WoWUI/blob/63da0d977f6b5b37da058819de36571167a4ff17/AddOns/Blizzard_FriendsFrame/Mainline/FriendsFrame.xml#L972) fehlen beide. Der Abgleich der benannten Elemente im Template ergibt 19 auf Live und 17 auf PTR2. Aus der generierten API-Liste allein ist dieser Bruch nicht ersichtlich.

[ShowFriendRowTooltip](../BetterFriendlist_Interactions/Modules/FriendTooltip.lua#L1594) führt in `ShowSafeRetailBNetTooltip`. Mit Statustext erreicht der Code [Zeile 728](../BetterFriendlist_Interactions/Modules/FriendTooltip.lua#L728) und ruft `FriendsTooltipBroadcastIcon:Show()` auf. Ohne Text erreicht er [Zeile 740](../BetterFriendlist_Interactions/Modules/FriendTooltip.lua#L740) und ruft `:Hide()` auf demselben fehlenden Objekt auf. Betroffen sind Battle.net-Zeilen einschließlich Title Friends im alten Tooltip. Dazu zählen Legacy und alle Ansichten, die über [UsesModernFriendTooltip](../Modules/Interactions.lua#L63) zum alten Tooltip wechseln, auch Modern und Table mit `useLegacyFriendTooltip`. Der normale moderne Tooltip hat einen eigenen Pfad.

**Korrektur.** Anzeige und Ausblenden nur mit verfügbaren Widgets ausführen. `hasBroadcast` und die Ankerkette auch bei fehlenden Elementen sauber zurücksetzen. Zeitangabe nur mit passender Formatvorlage aufbauen. Alte Clients mit vollständiger Vorlage weiter bedienen. Eine Versionsabfrage am Editor reicht hier nicht aus.

**Regressionstest.** [BFL-TitleFriendTooltipSmoke.lua](../tools/BFL-TitleFriendTooltipSmoke.lua) hatte früher die fehlenden Elemente selbst erzeugt. Ohne diese Platzhalter scheiterte der Ausgangsstand mit und ohne Statustext. Der Test leitet die Widgets nun aus der jeweiligen Vorlage ab und prüft zusätzlich unvollständige Varianten. Der korrigierte Code setzt `hasBroadcast` und die Ankerkette zurück und schützt auch die optionale Zeitangabe.

**Ingame-Abnahme**

- [x] Auf Retail PTR2 blieben die Tooltips beim Überfahren wechselnder Zeilen in Legacy, Modern und Table aktuell.
- [ ] In Legacy auf PTR2 einen Battle.net-Freund, einen Title Friend und eine Offline-Zeile gezielt vergleichen. Auf leere Lücken achten.
- [ ] In Modern und Table den alten Tooltip ein- und ausschalten. Mit und ohne eigenen Streamer-Modus wiederholen. Auch nach Scrollen und längerem Hover muss der richtige Eintrag sichtbar bleiben.
- [x] Retail Live 12.1.7.71586. Status und Zeit im klassischen Tooltip waren beim richtigen Kontakt sichtbar. Bei Kontaktwechsel und Offline-Zeile blieb kein alter Status zurück.
- [ ] Auf Forever mit vorhandener Vorlage Statusanzeige, Zeit und Ausblenden prüfen. Auf Retail 12.2 darf kein wirkungsloser Editor erscheinen.

## T2 Datenschutz

**Belegt für die eigene Kopfzeile.** [GetBattleTagDisplay](../UI/FrameInitializer.lua#L994) prüft den eigenen Streamer-Modus und liest andernfalls den BattleTag aus `BNGetInfo`. [FriendsUI.lua](../Modules/FriendsUI.lua#L1524) übernimmt diesen Wert. Mit einem lesbaren Testtag `Example#1234`, aktivem `playerBattleTagNameMasking` und deaktiviertem BetterFriendlist-Schutz gab die Kopfzeile den Tag im Klartext zurück. Blizzards [AccountUtil.lua](https://github.com/BigWigsMods/WoWUI/blob/63da0d977f6b5b37da058819de36571167a4ff17/AddOns/Blizzard_SharedXML/AccountUtil.lua#L60) lieferte bei identischen Testdaten die simulierte Zahl `5247`. Der eigene Schutz mit Ersatztext `Private` funktionierte. Die CVar existiert schon vor 12.2.

**Ziel.** Für die eigene Anzeige `BNet_GetBattleTagSelfForDisplay` nutzen, soweit verfügbar und aufrufbar. Die [native Entscheidung](https://github.com/BigWigsMods/WoWUI/blob/63da0d977f6b5b37da058819de36571167a4ff17/AddOns/Blizzard_SharedXML/NameMaskingUtil.lua#L5) für den eigenen BattleTag ist unabhängig von `streamerMode`. Für fremde Namen berücksichtigt Blizzard `streamerMode`, `streamerNameMasking` und je nach Kontakt `battleTagNameMasking` oder `realIDNameMasking`. Für Title Friends liefert die Zuordnung keinen solchen CVar-Schlüssel. Die Zahl mit vier bis neun Stellen kommt seit 71509 über `C_NameUtil.GetMaskedNameNumber`. Direkte Nutzung unterliegt `AllowedWhenUntainted`. Client-Helfer vorziehen und bei aktiver Maskierung im Zweifel eine neutrale Anzeige wählen.

- Die jeweils strengere Anzeige gewinnt. Der eigene [Streamer-Modus](../Modules/StreamerMode.lua#L75) und ein gewählter Ersatztext bleiben wirksam. Keine Blizzard-CVars überschreiben.
- Für Anzeige und Aktionen getrennte Werte behalten. Weder Zahl noch Platzhalter dürfen gespeicherte Identitäten, Sortierschlüssel, Freundeszuordnung, Flüster- oder Einladungsziele ersetzen. Eine ausdrücklich gewählte Kopieraktion separat behandeln.
- Beim Wechsel die aktuell sichtbaren Daten und betroffene Anzeige-Caches neu aufbauen. Blizzards `FriendsListTemplates.lua`, `FriendRequestsListTemplates.lua` und `SocialUITemplates.lua` zeigen das Aktualisierungsmuster. Chat-Regeln nicht pauschal auf die Freundesliste übertragen.
- Weitere **Prüfstellen** sind [Anfragen](../Modules/FriendsUI.lua#L1750), [Fenster](../BetterFriendlist_DeferredViews/FriendsUIWindow.lua#L264), [Zeilen](../BetterFriendlist_DeferredViews/FriendsListRenderer.lua#L1624), [Namensformatierung](../Modules/FriendsList.lua#L2927), Tooltips, Rechtsklickmenüs, Broker und Quick Join. Der Kopfzeilentest belegt keinen Fehler in jedem dieser Pfade.

**Ingame-Abnahme**

- [x] Retail PTR2. Die drei Abfragen von `NameMaskingUtil.IsMaskingEnabled` für BattleTag, Real ID und den eigenen BattleTag lieferten `true`. Im Zusammenspiel mit „Hide Names on Stream“ funktionierte der Schutz. Das Zurücksetzen der fünf gesicherten Blizzard-Werte wurde mit `OK` bestätigt. Die drei Abfragen belegen, welche Optionen aktiv waren. Die Sichtprüfung jedes Kontakttyps bleibt separat.
- [ ] BattleTag, Real ID und Title Friend getrennt prüfen. Liste scrollen, Ansicht wechseln, Anfrage öffnen, Tooltip und Broker beobachten. Kein kurz sichtbarer Klartext, kein Sprung der Scrollposition, keine alten Daten in wiederverwendeten Zeilen.
- [ ] Bei aktivem Schutz die Zielauswahl für Flüstern und Einladen prüfen, ohne eine Nachricht oder Einladung zu senden. Auf Clients ohne die neuen Helfer müssen bisherige Anzeige und eigener Schutz weiter funktionieren.

## T3 Schutz und Kampf

### Was sich in 71601 geändert hat

Die früheren PTR-Hinweise zum einzelnen `Enum.SecretTag.Quantity` sind für diesen Build überholt. [SecretTagConstantsDocumentation.lua](https://github.com/BigWigsMods/WoWUI/blob/63da0d977f6b5b37da058819de36571167a4ff17/AddOns/Blizzard_APIDocumentationGenerated/SecretTagConstantsDocumentation.lua#L6) dokumentiert jetzt `Enum.SecretCapability`. `Scalar` betrifft unter anderem Geometrie und Fortschritt, `Index` diskrete Indizes, `Format` Formatierung, `Toggle` Schalter, `Color` Farben und Transparenz sowie `Asset` Texturen und Atlanten. In `FrameScriptDocumentation.lua` ersetzen `hasallsecretcaps`, `hasanysecretcaps` und `secretwrapwithcaps` die früheren Tag-Helfer. Im geprüften BetterFriendlist-Code gibt es keine direkte Abhängigkeit von den entfallenen Helfern.

Die Freigabe für eine bestimmte Übergabe an ein Widget erlaubt keinen beliebigen Zugriff auf den Wert. Reguläre Farben, Größen und Texturen dürfen weiter verwendet werden. Bei eingeschränkten Daten zuerst den Ursprung und den vorgesehenen Empfänger prüfen. Relevant sind etwa `SetValue`, `SetMinMaxValues`, `SetTexCoord`, `SetTexture`, `SetAtlas`, `SetVertexColor`, `SetTextColor` sowie `SetAlpha` und `SetDesaturated`. `secureget`, `securecallfunction` oder eine Fehlerbehandlung geben keinen lesbaren Klartext frei.

### Gezielt härten

| Pfad | Beobachtung | Änderung oder Prüfkriterium |
|---|---|---|
| [GuildActions.lua](../Modules/GuildActions.lua#L253) | Ohne nutzbare GUID werden Mitglieder in Zeile 268 durchlaufen und Felder wie `info.guid` in Zeile 293 gelesen. Ein erfolgreicher API-Aufruf garantiert keine lesbare Tabelle. | Vor der Iteration und vor dem ersten Feldzugriff sowohl direkte Ergebnisse als auch den Ausweichpfad prüfen. Bei Sperre vorhandene lesbare Basisdaten behalten und abhängige Aktion aussetzen. |
| [QuickJoin.lua](../Modules/QuickJoin.lua#L1317) | Der Test auf `searchResultID` benötigt selbst schon Tabellenzugriff. Auch der Vergleich von `censored` und ein Durchlauf über leere Resultate können gesperrt sein. | Tabelle zuerst prüfen, dann jedes benötigte Feld vor Vergleich oder Iteration. Keine gesperrten Werte in Diagnoseausgaben übernehmen. Nach Freigabe erneut auflösen. |
| [RaidFrameCallbacks.lua](../UI/RaidFrameCallbacks.lua#L929) | Der Ziehvorgang prüft `cls` und verwendet es als Schlüssel in `RAID_CLASS_COLORS`, auch im zweiten Pfad um Zeile 958. | Vor Bedingung, Tabellenzugriff und Namensaufbau Lesbarkeit prüfen. Bei unklarer Identität neutrale Farbe und sichere Beschriftung verwenden. Vorhandene Schutzpfade in [RaidFrame.lua](../Modules/RaidFrame.lua#L27) und [AutoRaidAssist.lua](../Modules/AutoRaidAssist.lua#L743) vergleichen. |

Für Gilde und Quick Join waren lesbare Kontrolltabellen erfolgreich. Simulierte gesperrte Tabellen mit `issecrettable` und Fehler bei Zugriff reproduzierten den verfrühten Zugriff. `SecretInChatMessagingLockdown` steht schon auf Live in `ClubDocumentation.lua` und `LFGListInfoDocumentation.lua`. Offen ist, ob der Client jeweils die ganze Tabelle oder nur einzelne Felder sperrt. `canaccesstable`, `issecrettable` und `BFL:IsSecret` je nach Verfügbarkeit und Art des Werts einsetzen. Keine neuen Sperren für alle Benutzer aus dem Negativtest ableiten.

`UnitClass`, `UnitIsGroupLeader` und `UnitIsGroupAssistant` hatten bereits bedingte Einschränkungen. 71601 verändert die Metadaten für die Weitergabe von Rückgaben. Eigene Gruppenmitglieder sind gewöhnlich ausgenommen. Bei gegnerischen PvP-Einheiten zusätzlich Namen aus `UnitFullName` und `UnitNameUnmodified` prüfen. Der Raid-Befund ist ein Prüfauftrag.

### Geschützte Tooltips und Text

[FrameAPITooltipDocumentation.lua](https://github.com/BigWigsMods/WoWUI/blob/63da0d977f6b5b37da058819de36571167a4ff17/AddOns/Blizzard_APIDocumentationGenerated/FrameAPITooltipDocumentation.lua) kennzeichnet `AddFontStrings`, `ClearPadding`, `SetMinimumWidth`, `SetPadding` und `SetText` als geschützt. Maßgeblich sind der konkrete Frame und der Aufrufkontext. Ein pauschales Abschalten aller Tooltips im Kampf ist nicht begründet. Prüfen bei [RAF](../BetterFriendlist_SocialViews/RAF.lua#L2376), [Table](../BetterFriendlist_TableView/TableView.lua#L1128), [Schnellfiltern](../BetterFriendlist_DeferredViews/FriendsUIRenderer.lua#L611), [Freunden](../BetterFriendlist_Interactions/Modules/FriendTooltip.lua#L1438) und [gemeinsamen Tooltips](../Utils/BFL_Tooltip.lua#L84).

Bei eingeschränkten Formatstrings können `string.format` und `SetFormattedText` laut PTR-Hinweisen eine Fehleranzeige liefern. Lokalisierte feste Formate verwenden. Auch Texturmarkierungen für lose Dateien in geschützten Strings können entfernt werden. Gewöhnliche BetterFriendlist-Icons und feste Texturen rechtfertigen keinen globalen Umbau.

**Ingame-Abnahme**

- [ ] Gilde, Quick Join und Gruppenbrowser vor, während und nach einer Einschränkung öffnen. Lesbare Grunddaten bleiben erhalten. Keine ungültige Aktion, kein Lua-Fehler, selbstständige Erholung nach Freigabe.
- [ ] In Gruppe und Raid Rollen und Leitung wechseln. Namen, Klassenfarben, Markierungen und Ziehvorschau nur dort prüfen, wo die Aktion zulässig ist. PvP-Kontext mit eingeschränkten Identitäten gesondert prüfen.
- [ ] RAF-, Tabellen-, Schnellfilter- und Freundes-Tooltips vor, im und nach Kampf überfahren. Auf blockierte Aktionen, fehlerhafte Texte, falsche Farben und ausbleibende Icons achten. Taint-Protokoll getrennt von Lua-Fehlern prüfen.

## T4 Paket und Ladegrenzen

[Die gesammelten Addon-Hinweise zu Build 71330](https://warcraft.wiki.gg/wiki/Patch_12.2.0/API_changes) nennen 16 KiB TOC-Metadaten und 64 Variablen je Addon sowie eine globale Obergrenze von 300 geladenen Benutzer-Addons. **500 bleibt eine unbestätigte Annahme.** Aus den exportierten Lua- und XML-Dateien lässt sich weder der endgültige Wert noch der Zählzeitpunkt von LoD-Addons belegen. `LoadLimitExceeded` ist angekündigt, die konkrete Rückgabe von `C_AddOns.LoadAddOn` im Fehlerfall muss im Client bestätigt werden.

| Auslieferung | Anzahl | Befund |
|---|---:|---|
| Hauptaddon und früh geladene Menu Bridge | 2 | Der bisherige frühe Menüpfad bleibt bestehen. |
| Bei Bedarf geladene Addons | 9 | BuiltinSkin, DeferredViews, DirectoryViews, ExternalSkins, Interactions, Settings, SocialViews, TableView und Tools. Jedes nennt BetterFriendlist direkt als Abhängigkeit. |
| Gesamt | 11 | Bei vollständiger Anrechnung rechnerisch 3,67 % von 300 oder 2,20 % von 500. Das ist keine Messung belegter Plätze beim Login. |

Die größte lokale TOC umfasst 4.388 Bytes, davon 22 mit `##` beginnende Zeilen mit zusammen 1.209 Bytes einschließlich lokaler Zeilenenden. Auch die anderen TOCs liegen weit unter den angekündigten Einzelgrenzen. Vor dem Tag das fertige Paket einschließlich ersetzter Versionsdaten gegenprüfen. Für die offenen 12.2-Arbeiten ist kein weiteres Subaddon erforderlich.

**Ladefehler.** [LoadOnDemandAddOn](../Core.lua#L1957) gibt den Fehlergrund weiter und meldet ihn bei gezieltem Öffnen. [Table View](../Modules/DeferredViews.lua#L44), [nachgeladene Ansichten](../Modules/DeferredViews.lua#L145), [Interaktionen](../Modules/Interactions.lua#L5), [Settings](../Modules/Settings.lua#L1071) und [Fenster](../Core.lua#L1991) nutzen die zentrale Ausgabe. Sie verwendet vorhandene Blizzard-Texte für fehlende oder deaktivierte Addons. Für das Ladelimit steht eine Übersetzung in allen elf Sprachen bereit. Doppelte Meldungen für denselben Begleiter im selben Frame werden unterdrückt. Eine fehlgeschlagene Anforderung verhindert keinen späteren Versuch.

**Ingame-Abnahme**

- [ ] Vollständiges Paket mit frischem Login prüfen. Tabelle, Einstellungen, Rechtsklick, soziale Ansichten, Tools und Skins einzeln und wiederholt öffnen. Anzahl installierter Addons getrennt von geladenen erfassen.
- [ ] In einem Testprofil einen optionalen Begleiter deaktivieren und die zugehörige Funktion aufrufen. Der Rest muss benutzbar bleiben. Nach Reaktivierung und Neuladen muss der Aufruf funktionieren.
- [ ] Ladefehler einschließlich unbekannter Gründe im Lua-Test simulieren. Bei einer tatsächlich erreichten Grenze Meldung und Rückgabewert dokumentieren. Ein deaktiviertes Addon belegt keinen Limitfehler.

## T5 Kontakte und Einladungen

**Rulesets.** [Blizzards FriendsListUtil.lua](https://github.com/BigWigsMods/WoWUI/blob/63da0d977f6b5b37da058819de36571167a4ff17/AddOns/Blizzard_FriendsFrame/Mainline/FriendsListUtil.lua#L126) wertet den Spielaccount aus. Die Datenstruktur gibt `true` als Standard an. Alte Clients liefern das Feld teilweise gar nicht. Das bisherige Verhalten für fehlende oder unlesbare Daten muss erhalten bleiben. Die BetterFriendlist-Auswahl in [FriendsList.lua](../Modules/FriendsList.lua#L2160) bei der Ausführung erneut mit dem tatsächlichen Ziel abgleichen.

**Zwei getrennte Bestätigungen.** Mit 71601 zeigt [Blizzard_AddFriend](https://github.com/BigWigsMods/WoWUI/blob/63da0d977f6b5b37da058819de36571167a4ff17/AddOns/Blizzard_AddFriend/AddFriendTemplates.lua#L3) bei `BATTLE_NET_FRIEND_UPGRADE_PROMPT_SHOW(targetName)` eine native Rückfrage. Nur dieser Dialog entscheidet über `C_BattleNet.SendTitleFriendUpgradeInvite()` und `CancelTitleFriendUpgradeInvite()` für die gerade ausstehende Anfrage. Das bestehende [Menü für Title Friends](../BetterFriendlist_Interactions/Modules/NativeMenuActions.lua#L1590) beginnt eine BattleTag-Anfrage per Account-ID. Die parameterlosen Funktionen sind dafür kein Ersatz. Für „Letzte Verbündete“ nutzt BetterFriendlist die separate Bestätigung mit GUID und vollständigem Namen aus [Etappe 2](#feature-liste).

**Ingame-Abnahme**

- [ ] Je einen kompatiblen und inkompatiblen Spielaccount prüfen, danach einen Kontakt mit gemischten Accounts und einen ohne gültiges Ziel. Status, ausgegrautes Menü, Grund und tatsächliche Auswahl müssen zusammenpassen. Fehlende Werte, andere Region und Wechsel bei offenem Menü separat abdecken.
- [ ] Auf Retail PTR2 und Forever PTR einen Battle.net-Kontakt mit Ruleset in Liste, Table, Tooltip und Broker vergleichen. Der Anzeigename darf nicht doppelt erscheinen. Bei Wechsel des Rulesets muss die Anzeige ohne Neuladen folgen. Zone separat prüfen, ebenso `%ruleset%`, Suche und Gruppen. Einen Kontakt ohne neuen Anzeigenamen zum Vergleich heranziehen.
- [ ] Anfragen aus dem eigenen Menü und aus dem Blizzard-Menü bis zur Rückfrage öffnen. Auf die korrekte Zielperson und genau eine aktive Rückfrage pro Vorgang achten. Abbruch, Escape und Zielwechsel prüfen. Kein automatischer Versand, kein zweiter Dialog aus BetterFriendlist. Bestätigung nur mit gewollter Testanfrage oder simuliert prüfen.
- [ ] Auf Retail PTR2 in „Letzte Verbündete“ einen geeigneten Online-Kontakt rechts anklicken. Die BattleTag-Anfrage muss genau eine Blizzard-Rückfrage mit dem richtigen Namen öffnen. Mit Escape abbrechen. Bei offenem Menü die Zeile wechseln oder aus der Liste entfernen. Ein veraltetes Ziel darf keine Rückfrage auslösen. Offline-Menü, vorhandenen Freund, fehlende Battle.net-Verbindung, Vorschau und eigenen Schutzmodus prüfen. Im nativen Ausweichmenü darf kein doppelter Eintrag erscheinen.
- [ ] Auf Forever PTR dieselben Ruleset-Fälle prüfen, ohne die neuen Retail-Dialogfunktionen vorauszusetzen. Auf Live und Classic die bisherigen Einladungswege kontrollieren.

## T6 Bedienung und Regressionen

- [x] **Kopierdialoge auf Retail PTR2.** Am 23.12.2026 blieb der Link in `/bfl discord` beim Tippen und Einfügen unverändert. Kopieren, Einfügen und Bearbeiten in „Create Group“ funktionierten mit beiden Dialogvarianten. Auf Retail Live funktionierte das Kopieren in die Suche.
- [ ] **Charakternamen auf Retail PTR2.** Im Freundesmenü einen Namen direkt und bei mehreren Charakteren über das Untermenü kopieren. Mit beiden Dialogvarianten Tippen und Einfügen prüfen. Der Name muss unverändert bleiben, Strg+C muss ihn kopieren und „Create Group“ danach wieder Eingaben annehmen.
- [ ] **Kopieren auf weiteren Clients.** Die bisherige Auswahl und das Kopieren auf Forever und Classic prüfen.
- [ ] **Einstellungen und Social-Taste.** Einstieg über `/bfl settings` und den [Menüeintrag](../BetterFriendlist.lua#L3826) öffnen. Native Social-Belegung mit BetterFriendlist an und aus testen. Im Kampf auf sicheres Aufschieben und anschließende einmalige Ausführung achten. Der angekündigte Blizzard-Fix für Settings-Taint ist kein Nachweis für eigene Frames.
- [ ] **Schrift und Skalierung.** `TextSizeManager` bündelt zusätzlich Änderungen nach `UI_SCALE_CHANGED` und `DISPLAY_SIZE_CHANGED`. Bei geöffnetem und zuvor geschlossenem Fenster die Auflösung, UI-Skalierung und Textgröße wechseln. In Liste, Tabelle, Anfragen, Who, RAF, Quick Join und „Letzte Verbündete“ Zeilenhöhe, Textbeschnitt, Scrollposition, Fokus und Skin kontrollieren.
- [ ] **Menüs und geschützte Klicks.** Native Menüs berücksichtigen weitere Klicks über Elternframes. `SecureUnitButton_OnClick` kann bei unbelegtem Modifikator die Standardaktion wählen. Der Raid-Proxy von BetterFriendlist nutzt `SecureActionButtonTemplate`. Rechtsklick mit und ohne Umschalt-, Strg- und Alt-Taste, Menü schließen, Wechsel zwischen nativer Raidzeile und Proxy sowie Rückkehr nach Kampf prüfen.
- [ ] **Who und Flüstern bei Chat-Sperre.** Der [3.2.8-Test auf Retail und Forever](#gemeinsame-ingame-abnahme) ist mit insgesamt 16 von 16 richtigen Zielen bestanden. Bei aktiver Chat-Sperre und nach Freigabe bleiben Zielwechsel, Chat-Eingabe und blockierte Aktionen zu prüfen. Keine Nachricht absenden.
- [ ] **Controller.** Bei vorhandener Hardware Fokus, Zurück, Scrollen und Aktionshinweise in Modern und Table durchgehen. Die Änderung der nativen Navigation ist allein kein Beleg für einen Fehler.
- [ ] **Native Aufrufe.** Nach der Änderung an `securecallfunction` die [Gildennachricht](../Utils/ClassicCompat.lua#L4508) und [RAF](../BetterFriendlist_SocialViews/RAF.lua#L126) prüfen. Anschließend eine native Aktion ausführen und auf Taint achten.

Bei jedem Befund Client und Build, Oberfläche, betroffene Einstellung, Kampfzustand, Aktion und erstes sichtbares Fehlverhalten festhalten. Für Anzeigewechsel innerhalb derselben Sitzung testen. Ein `/reload` ist sinnvoll, um gespeicherte Einstellungen und erneute Initialisierung zu kontrollieren.

## Priorisierung vom 24.12.

Stand im 3.3.0-Worktree für Forever 1.60.2.71567 und Retail 12.2.0.71601. Die folgenden Änderungen sind unabhängig von der früheren Ingame-Abnahme zu testen.

| Umgesetzt | Ingame prüfen |
|---|---|
| **Einladbar** in Retail und Forever | Im Filtermenü auswählen. Bei mehreren Spielaccounts reicht ein einladbarer Charakter. Liste und Broker vergleichen. Bereits gruppierte Charaktere und eine volle Gruppe prüfen. Beim Wechsel der Gruppenleitung muss die Anzeige nachziehen. Keine Einladung zum Test nötig. |
| **Ähnliche Namen** in Retail 12.2 | Unter Filter ein- und ausschalten. Einen Namen mit mindestens vier Buchstaben absichtlich falsch tippen. Reguläre Treffer einschließlich Notizen und Tags haben Vorrang. Schnellfilter und Tags bleiben aktiv. Verdeckte Kontonamen dürfen keine Vorschläge erzeugen. |

### Für später

| Priorität | Client und Idee | Nächster Schritt |
|---|---|---|
| 2 Sterne | **Forever 1.60.2 · Self-Found-Symbol** | In Gruppe und Raid bei lesbarem Unit-Token `C_PlayerInfo.IsUnitSelfFound(unit)` prüfen. Das Symbol `glues-characterSelect-icon-selfFound` aus der Charakterauswahl ingame auf Verfügbarkeit testen. Tooltip zu Handelsbeschränkungen, bei unbekanntem Status kein Symbol. |
| 2 Sterne | **Retail 12.2 · Housing-Besuchscodes** | Über „Häuser ansehen“ einen Code prüfen, Vorschau öffnen und erst nach Klick besuchen. Nur eine offene Anfrage zulassen, da die Antwort keinen Code enthält. |
| 2 Sterne | **Retail 12.2 · Controller-Hinweise** | In Modern und Table die tatsächliche Belegung anzeigen. Gerätewechsel, leere Belegungen und Tastatur testen. Keine globalen Bindings verändern. |
| 1 Stern | **Retail 12.2 · Mythic+ im Tooltip** | Zuerst eine Ergänzung bei fehlendem Raider.IO-Profil prüfen. Bei lesbarem Unit-Token Saisonwertung und beste Läufe anzeigen. Die neue `specID` gehört zum jeweiligen Lauf. Keine aktuelle Spezialisierung ableiten und keine doppelten Wertungen anzeigen. |

### Feedback aus dem Forever-Test von 3.3.0

- [x] **Farbauswahl für Smart Groups.** Unter „Groups & Filters > Order & colors“ lassen sich Name, Anzahl, Pfeil und Hintergrund getrennt einfärben.
- [x] **Changelog.** Der Entwurf verwendet die englischen Kategorien und Optionsnamen aus den Einstellungen. „Show your character“ enthält Beispiele für Retail, Classic und Forever.

## Feature-Liste

Die ersten drei Punkte gehören zu Etappe 2. Die ursprüngliche Reihenfolge bleibt für technische Verweise erhalten. Der aktuelle Stand steht in der [Priorisierung vom 24.12.](#priorisierung-vom-2412).

| Rang | Möglichkeit und Nutzen | Technische Grundlage und Grenzen |
|---|---|---|
| 1 | **Ruleset-Anzeigename** in Liste, Table, Tooltip und Broker, wenn Retail PTR2 oder Forever PTR ihn liefern. | Wie [Blizzard](https://github.com/BigWigsMods/WoWUI/blob/63da0d977f6b5b37da058819de36571167a4ff17/AddOns/Blizzard_FriendsFrame/Mainline/FriendsListUtil.lua#L408) bevorzugt [GetWoWAccountLocation](../Utils/ClassicCompat.lua#L2337) ein lesbares, nicht leeres `ruleSetDisplayName`. [Änderungsvergleich](../Modules/FriendsList.lua#L1023) und [kompakte Daten](../Modules/FriendsList.lua#L1095) behandeln nicht verfügbare Werte gleich. Realm und Rich Presence bleiben als Rückfall erhalten. Die Zone bleibt separat. Ein explizites `%ruleset%` hat Vorrang vor `%realm%` und dem automatischen Namenszusatz. Suche und bekannte Sortier-, Filter- und Gruppenschlüssel bleiben nutzbar. `superDistrictID` wird nicht herangezogen. |
| 2 | **BattleTag-Anfrage bei „Letzte Verbündete“** im eigenen Menü von Retail PTR2 zusätzlich zur Charakter- oder Title-Friend-Aktion. | [Menüeintrag](../BetterFriendlist_Interactions/Modules/NativeMenuActions.lua#L1120) und [Klick](../BetterFriendlist_Interactions/Modules/RecentAlliesView.lua#L1009) prüfen die Zeile und den aktuellen Datensatz, GUID, vollständigen Namen, Online-Status und Berechtigungen. Vorschau, Kiosk, Schutzmodus, vorhandene Freunde und laufende Anfragen sind ausgeschlossen. [Blizzards Ereignis](https://github.com/BigWigsMods/WoWUI/blob/63da0d977f6b5b37da058819de36571167a4ff17/AddOns/Blizzard_UnitPopupShared/UnitPopupSharedButtonMixins.lua#L3889) öffnet die native Bestätigung. Nur Blizzard sendet nach Zustimmung über `C_BattleNet.SendBattleTagFriendInviteToRecentAlly`. Im nativen Ausweichmenü ergänzt BetterFriendlist keine zweite BattleTag-Aktion. |
| 3 | **Schreibgeschützte Kopierfelder** für Links, BattleTags, Charakternamen und Freigabetexte auf Retail PTR2. | [ShowCopy](../BetterFriendlist_Interactions/Modules/Dialogs.lua#L290) verwendet `EditBox:SetReadOnly(true)`, wenn verfügbar. Das private Fenster und der native Popup-Slot erhalten Fokus und Textauswahl. Beim Schließen wird nur ein von BetterFriendlist gesetzter Schreibschutz aufgehoben. Im [Freundesmenü](../BetterFriendlist_Interactions/Modules/NativeMenuActions.lua#L44) gilt das auch für die Auswahl bei mehreren Charakteren. Auf Forever 1.60.2 und älteren Clients bleibt das bisherige Verhalten erhalten. |
| 4 | **Tippfehlertolerante Freundessuche** bei leerer Trefferliste, im Worktree umgesetzt. | `FuzzySearch.CreateMatcher` und `FuzzySearch.Contains` aus `Blizzard_FuzzySearch` nur bei verfügbarer Retail-API. Die reguläre Suche behält ihre sprachabhängige Normalisierung. Wegen der bytebasierten Berechnung nur Namen mit geeignetem Suchtext annähern. |
| 5 | **Native Controller-Hinweise** passend zur tatsächlichen Belegung in Modern und Table. | `\|KB<ACTION>\|k` und `GetGamePadButtonBindingNames` mit [Blizzards Markup](https://github.com/BigWigsMods/WoWUI/blob/63da0d977f6b5b37da058819de36571167a4ff17/AddOns/Blizzard_SharedXML/Shared/InputIcons/InputBindingNameMarkup.lua) erproben. `C_KeyBindings.SetBindingNameMarkup` nicht global überschreiben. `SetOverrideBindingSignal` ist geschützt. Gerätewechsel, Tastatur und unbelegte Tasten testen. |
| 6 | **Besuchscode öffnen** als freiwillige Ergänzung zu „Häuser ansehen“. | Den [HouseList-Proxy](../Modules/HouseListProxy.lua#L1) beibehalten. `C_Housing.IsVisitCodeValid` und `RequestVisitCodeInfo` vor einer Vorschau verwenden. `VISIT_CODE_INFO_RECEIVED` enthält keinen Anfragecode. Nur eine offene Anfrage zulassen und veraltete Antworten verwerfen. `VisitVisitCode` erst auf bewussten Klick. Keine automatische Speicherung oder Übertragung. |
| 7 | **Zusatzinformationen im Raid** für eingehende Wiederbelebung und gegebenenfalls Self-Found-Status. | `UnitHasIncomingResurrection` mit `INCOMING_RESURRECT_CHANGED` und `C_PlayerInfo.IsUnitSelfFound` nur bei vorhandenem, lesbarem Unit-Token. Keine Aussage über beliebige Offline-Freunde. Bei Wiederverwendung einer Zeile zurücksetzen. |
| 8 | **Mythic-Plus-Details im Tooltip** bei passenden Gruppenmitgliedern. | `C_PlayerInfo.GetPlayerMythicPlusRatingSummary(playerToken)` kann `runs[].specID` zu einem abgeschlossenen Lauf liefern. Nur auf Anfrage anzeigen, bei fehlenden Daten auslassen. Keine aktuelle Spezialisierung daraus ableiten. |
| 9 | **Bewusst ausgelöste Freigabe kleiner Daten** etwa einer Zeitzone, falls das gegenüber dem vorhandenen Kopieren und Einfügen einen Vorteil bringt. | Für SAY, YELL und eigene Kanäle die tatsächliche Unterstützung je Client prüfen. `C_ChatInfo.IsSendableAddonMessageType` prüft nur die Kanalart. `CHAT_MSG_ADDON` und `CHAT_MSG_ADDON_LOGGED` haben `senderGUID` als zehntes Payload-Feld. Kompatibilität, Zustimmung, Absender und Datenformat getrennt prüfen. Keine automatische Synchronisierung privater Daten. |
| 10 | **Optionale Anzeige der effektiven Gesundheit** im Raid, sofern die Funktion für die Gruppenverwaltung nützlich ist. | `GetEffectiveHealth`, `GetEffectiveHealthPercent` und `EvaluateEffectiveHealthPercent` am Heilungsvorhersage-Rechner liefern Daten für vorhandene Einheiten. Eingeschränkte Werte nur an dafür zugelassene Widgets übergeben. Keine eigene Auswertung gesperrter Werte. Aufwand und laufende Aktualisierungskosten vorab messen. |

Die Übernahme der nativen Maskierung gehört zur Fehlerbehebung. Als spätere Option kann die Oberfläche zusätzlich anzeigen, **welcher Schutz gerade wirksam ist**, ohne dabei den Klartext zu zeigen. Eine weitere eigene Maskierungsnummer ist überflüssig.

### Bewusst zurückgestellt

- **Housing.** `RequestShowcaseEntries` aus dem früheren PTR-Entwurf entfällt in 71601. Eine spätere Galerie müsste `RequestInitialShowcaseEntries`, `RequestAdditionalShowcaseEntries` und `SHOWCASE_APPEND_ENTRIES` berücksichtigen. Neue Deko-, Kauf-, Mehrfachauswahl-, Einfüge- und Gästebuchfunktionen haben keinen direkten Aufrufpfad in BetterFriendlist. [Blizzards PTR-Hinweise](https://us.forums.blizzard.com/en/wow/t/midnight-eclipse-ptr-development-notes/2437748) beschreiben die zeitweise eingeschränkte Verfügbarkeit des Gästebuchs.
- **Diagnose.** `C_ScriptErrors.Add(message, stack, locals)` und das Event `SCRIPT_ERROR` mit führendem `errorType` sind getrennte Verträge. `LUA_WARNING` ist entfallen. Kein aktueller direkter Nutzer der alten Form im geprüften Addon. Keine Erfassung fremder Fehler oder lokaler Variablen nötig.
- **Laden und Tastenbelegung.** Bei `[Bootstrap]` bleibt laut PTR-Hinweisen die private Addon-Tabelle beim vollständigen Laden erhalten. Ohne `BindingsFile` gilt weiter `Bindings.xml`. Weder ein neuer Bootstrap-Pfad noch `CreateFrameWithOptions` belegen für BetterFriendlist Zeit- oder Speichervorteile. Die getestete Ladefolge beibehalten.
- **Gespeicherte Daten.** Die im frühen Inventar beschriebene Direktive `PrivateSavedVariables` hat im geprüften PTR2-Export kein Anwendungsbeispiel. [BetterFriendlist.toc](../BetterFriendlist.toc#L10) verwendet die globale `BetterFriendlistDB`. Ein Wechsel würde eine gesondert abgesicherte Migration für vorhandene Profile, Integrationen und ältere Clients erfordern.
- **Weitere Unterschiede.** Bei Spell-Daten, Cooldown-Viewer einschließlich `SetLayoutData(data, autoReload)` mit Standard `false`, Aura-Schaltflächen, Bank, Handel, Auktionshaus, Shop, Haustieren, Ehre, Kurven und Zahlenabkürzung ergibt sich aus den geprüften Aufrufen kein zusätzlicher Pflichtumbau. Änderungen an `pcall`, `xpcall` und `table.removemulti` begründen keine allgemeine Überarbeitung der Fehlerbehandlung.
- **Stabile Kontakteinstiege.** Für Who, PartyInfo, SocialQueue, RecentAllies, LFGListInfo, GuildInfo, Club und RecruitAFriend wurde kein zusätzlicher zwingender Wechsel einer verwendeten Signatur festgestellt. `C_BattleNet.IsSelf` ist schon in der aktuellen Retail-Live-Referenz enthalten. Die genannten Client- und Schutztests bleiben erforderlich.

## Automatisierung

### Release-Prüfung von Etappe 3

Am 23.12.2026 wurden der vollständige Worktree einschließlich der fünf neuen Dateien und danach die Zusammenführung mit dem lokalen `main` jeweils in getrennten Git-Kopien geprüft. Nur der Prüfkandidat erhielt den datierten Eintrag für `3.3.0-beta1` und die synchronisierten Changelog-Dateien. Der Worktree behält `[DRAFT]`. Die beiden Prüfcommits existieren ausschließlich in den isolierten Kopien.

| Prüfung | Ergebnis |
|---|---|
| Offizielle Vorprüfung mit `BFL-CreateReleaseTag.ps1 -Version 3.3.0-beta1 -ValidateOnly` | Kandidat und Probemerge bestanden jeweils 73 von 73 Smoke-Tests. Keine neuen Warnungen und kein Tag. |
| PTR und Testwerkzeuge | 18 von 18 PTR-Tests. 15 Tests des Runners und im Probemerge zusätzlich acht Prüfungen der BigWigs-Quellen. |
| Lokalisierung | Elf Sprachen, Aktualitätsprüfung auch gegen `v3.2.8`, alle zehn Übersetzungen mit jeweils 2.442 Schlüsseln beim Sprachwechsel. |
| Synthetische Profile | 1.092 Prüfungen mit sieben frischen und 28 von 3.2.8 übernommenen Profilen. |
| Paket und Release-Text | 185 Lua- und 21 XML-Dateien geprüft. Alle 590 Dateien der isolierten ZIP-Installation stimmen mit dem datierten CleanCopy überein. Alle 13 öffentlichen Punkte passen in eine Discord-Nachricht. Kein Versand. |
| Probemerge | 13 Konflikte in Werkzeugen, Tests und Anleitung. Die BigWigs-Referenzen und die PTR-Prüfungen wurden zusammengeführt. Der Deployment-Test zum Notizassistenten berücksichtigt die Zuordnung zu Settings. Alle 590 ausgelieferten Dateien entsprechen nach Normalisierung der Zeilenenden dem Kandidaten. |

Die Konfliktauflösungen sind beim tatsächlichen Merge erneut abzugleichen. Die Ergebnisse des [Ingame-Kurztests](#gemeinsame-ingame-abnahme) gelten für den Stand von Etappe 2. Die hinzugekommenen Änderungen an Kontaktmenüs und Einladungen sowie der endgültige Release-Commit sind separat zu prüfen.

### Ergebnis von Etappe 2

Geprüft mit Retail PTR2 `12.2.0.71601` und Forever PTR `1.60.2.71567`. Der Abgleich aller neun lokalen Quellstände findet das optionale Ruleset-Feld auf beiden. Nur Retail PTR2 enthält die neue BattleTag-Anfrage und beide Methoden für den Schreibschutz. Die reguläre Suite behält ihre bisherigen Quellen. Der PTR-Lauf enthält auch portable Tests und überschneidet sich mit der regulären Suite.

| Prüfung | Ergebnis | Reichweite |
|---|---|---|
| [Rulesets](../tools/BFL-RulesetLocationSmoke.lua) und [Anzeige](../tools/BFL-ForeverLocationDisplaySmoke.lua) | 1.036 Prüfungen zur Zuordnung, 916 zur Anzeige und 30 zum Tooltip | Wechsel des Spielclients, alte Realm- und Statustexte, unbekannte Namen und Schutzstatus. Ein unverändert unlesbarer Name löst keine laufenden Aktualisierungen aus. Gemischte Platzhalter zeigen das Ruleset nur einmal. |
| [Table](../tools/BFL-TableModernSmoke.lua) | 215 Prüfungen | Die vorhandene Realm-Spalte auf Retail und die Ruleset-Spalte auf Forever berücksichtigen den Anzeigenamen. Eine veraltete Forever-Zone wird nach einem Projektwechsel verworfen. |
| [Letzte Verbündete](../tools/BFL-PTRForeverSmoke.lua) | 256 Prüfungen im regulären Lauf, 266 mit PTR2 | Der PTR-Lauf führt Blizzards Dialogcode für Öffnen, Abbrechen und Bestätigen aus. Der Versand ist simuliert. Abgedeckt sind auch veraltete Zeilen und eine bereits offene Rückfrage. |
| [Kopierdialoge](../tools/BFL-CopyDialogSmoke.lua) | 121 Prüfungen einschließlich Uhrzeit und Freigabe | Private und native Dialoge mit und ohne Schreibschutz, Auswahl, Tastaturpfade und Wiederverwendung. Die echte Zwischenablage bleibt ein Ingame-Test. |

**Gesamtprüfung.** `BFL-ReadyForQA.ps1` bestand mit 73 von 73 Smoke-Tests. Der zusätzliche PTR-Lauf bestand mit 18 von 18 Tests. Der Runner bestand alle 15 Python-Tests. Paket und Lokalisierung für elf Sprachen sind geprüft. Die zehn Übersetzungen enthalten jeweils 2.442 Schlüssel ohne Laufzeit-Rückfall. Alle 63 gegenüber dem Ausgangscommit geänderten oder neuen Lua-Dateien bestanden die Syntaxprüfung. Zwei unveränderte Debug-Ausgaben erhielten im Warnungsvergleich ihre neuen Zeilennummern. Keine neuen Warnungen.

**Kontrollmessung mit Lua-Testdaten.** Gegenüber Etappe 1 lösten zehn Vergleiche von jeweils 100 unveränderten Kontakten pro Durchlauf keine weitere Darstellung aus. Sechs Durchläufe je Stand und Variante in der Reihenfolge A–B–B–A ergaben für den Speicherzuwachs beim Listenaufbau im Median rund 1,6 KiB zusätzlich bei 100 gefüllten Feldern. Ohne das Feld blieb der Median auf 0,1 KiB gerundet gleich. Die Messung verwendet die simulierten Konten aus [FriendsListStartupSmoke](../tools/BFL-FriendsListStartupSmoke.lua). Sie erlaubt keine Aussage über die Loginzeit in WoW.

**Darstellung und Installation.** Die Simulatoransichten für die Freundesliste und „Letzte Verbündete“ sind bei 410 und 380 Pixeln jeweils bildgleich mit Etappe 1. Diese Ansichten prüfen die Grunddarstellung, nicht die native Bestätigung oder das echte Kopieren. Der CleanCopy auf allen zehn Clientpfaden stimmt per SHA-256 mit jeweils 590 Dateien in elf Addon-Ordnern überein. Die Anzahl bleibt bei neun LoD-Addons.

### Ergebnis von Etappe 1

| Prüfung | Ergebnis | Reichweite |
|---|---|---|
| `tools/BFL-ReadyForQA.ps1` | 73 von 73 Smoke-Tests bestanden. Keine neuen Warnungen. | Paket, Änderungen, Lokalisierung, statische Prüfung und reguläre Suite |
| `tools/BFL-SmokeCheck.ps1 -Mode PTR` | 14 von 14 bestanden | Zusätzlicher Durchlauf gegen lokale BigWigsMods-Referenzen mit Retail PTR2 und Forever PTR. Einige Tests überschneiden sich mit der regulären Suite. |
| [Tooltip](../tools/BFL-TitleFriendTooltipSmoke.lua) | 261 Prüfungen für 71601 und jeweils 266 auf acht weiteren Quellständen | Native Vorlagen mit simulierten Widgets |
| [Maskierung](../tools/BFL-NameMaskingSmoke.lua) | 224 Prüfungen einschließlich gemeinsamer Testdaten | Eigener BattleTag, Kontaktanzeigen, CVar-Wechsel, Sortierung und RAF. Ergänzende Menütests prüfen die Zielidentität und das Umschalten zwischen Menüöffnung und Klick. |
| [Zugriffsschutz](../tools/BFL-SocialRestrictionSmoke.lua) | Vorher 8 von 30, danach 30 von 30 | Lesbare, gesperrte und wieder zugängliche Testdaten für Gilde, Quick Join und Raid |
| [Fenster und Begleiter](../tools/BFL-WindowCompanionSmoke.lua) | 623 Prüfungen | Fehlergründe, stille Hintergrundpfade und erneutes Laden mit einmaliger Initialisierung |
| [Rulesets](../tools/BFL-RulesetInviteUISmoke.lua) | 432 Prüfungen im PTR-Lauf | Kompatibel, inkompatibel und fehlendes Feld. Keine echten Einladungen. |
| Simulatorvergleich mit 59523ff | Liste und Anfragen bei 410 und 380 Pixeln Breite | Beide Listenaufnahmen pixelgleich. In den Anfragen ändern sich nur die Zeittexte. Zwölf sichtbare Beschriftungen und Bedienelemente pro Breite haben unveränderte Geometrie. Die Referenz zeigt bereits CJK-Platzhalter und abweichende Texturen. |
| CleanCopy | 10 Clientpfade mit jeweils 590 Dateien in 11 Addon-Ordnern | Vollständiger SHA-256-Abgleich gegen die Worktree-Dateien einschließlich beider Changelog-Dateien. Kein zusätzliches LoD-Addon. |

Der [PTR-Modus](../tools/bfl_smoke.py) behält die regulären Quellstände für den Standardlauf bei. [BFL-SmokeAddOns.lua](../tools/BFL-SmokeAddOns.lua) löst beide AddOns-Verzeichnisse auf. Die Widget-Prüfung berücksichtigt `FileAsset` und den neuen Ort der Checkbox-Vorlage. Unbekannte Typen bleiben Fehler. Der Simulator ruft den Vorschauhandler der ausdrücklich geladenen DevTools auf. Das normale Paket bleibt frei von Testbefehlen und DevTools.

Nach Codeänderungen die reguläre Paket-, Änderungs-, Lokalisierungs- und QA-Prüfung für den **neuen** Stand gemäß [Deployment und Release](DEPLOYMENT_TESTING.md#release-candidate-flow) durchführen. Die PTR-Erweiterung parallel zu den bisherigen Live- und Classic-Prüfungen laufen lassen. Frühere Freigaben eines anderen Commits gelten dafür nicht.

## Quellstände und Inventar

Für [Retail Live 71586](https://github.com/BigWigsMods/WoWUI/commit/b47b203e3b2662c0ad4a6b2dfc55715be4f78c80), [Retail PTR2 71601](https://github.com/BigWigsMods/WoWUI/commit/63da0d977f6b5b37da058819de36571167a4ff17) und Forever PTR stimmten lokale Referenz und geprüfter Upstream überein. Der Zweig `ptr` steht noch auf 12.1.7. Für 12.2 zählt `ptr2`. Die Historie beginnt mit demselben Build 71263 wie beim ursprünglichen Inventar. Die folgenden IDs gehören zum Export von BigWigsMods. Andere Mirrors können für denselben Build andere Git-IDs führen.

### Vergleich der generierten API-Dokumentation

| Von → bis | Neu | Geändert | Entfallen | Gesamt | Dateien |
|---|---:|---:|---:|---:|---:|
| **Retail Live 71586 → PTR2 71601** | **216** | **295** | **48** | **559** | **114** |
| 71263 → 71269 | 175 | 113 | 45 | 333 | 72 |
| 71269 → 71330 | 12 | 15 | 2 | 29 | 19 |
| 71330 → 71371 | 0 | 0 | 0 | 0 | 0 |
| 71371 → 71509 | 18 | 22 | 2 | 42 | 19 |
| 71509 → 71543 | 0 | 0 | 0 | 0 | 0 |
| 71543 → 71569 | 0 | 0 | 0 | 0 | 0 |
| 71569 → 71601 | 19 | 221 | 5 | 245 | 55 |
| **Seit dem Nachtrag 71509 → 71601** | **19** | **221** | **5** | **245** | **55** |
| 71263 → 71330 kumulativ | 187 | 123 | 47 | 357 | 79 |
| 71263 → 71509 kumulativ | 203 | 139 | 47 | 389 | 88 |
| **71263 → 71601 kumulativ** | **218** | **297** | **48** | **563** | **115** |

Gegenüber dem aktuellen Live-Build betreffen die 559 Einträge 383 Funktionen, 97 Tabellen oder Aufzählungen, 78 Events und ein Prädikat. Der vollständige UI-Quellvergleich von [71509](https://github.com/BigWigsMods/WoWUI/commit/d256466948d37181adc9eb3e87218398b48e7bc9) bis 71601 umfasst 158 Dateien. Die automatische Suche meldete 24 mögliche Berührungspunkte. Namensgleichheiten wie `Evaluate` oder `IsActive` benötigen eine Prüfung von Besitzer und Aufrufpfad. Die Zahl der Deklarationen ist keine Fehlerzahl.

**Methode für die nächste Aktualisierung**

1. Die neuen Build-IDs von Retail Live und PTR2 prüfen. Die historische Basis `71263 / 9676992` beibehalten. Bisherige PTR2-Folge in zeitlicher Reihenfolge ist `71269 / f65ad1b`, `71330 / 791d304`, `71371 / 7eedd95`, `71509 / d256466`, `71543 / d936c70`, `71569 / aed801a` und `71601 / 63da0d9`.
2. In `Blizzard_APIDocumentationGenerated/*.lua` nach Datei, Abschnitt und Deklarationsname vergleichen. Abschnitte sind `Functions`, `Events`, `Tables` und `Predicates`. Deklarationstext einschließlich Dokumentation und Schutzmetadaten mit vereinheitlichten Zeilenenden vergleichen. Verschiebungen können als Abgang und Zugang erscheinen. Zwischenstände getrennt betrachten, kumulative Zahlen direkt aus den Endpunkten bilden.
3. Das [CSV-Inventar](WOW_12_2_0_API_INVENTORY.csv) enthält über alle Vergleiche 570 verschiedene Einträge. Leere Vergleichsfelder bedeuten keine Differenz für dieses Paar. Die Namensspalten fassen veränderte Eigenschaften zusammen. Die Zeilenangaben verweisen auf die Deklaration im jeweiligen Export. Trennzeichen ist das Semikolon, Kodierung UTF-8.
4. Die Fundorte beruhen auf einer Wortsuche nach Name und Event-Literal in 193 über die Paketprüfsummen abgeglichenen Lua- und XML-Dateien ohne Bibliotheken und Übersetzungen. Bis zu fünf Stellen pro Eintrag sind aufgeführt. Keiner der 48 Abgänge gegenüber Live hat einen direkten Namenstreffer. Aliase wie `BNSetCustomMessage`, Tabellenfelder, indirekte Aufrufe, vorgegebene Widgets und Engine-Regeln benötigen den manuellen Vergleich zusätzlich.
5. Native Lua- und XML-Dateien, die [Addon-Hinweise](https://warcraft.wiki.gg/wiki/Patch_12.2.0/API_changes) und [Blizzards Entwicklungsnotizen](https://us.forums.blizzard.com/en/wow/t/midnight-eclipse-ptr-development-notes/2437748) zusätzlich einbeziehen. Auch Builds ohne geänderte Deklarationen können andere Vorlagen oder Menüpfade haben.

### Client-Abdeckung

Die Tabelle beschreibt den **Export**. Ob ein Feld für einen echten Kontakt gefüllt, lesbar und verwendbar ist, muss der jeweilige Client zeigen.

| Referenz | Build | Ruleset-Felder und numerischer Maskierungshelfer | Broadcast-Setter im API-Export | Relevante Besonderheit |
|---|---|---|---|---|
| Retail Live | 12.1.7.71586 | fehlen | vorhanden | Bisherige Vorlagen, eigene Maskierungs-CVar schon vorhanden |
| Retail PTR | 12.1.7.71238 | fehlen | vorhanden | Kein 12.2-Build |
| Retail PTR2 | 12.2.0.71601 | vorhanden | fehlt | Neue Dialoge, SecretCapability, FileAsset, SetReadOnly und Controller-Helfer |
| Forever Live | 1.60.1.71619 | fehlen | vorhanden | Der [lokale Export 71619](https://github.com/BigWigsMods/WoWUI/commit/afd2182d22515a2627318a7c084615a0b0990571) ändert gegenüber 71542 nur `Blizzard_SettingsDefinitions_Shared/Network.lua`. |
| Forever PTR | 1.60.2.71567 | vorhanden | vorhanden | Ebenfalls `IsSendableAddonMessageType`, weiterhin ohne die beiden neuen Retail-Einladungsfunktionen |
| Classic Anniversary | 2.5.6.71321 | fehlen | vorhanden | Keine neuen Retail-Funktionen voraussetzen |
| Classic Era | 1.15.9.71313 | fehlen | vorhanden | Vorhandene Liste, Tooltips und Menüs prüfen |
| Classic | 5.5.4.71317 | fehlen | vorhanden | Vorhandene Liste, Tooltips und Menüs prüfen |
| Classic PTR | 5.5.4.67849 | fehlen | vorhanden | Ältere Referenz, kein Ersatz für aktuelles Classic Live |

Bei gemeinsam genutzten Änderungen auf Retail Live, Forever und den unterstützten Classic-Varianten Login, Freundesliste, Hover, Menü, Einstellungen und verfügbare Social-Aktionen prüfen. Verfügbarkeit einzelner Fähigkeiten über die bestehenden BetterFriendlist-Kompatibilitätswege bestimmen. Die Ergebnisse dieses Abgleichs stammen aus Quellen, Paketdaten und lokalen Lua-Tests. Ingame-Verhalten, Taint, Controller und serverseitige Aktionen sind offen.
