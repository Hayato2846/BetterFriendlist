# Ziel 2 – Performance-Optimierung für BetterFriendlist 3.3.0

## Auftrag und Grenzen

Optimiere CPU-Aufwand, Speicherverbrauch, Reaktionsfähigkeit und Skalierung des Addons, insbesondere mit 500 bis 600 Battle.net-Freunden. Arbeite die Pakete A bis F eigenständig in dieser Reihenfolge ab. Berichte regelmäßig über Fortschritte, abgeschlossene Pakete, relevante Erkenntnisse und Hindernisse.

- Arbeite ausschließlich im bestehenden Worktree `C:\Users\hofer\Documents\BFL\worktrees\BetterFriendlist\3-3-0\BetterFriendlist` auf `codex/3.3.0`. Prüfe vor dem ersten Eingriff Pfad, Branch, Status und vorhandene Änderungen. Bei abweichendem Startverzeichnis wechsle zum angegebenen Worktree.
- Lies die geltende AGENTS.md und beachte die Architektur-, UX-, Performance-, Datenschutz-, Lokalisierungs- und Kompatibilitätsvorgaben. Erhalte sämtliche vorhandenen und parallel entstehenden Änderungen, auch uncommittete und ungetrackte Dateien.
- Nutze ausschließlich synthetische Kontakte. Keine persönlichen SavedVariables, keine echten sozialen Interaktionen, keine Live-Aktionen und kein Deployment. Keine Commits, Pushes, Tags, Releases, Veröffentlichungen oder Versionsänderungen.
- Keine neuen Benutzerfunktionen, unnötigen Abhängigkeiten, Architekturumbauten oder SavedVariables-Migrationen. Erhalte alle Benutzerpräferenzen. Beachte Blizzard-Sicherheitsmechanismen, geschützte Aktionen, Secret Values, StreamerMode und Taint.
- Datenkorrektheit, Aktualität, Stabilität und Bedienbarkeit haben Vorrang. Vermeide zusätzliche dauerhafte Hintergrundlast und unbegrenzte Caches. Prüfe, ob Kosten auf Login, Erstnutzung, andere Ansichten oder kleine Listen verlagert werden.
- Implementiere alle sicher umsetzbaren, messbar sinnvollen Verbesserungen. Setze keine willkürlichen Zeitgrenzen oder Einsparquoten. Überarbeite oder entferne ausschließlich eigene Änderungen, die keinen reproduzierbaren Vorteil liefern oder ein unverhältnismäßiges Risiko erzeugen. Dokumentiere die Entscheidung pro Befund.

## A – Messgrundlage und Regressionstests

1. Lies den vollständigen Bericht `docs/perf330/Audit.html`, die Ergebnisse in `docs/perf330/clean/` und `docs/perf330/repeat/`, die Manifeste und `docs/perf330/werkzeuge.json`. Prüfe die vorhandenen Werkzeuge anhand von `tools/stress/README.md`, `tools/BFL-Stress.lua`, `tools/bfl_stress.py`, `tools/bfl_stress_verify.py`, `tools/BFL-PerformanceSmoke.lua` und `tools/bfl_performance.py`.
2. Erhalte das gesamte Verzeichnis `docs/perf330/` unverändert. Prüfe `docs/perf330/source.zip` gegen `docs/perf330/source.json` und den folgenden SHA-256-Wert.

   `90fbcd94fa3f6f3e1c357b624292b0f5b70d0f09a5cd0c53de73596dd042c5c4`

