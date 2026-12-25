# Ziel 3 – Stabilität und Update-Sicherheit von BetterFriendlist 3.3.0

## Ziel und Vergleichsstände

Ermittle vor dem ersten gemeinsamen Ingame-Test, wo beim Wechsel von 3.2.9 auf 3.3.0 Daten verloren gehen, unerwartete Aktionen entstehen oder zentrale Funktionen ausfallen könnten. Führe die vier Arbeitspakete A bis D eigenständig durch. Reproduziere Befunde, priorisiere sie und nenne jeweils die kleinste sinnvolle Korrektur. Das Ergebnis ist ein Audit mit Testnachweisen. Die Umsetzung von Produktkorrekturen folgt nach gesonderter Entscheidung.

- Worktree `C:\Users\hofer\Documents\BFL\worktrees\BetterFriendlist\3-3-0\BetterFriendlist`, Branch `codex/3.3.0`.
- Ausgangsversion `v3.2.9`, Commit `753be4c24e7c2decf9625fc206dffba9ca206b32`.
- Für den Ingame-Test bereitgestellter Stand `3.3.0-beta1`, Commit `32838f486b9aab2105c9add31ce94a3520abacc5`.
- Vergleiche den gesamten Versionssprung. Beziehe auch Änderungen vor den letzten drei Commits ein. Nutze den Bericht `docs/perf330-ziel2/Audit.html`, sofern lokal vorhanden, für bekannte Grenzen und offene Live-Prüfungen.

## Arbeitsweise und Grenzen

1. Wechsle bei abweichendem Startverzeichnis zum genannten Worktree. Prüfe zuerst Pfad, Branch, HEAD, Status, Index und beide Git-Objekte. Lies die geltende AGENTS.md und die projektrelevanten Skills. Dokumentiere Abweichungen. Nutze für die Messung isolierte Kopien der beiden festgelegten Commits aus dem lokalen Git-Bestand. Lasse zwischenzeitliche Änderungen unberührt. Keine Branchwechsel, Resets, Stashes, Änderungen am Index oder neuen Git-Worktrees.
2. Erzeuge Testdaten ausschließlich synthetisch. Keine persönlichen SavedVariables, Backups, Kontaktdaten oder privaten Logs lesen. Keine echten APIs für soziale Aktionen aufrufen. Simuliere Einladungen, Nachrichten, Notizänderungen, Blockieren, Entfernen und Synchronisation mit protokollierenden Testdoubles. Keine Bedienung oder Instrumentierung eines WoW-Clients. Keine Installation oder Änderung fremder Addons.
3. Bewahre den deployten Teststand und die bisherigen Audits unverändert. Keine Änderungen an Produktcode, vorhandenen Tests, Konfiguration, Versionsnummern oder Changelogs. Keine Deployments, Commits, Pushes, Tags, Releases oder externen Nachrichten. Gib bei kritischen Befunden früh Bescheid und arbeite die übrigen unabhängigen Prüfungen weiter ab.
4. Schreibe neue Prüfskripte, synthetische Beispiele, Protokolle und Ergebnisse ausschließlich unter `docs/stability330-ziel3/`. Erhalte diese README. Lege entpackte Quellstände, Simulator-Staging und ausführbare Lua-Kopien außerhalb der rekursiven Projektprüfung in separaten temporären Diagnoseordnern ab. Sichere reproduzierbare Testquellen bei Bedarf als ZIP im Ergebnisordner. Führe Werkzeuge, die Dateien automatisch verändern können, nur an isolierten Kopien aus.
5. Prüfe Retail, Forever sowie Classic Era, Anniversary/TBC, Wrath, Cataclysm und MoP entsprechend den unterstützten Pfaden. Berücksichtige Modern, Legacy und Table View, soweit verfügbar. Verwende lokale Blizzard-Quellen für native Verträge. Nenne verfügbare Builds und unterscheide echte Quellprüfungen, simulierte Client-Flags und offene Live-Fragen.
6. Berichte nach jedem Paket kurz über Abdeckung, bestätigte Befunde und verbleibende Unsicherheit. Nutze vorhandene Tests als Ausgangspunkt und ergänze fehlende Fälle. Ein bloßer erneuter Lauf der vorhandenen Tests reicht für dieses Ziel nicht aus.

## A – P0 · Update und Datenintegrität