3. Verwende den archivierten Stand einschließlich der lokalen UX-Änderungen als verbindliche Referenz für alle Vergleiche. HEAD allein lässt diese Änderungen aus. Sichere den aktuellen Stand vor der Optimierung separat. Falls er abweicht, ermittle zusätzlich den Effekt gegenüber dem unmittelbaren Ausgangsstand. Ordne parallele Änderungen korrekt zu.
4. Lege neue Ergebnisse in eigenen Unterverzeichnissen unter `docs/perf330-ziel2/` ab. Halte entpackte Quellkopien und Simulator-Staging aus den rekursiven Projektprüfungen heraus. Verwende dafür die vorhandenen lokalen Test- und Diagnosepfade. Ändere keine anderen Quell-Worktrees oder installierten Clients.
5. Prüfe die Messmethodik. Nutze identische Werkzeuge, Daten, Konfigurationen und Messbedingungen je Vergleich. Protokolliere Seeds, Umgebung, Quell- und Werkzeugprüfsummen. Trenne Datengenerierung und erzwungene Garbage Collection von Zeitmessungen. Nutze Warmläufe, ausreichend Wiederholungen und bei geeigneten Vergleichen die Reihenfolge A1–B1–B2–A2. Keine parallelen QA-, Simulator- oder Benchmarkläufe während Zeitmessungen.
6. Erhalte die bisherigen Baseline-Prüfungen separat. Der bisherige Verifizierer erwartet teilweise die alten Aufrufzahlen sowie identische Quellen. Ergänze einen Vergleich für verschiedene Quellstände, der absichtlich reduzierte Arbeit akzeptiert, ohne funktionale Assertions zu schwächen. Teste den Verifizierer mit gültigen Verbesserungen und fehlerhaften Ergebnissen.
7. Schreibe vor jeder produktiven Optimierung gezielte Regressionstests. Halte für jeden Befund Auslöser, betroffenen Pfad, Referenzwert, Korrektheitskriterium und erwartete Wirkung fest. Prüfe nach jedem Paket erneut und messe dessen isolierte Wirkung.

## B – P1 · Redundante Aktualisierungen

### B1 – Konkurrierende Aktualisierung und Wiederholungsversuch

Bei fehlenden API-Daten und einem zusätzlichen Refresh vor dem geplanten Retry wurden bei 600 Freunden 1.200 Kontolesungen beobachtet. Der Kontrollfall mit nur einem Retry benötigte 600. Die Häufigkeit im echten Spiel ist offen.

- Verfolge die realen Aufrufer von `DeferIncompleteBNetData`, geplante Wiederholungen, laufende Scans, Timer, parallele Aktualisierungsanforderungen und Ereignisse während eines Scans.
- Koordiniere die Aktualisierungen. Verwirf eine überholte Wiederholung nur, wenn ein zwischenzeitlich veröffentlichter vollständiger und aktueller Stand ihren Anlass nachweisbar abdeckt.
- Teste fehlende und später eintreffende Daten, mehrfache Fehler, abgebrochene und überholte Scans, neuere Ereignisse und Fensterwechsel. Erhalte notwendige Wiederholungen und schütze die letzte vollständige Anzeige.

### B2 – Einzeländerungen gezielt verarbeiten

Eine geänderte Notiz verursachte bei offener Liste 601 Kontolesungen einschließlich Einzelprüfung. Prüfe, wann ein Eintrag sicher aktualisiert werden kann.

- Berücksichtige Notizen, Online-/Offline-Status, AFK, DND, Favoriten, Spiel-, Charakter-, Realm- und Zonenwechsel, mehrere GameAccounts, Tags, Spitznamen und Gruppenmitgliedschaften.
- Verfolge die Auswirkungen auf Sortierung, Suche, QuickFilter, Smart Groups, manuelle und dynamische Gruppen, Mehrfachzuordnungen, Tooltip, Kontextmenü, Broker und Hintergrunddaten.
- Ein Listenindex allein ist keine stabile Identität. Prüfe Indexverschiebungen, entfernte oder neue Freunde, Identitätswechsel, unvollständige Antworten, geschützte Werte und gleichzeitige Änderungen. Bei Unsicherheit zuverlässig vollständig neu aufbauen.
- Vergleiche in der Testumgebung nach jeder inkrementellen Aktualisierung das Ergebnis mit einem unabhängigen vollständigen Neuaufbau derselben Daten. Prüfe Identitäten, Felder, Reihenfolge, Filterergebnisse, Gruppenzuordnungen, Zähler und abhängige Ansichten. Halte die Referenzberechnung aus der Zeitmessung und dem produktiven Laufzeitpfad heraus.

## C – P2 · Cache, Suche und Sortierung

### C1 – Cache-Invalidierung

Ermittle, welche echten Einstellungsänderungen neue API-Daten erfordern. Unterscheide Rohdaten, aufbereitete Kontakte, Filterergebnisse, Sortierschlüssel, Gruppenzuordnungen und Layout. Vermeide erneute Scans bei reinen Anzeigeänderungen, soweit sicher. Prüfe Wiederöffnung innerhalb und außerhalb der bisherigen 15 Sekunden, Versionswechsel, Hintergrundänderungen und den nächsten Zugriff. Keine pauschale Verlängerung der Cache-Lebensdauer.

### C2 – Suche und Filter

Die zehn explizit gerenderten Suchzustände mit 608 Kontakten ergaben 6.080 Filterprüfungen. Der Test überspringt die Eingabeverzögerung. Untersuche zusätzlich die echte Bündelung von Eingaben und Ereignissen, bevor du Einsparungen annimmst.

Prüfe wiederverwendbare normalisierte Suchtexte, vorhandene Indizes, Stringoperationen, mehrfache Regelauswertung, komplexe QuickFilter, Smart Groups, Vorschau, Trefferzählung, Tags und Spitznamen. Erhalte internationale Zeichen, Akzentbehandlung, Sprachwechsel, Maskierung und Datenschutz. Keine spürbare zusätzliche Eingabeverzögerung.

### C3 – Spitznamensortierung

Untersuche `CompareFriendsWithSortPlan`, Vergleiche, Normalisierung, Datenbankzugriffe und die bereits vorhandene Wiederverwendung von Sortierschlüsseln. Miss Schlüsselerstellung, Sortierwechsel und erneutes Sortieren getrennt. Prüfe schnelle Vergleichspfade nur bei nachweisbarem Vorteil. Erhalte Gleichstände, Favoritenprioritäten, sekundäre und tertiäre Sortierung sowie clientabhängige Regeln.

## D – P3 · Große Listen und Ressourcen

- Untersuche Batchgrößen, Coroutines, Anzahl und Lebensdauer von Timern, Frame- und Objektwiederverwendung, temporäre Tabellen, Allokationen, Layout- und Rendering-Aufrufe.
- Prüfe Speicherfreigabe nach dem Schließen, geschlossene Hintergrundaktivität, Zusatzkosten neuer Funktionen, verzögertes Laden und optionale Module. Unterscheide stabile Objektpools von fortlaufendem Wachstum.
- Prüfe den Übergang von 600 auf 601 synthetische Kontakte. Die bisherige maximale Blockgröße wechselt von 20 auf 15. Ändere Schwellenwerte nur bei belastbarer Evidenz. Aus Offline-Gesamtlaufzeiten folgt keine echte Framezeit.
- Untersuche weitere unmittelbar verbundene Engpässe. Beschränke Änderungen auf belegte Verbesserungen im Auftragsumfang.

## E – Funktionale und visuelle Regressionen

Prüfe nach jedem Paket gezielt und am Ende vollständig.

- Roster-Vollständigkeit und Aktualität, Hinzufügen und Entfernen, wechselnde Indizes, Ereignisspitzen, verzögerte und fehlerhafte Antworten, mehrere GameAccounts, Login und wiederholtes Öffnen und Schließen.
- Retail, Forever und alle unterstützten Classic-Familien. Modern, Legacy und Table View, soweit jeweils unterstützt.
- Alle Sortiermodi, QuickFilter, komplexe Regeln, Smart Groups, manuelle und dynamische Gruppen, Mehrfachmitgliedschaften, Tags, Favoriten, Spitznamen, Suche und Filterkombinationen.
- StreamerMode, Datenschutz, Auswahl, Scrollposition, Tooltips, Kontextmenüs, Broker, Einstellungen und Vorschaufenster.
- Führe die vollständige Projekt-QA ohne Deployment aus, einschließlich aller registrierten Lua-Smokes, Python-Tests, Paketprüfung, vollständigem Lokalisierungsvertrag und Sprachwechselprüfung für alle elf Lokalisierungen.
- Erstelle vergleichbare Simulatoraufnahmen vor und nach Änderungen an betroffenen UI-Bereichen. Nutze möglichst dieselben Szenarien, Größen, Sprachen und Skalierungen wie in Ziel 1. Prüfe die Bilder visuell. Trenne vorhandene Auffälligkeiten wie den Favoritenstern bei 110 % in Legacy, schmale Tabellenspalten und Simulator-Schriftgrenzen von neu entstandenen Fehlern.
- Dokumentiere technisch nicht simulierbare Aspekte im gemeinsamen Ingame-Testplan. Keine automatisierte Steuerung des WoW-Clients.