- Verfolge Initialisierung, Standardwerte, Migrationen, gespeicherte Profile und Import/Export, insbesondere in `Modules/Database.lua` und den Einstellungsmodulen. Unterscheide Änderungen beim normalen Login von explizit ausgelösten Importen und Rücksetzungen.
- Erzeuge mit der Logik aus 3.2.9 realistische synthetische Bestände. Prüfe mindestens eine Neuinstallation, ein unverändertes Standardprofil, ein stark angepasstes Profil, mehrere Profile mit abweichenden Einstellungen und einen älteren bereits teilweise migrierten Bestand. Dokumentiere, welche Daten 3.2.9 tatsächlich erzeugen konnte. Teste neue Felder aus 3.3.0 separat.
- Vergleiche pro Fall den Zustand vor dem Update, nach dem ersten Start mit 3.3.0 und nach zwei weiteren simulierten Neuladungen mit neuem Lua-Zustand. Schließe Profilwechsel, Export und erneuten Import ein. Prüfe, dass einmalige Migrationen nicht wiederholt werden und bewusste Abwahlen erhalten bleiben. Erkläre erlaubte Änderungen an Versionen, Standardwerten und flüchtigen Feldern.
- Vergleiche Identitäten und Inhalt von Gruppen, Mehrfachzuordnungen, Tags, Spitznamen, privaten Notizen, Favoriten, Sortierketten, QuickFiltern, Sichtbarkeit, Fensterpositionen, StreamerMode und Sync-Einstellungen. Prüfe auch Title Friends sowie gleichnamige Charaktere verschiedener Realms.
- Erstelle in 3.3.0 verschachtelte Filter und Smart Groups. Prüfe Speichern, Verwerfen, Umbenennen, Entfernen, ausgeblendete Filter, Beta-Funktionen aus/an und den Wechsel der Ansichten. Vergleiche sichtbare Kontakte, Reihenfolge, Trefferzahlen und manuelle Zuordnungen mit einem unabhängig festgelegten Sollzustand.
- Prüfe bei 500 und 600 synthetischen Battle.net-Kontakten zusätzlich, ob nach Migration und Neuladen Kontakte fehlen, doppelt gezählt oder falsch zugeordnet werden. Unterscheide gewollte Mehrfachanzeige von echten Duplikaten.

## B – P0 · Taint, geschützte Aktionen und Datenschutz

- Verfolge kritische Aufrufpfade von der Benutzerinteraktion bis zur nativen Funktion. Prüfe Menübrücke, Rechtsklick, Flüstern, Einladungen, Mehrfachauswahl, Ignorieren, Entfernen, Raid- und Gildenaktionen, Quick Join, Notizen und Global Sync. Beziehe Hooks, Keybindings, verzögerte Callbacks und nachgeladene Module ein.
- Gleiche geschützte Funktionen und Ereignisse mit den vorhandenen Blizzard-Quellen ab. Prüfe Combat-Lockdown, gesperrten Chat, fehlende Berechtigungen, Secret Values, maskierte Namen sowie fehlende oder eingeschränkte API-Antworten. Prüfe insbesondere Vergleiche, Verkettungen, Tabellenzugriffe, Formatierung und Protokollierung vor der Lesbarkeitsprüfung.
- Simuliere Identitätswechsel, verschobene Indizes, entfernte Kontakte und einen Ansichtswechsel zwischen Auswahl und Bestätigung. Bei unklarer Identität darf keine Aktion für einen anderen Kontakt entstehen. Native Bestätigungen, Abbruch und Benutzerentscheidung müssen erhalten bleiben.
- Nutze eindeutig erkennbare synthetische Testwerte. Kontrolliere deren Sichtbarkeit bei StreamerMode aus/an, nativer Maskierung und einem Wechsel bei bereits geöffneten Ansichten. Berücksichtige Suche, Vorschläge, QuickFilter, Smart Groups, Tooltips, Broker, Vorschau, Menüs und Zwischenspeicher. Unterscheide beabsichtigte Speicherung von unerwarteter Offenlegung.
- Bewerte mögliche Taint-Pfade anhand konkreter Aufrufer und Schutzbedingungen. Offline-Tests können die echte Ausführung geschützter Aktionen und Taint-Freiheit im Client nicht belegen.

## C – P1 · Kompatibilität mit anderen Addons

- Inventarisiere tatsächliche Integrationen anhand von TOCs, optionalen Abhängigkeiten, Skins, Hooks und API-Abfragen. Priorisiere ElvUI, EllesmereUI, MSUF, Global Ignore List und EnhanceQoL sowie Namens-, Farb-, Broker- und Menüintegrationen, soweit angebunden.
- Prüfe je relevanter Schnittstelle den Betrieb ohne Partner, mit verfügbarer Schnittstelle, bei später Ladereihenfolge und mit fehlenden oder veralteten Methoden. Vergleiche den Start mit deaktivierten und mit aktivierten optionalen BFL-Modulen. Nutze lokal verfügbare Quellverträge oder dokumentierte Testdoubles und kennzeichne ihre Grenzen.
- Prüfe gezielt Global Ignore List zusammen mit EnhanceQoL, konkurrierende Menüeinträge, mehrere Skin-Anbieter sowie Namensänderungen mit aktiver Maskierung. Achte auf doppelte Hooks, verlorene Klicks, rekursive Aufrufe, nicht wiederhergestellte Darstellung und Fehler bei mehrfacher Initialisierung.
- Ergebnis ist eine Matrix je Integration mit getestetem Szenario, beobachtetem Verhalten, Fallback, Nachweis und offenem Ingame-Test. Ein erfolgreicher Mock belegt nur den geprüften Schnittstellenvertrag.

## D – P1 · Fehlerfälle und Wiederherstellung