## F – Abschließender Stresstest

Wiederhole die vollständige Matrix aus Ziel 1 mindestens zweimal unabhängig mit unterschiedlicher Ausführungsreihenfolge und sonst gleichen Bedingungen.

- Battle.net-Kontakte je Liste in den Größen 0, 50, 100, 200, 300, 400, 500, 550, 599, 600 und synthetisch 601.
- Zusätzliche WoW-Charakterfreunde und Kontrollfälle ohne sie. Onlineanteile 0, 25, 50, 75 und 100 Prozent gemäß der vorhandenen Testmatrix.
- Ergänze einen Dauertest mit mindestens 5.000 gemischten Interaktionszyklen und vergleichbaren Ruhepunkten nach Speicherbereinigung.
- Miss CPU-Laufzeiten je Operation, Median, P95 und P99 bei ausreichenden Stichproben sowie Maximalwerte. Dokumentiere Auflösung, Streuung, Ausreißer und Unsicherheit.
- Vergleiche Start, Erstnutzung, Wiederöffnungen, Speicher vor und nach GC, langfristige Speicherentwicklung, API-Aufrufe, vollständige und inkrementelle Aktualisierungen, Sortierungen, Filterprüfungen, Render- und Layoutaufrufe, Providerwechsel, Timer, Ereignisse und Skalierung.
- Verifiziere auffällige Verbesserungen und Verschlechterungen durch unabhängige Kontrollmessungen. Trenne gemessene Effekte, Hypothesen und ausstehende Live-Prüfungen.

## Unabhängige Abschlussprüfung

Prüfe die endgültigen Änderungen nochmals aus einer unabhängigen Review-Perspektive. Untersuche konkurrierende Abläufe, verlorene Ereignisse, Cache-Konsistenz, Invalidierungen, unvollständige Snapshots, Speicherlecks, Secret Values, Taint, Kompatibilität, Wartbarkeit, unnötige Komplexität und mögliche Kostenverlagerungen. Prüfe die Aussagekraft der Benchmarks und rechne die Ergebnisse aus den Rohdaten nach. Behebe neu verursachte Regressionen und wiederhole alle betroffenen Prüfungen.

## Ergebnis und Abschlusskriterien

Erstelle `docs/perf330-ziel2/Audit.html` mit übersichtlichen Tabellen und Diagrammen. Bewahre Rohdaten, Werkzeuge, Prüfsummen und Simulatoraufnahmen nachvollziehbar auf.

Der Bericht enthält eine Kurzfassung, alle untersuchten Befunde, Ursachen, umgesetzte und verworfene Optimierungen mit Begründung, Vorher-Nachher-Vergleiche je Maßnahme, absolute und relative Veränderungen, CPU- und Speicherentwicklung, API-Aufrufe, alle Listengrößen, Unterschiede zwischen Clients, Dauertest, funktionale und visuelle Regressionstests, verbleibende Risiken, einen kompakten gemeinsamen Perfy-Testplan und eine Einschätzung der Release-Reife. Weise Offline-Werte und echte Ingame-Messungen klar getrennt aus.

Das Ziel ist erst abgeschlossen, wenn A bis F vollständig bearbeitet, alle Befunde bewertet, alle sicheren und nachweislich vorteilhaften Änderungen integriert, die funktionale Gleichwertigkeit überprüft und alle automatisierbaren Prüfungen bestanden sind. Es dürfen keine neu verursachten funktionalen oder visuellen Regressionen offen sein. Vergleichsmessungen, Dauertest, unabhängige Prüfung und Bericht müssen vollständig vorliegen. Nenne zum Abschluss die belegten Verbesserungen, verbleibenden Risiken, offenen Ingame-Prüfungen und deine Empfehlung für das weitere Vorgehen.

Ein Deployment erfordert eine gesonderte ausdrückliche Freigabe.