- Injiziere gezielt fehlende Felder, falsche Typen, verwaiste IDs, doppelte Einträge, ungültige Gruppen- und Sortierreferenzen, beschädigte Regelbäume, abgebrochene Importe und unvollständige Profildaten. Begrenze künstliche Extremfälle und kennzeichne, ob sie durch normale Benutzung entstehen können.
- Simuliere verzögerte, leere und wechselnde Battle.net-Antworten, mehrere GameAccounts, gleichzeitige Status- und Notizänderungen, Ereignisse während laufender Scans sowie Schließen und Wiederöffnen während eines Retry. Prüfe den Übergang innerhalb und außerhalb der 15-Sekunden-Grenze.
- Prüfe bei kleinen und großen Listen die neuen schnellen Pfade gegen einen vollständigen Neuaufbau derselben Daten. Berücksichtige das Aufheben einer Auswahl, offene Menüs, abgebrochene Bearbeitungen, deaktivierten Sync und geänderte Datenschutzoptionen während eines Timers.
- Kontrolliere nach jedem Fehler auch die Rückkehr zum Normalbetrieb. Achte auf verlorene Daten, veraltete Anzeigen, dauerhafte Sperren, Endlosschleifen, wiederkehrende Timer und unbeabsichtigte Schreibvorgänge. Dokumentiere den kleinsten reproduzierbaren Ablauf.

## Bewertung, Nachweise und Abschluss

Nutze bestehende Projekttests, insbesondere für Profile, QuickFilter-Entwürfe, Social UX, Tags, Auswahl, Kompatibilität, Maskierung und Listenstart. Führe die vollständige Projekt-QA mit `tools/BFL-ReadyForQA.ps1 -DeployClient none` in einer isolierten, dafür geeigneten Kopie des Kandidaten aus oder verwende nachweislich identische, bereits bestandene Ergebnisse gemäß AGENTS.md. Führe die neuen Prüfungen in jedem Fall aus. Dokumentiere Befehle, Versionen, Testdaten, Seeds, Soll- und Ist-Ergebnisse, Wiederholungen und Grenzen. Vergleiche auffällige Fälle mit der Ausgangsversion, soweit die Funktion dort existierte.

Trenne die Reihenfolge der Arbeitspakete vom Schweregrad einzelner Befunde.

- **P0** – Datenverlust, ungewollte soziale Aktion, erhebliche Offenlegung privater Inhalte oder Startausfall.
- **P1** – Wesentliche Kernfunktion gestört oder wiederkehrende falsche Ergebnisse ohne sicheren Ausweg.
- **P2** – Begrenzter Fehler mit praktikabler Umgehung.
- **P3** – Kleine Auffälligkeit oder Verbesserung ohne unmittelbare Funktionsgefährdung.

Ordne jedem Befund eine ID, Schweregrad, Belegstatus, betroffenen Client und Ansicht, Auslöser, Soll/Ist, reproduzierbare Schritte, Quellstelle mit Zeile und Commit, Auswirkung, Korrekturvorschlag und passenden Regressionstest zu. Unterscheide neu eingeführte Fehler, bereits bestehende Probleme und ungeklärte Herkunft. Prüfe P0/P1 nochmals unabhängig vom ersten Testaufbau. Weise Vermutungen und ausschließlich live prüfbare Risiken getrennt aus. Melde ausdrücklich, wenn keine bestätigten Fehler einer Kategorie vorliegen.

Erstelle unter `docs/stability330-ziel3/` folgende Ergebnisse.

1. **Audit.html** – deutschsprachiger, lokal ohne externe Dienste lesbarer Bericht mit Kurzfassung, Abdeckungsmatrix, priorisierten Befunden, Belegen, Einschränkungen und Empfehlung zur Test- und Release-Reife.
2. **Nachweise** – reproduzierbare synthetische Testfälle, Ausführungsanleitung, Protokolle und Prüfsummen der relevanten Eingaben. Verlinke sie relativ aus dem Bericht und prüfe die Links.
3. **Ingame-Checkliste im Bericht** – kurze, priorisierte manuelle Schritte mit Client, Voraussetzungen, erwarteter Beobachtung und Abbruchkriterien. Beginne mit sicherem Erststart und Profilerhalt. Trenne spätere Combat-, Taint-, Datenschutz- und Addon-Kombinationstests. Vermeide Aktionen gegenüber unbeteiligten Spielern. Die ausführliche interaktive Testverwaltung bleibt ein eigenes Folgeprojekt.

Schließe erst ab, wenn A bis D bearbeitet, alle realisierbaren Offline-Prüfungen ausgeführt und die Ergebnisse nachvollziehbar bewertet sind. Ein reproduzierter Produktfehler ist ein Ergebnis des Audits. Dokumentiere echte Blocker und verbleibende Live-Lücken präzise. Prüfe abschließend mit Git und Dateivergleichen, dass der Ausgangsstand, der Index, die alten Berichte und parallele Arbeiten erhalten sind. Nenne im Abschlussbericht die wichtigsten Risiken, die zuerst empfohlenen Maßnahmen, den Link zu Audit.html und die nächsten manuellen Schritte.
