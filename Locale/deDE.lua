--[[
    Homestead - Locale: German (DE)
    Machine-translated — contributions welcome
]]

local _, HA = ...

if GetLocale() ~= "deDE" then return end

-- Override translated keys; enUS fallbacks remain for missing entries
local L = HA.L

-------------------------------------------------------------------------------
-- Tooltip
-------------------------------------------------------------------------------
L["Used in %d known recipe for decor you haven't collected"] = "In %d bekanntem Rezept für noch nicht gesammelte Dekoration verwendet"
L["Used in %d known recipes for decor you haven't collected"] = "In %d bekannten Rezepten für noch nicht gesammelte Dekoration verwendet"
L["or"] = "oder"

-------------------------------------------------------------------------------
-- Options
-------------------------------------------------------------------------------
L["Homestead"] = "Homestead"
L["Homestead Options"] = "Homestead-Optionen"
L["Collection Markers"] = "Einblendungen"
L["Tooltips"] = "Tooltips"

L["Show Minimap Button"] = "Minikartenknopf anzeigen"
L["Show Collection Markers"] = "Einblendungen aktivieren"
L["Show on Bags"] = "In Taschen anzeigen"
L["Show on Bank"] = "In der Bank anzeigen"
L["Show on Vendors"] = "Beim Händler anzeigen"
L["Show on Housing Catalog"] = "Im Behausungskatalog anzeigen"
L["Marker Size"] = "Symbolgröße"
L["Marker Position"] = "Symbolposition"
L["Show Opposite Faction Vendors"] = "Händler der gegnerischen Fraktion anzeigen"

L["Enable Tooltip Additions"] = "Tooltip-Ergänzungen aktivieren"
L["Show Source Information"] = "Herkunftsinformationen anzeigen"
L["Show Vendor Details"] = "Händlerdetails in Tooltips anzeigen"

L["Show Map Pins"] = "Kartenmarkierungen anzeigen"
L["Show Minimap Pins"] = "Minikartenmarkierungen anzeigen"
L["Use TomTom for Waypoints"] = "TomTom für Wegpunkte verwenden"
L["Use Built-In Waypoints"] = "Spieleigene Wegpunkte verwenden"
L["Auto-Create Waypoints"] = "Wegpunkt bei Klick automatisch setzen"
L["Waypoint Key"] = "Zusatztaste für Navigation"

-------------------------------------------------------------------------------
-- Minimap Tooltip
-------------------------------------------------------------------------------
L["Collection: %d/%d"] = "Sammlung: %d/%d"
L["Vendors nearby: %d"] = "Händler in der Nähe: %d"
L["Vendors scanned: %d"] = "Gescannte Händler: %d"
L["Left-Click: Toggle Homestead Hub"] = "|cFFFFFFFFLinksklick:|r Homestead Hub ein-/ausblenden"
L["Right-Click: Open options"] = "|cFFFFFFFFRechtsklick:|r Optionen öffnen"
L["Toggle options"] = "Optionen ein-/ausblenden"
L["Left-Click: Toggle options"] = "|cFFFFFFFFLinksklick:|r Optionen ein-/ausblenden"
L["Right-Click: Toggle Homestead Panel in Own Window"] = "|cFFFFFFFFRechtsklick:|r Händlerleiste lösen/schließen"

-------------------------------------------------------------------------------
-- Slash Commands
-------------------------------------------------------------------------------
L["Homestead Commands:"] = "Homestead-Befehle:"

-------------------------------------------------------------------------------
-- Slash Command Feedback
-------------------------------------------------------------------------------
L["Map pins refreshed."] = "Kartenmarkierungen aktualisiert."
L["No active waypoint."] = "Kein aktiver Wegpunkt."
L["Waypoint cleared."] = "Wegpunkt entfernt."
L["Vendor database contains %d vendors."] = "Die Händlerdatenbank enthält %d Händler."
L["Use /hs vendor <name or zone> to search."] = "Verwendet /hs vendor <Name oder Zone> zum Suchen."
L["No vendors found matching: %s"] = "Keine passenden Händler gefunden für: %s"
L["Found %d vendor(s) matching: %s"] = "Gefundene Händler (%d) für: %s"
L["... and %d more."] = "... und %d weitere."

-------------------------------------------------------------------------------
-- Messages
-------------------------------------------------------------------------------
L["Debug mode: %s"] = "Debugmodus: %s"
L["ON"] = "An"
L["OFF"] = "Aus"
L["Unknown command: %s"] = "Unbekannter Befehl: %s"
L["Type /hs help for a list of commands."] = "Gebt /hs help ein, um eine Liste der Befehle zu sehen."

-------------------------------------------------------------------------------
-- Version Check
-------------------------------------------------------------------------------
L["Your Homestead version is out-of-date."] = "Eure Homestead-Version ist veraltet."
L["Version %s (%s) can be downloaded at CurseForge, Wago, or GitHub Releases."] = "Version %s (%s) kann bei CurseForge, Wago oder GitHub Releases heruntergeladen werden."
L["Homestead version: %s (%s)"] = "Homestead-Version: %s (%s)"
L["Newest version seen this session: %s (%s)"] = "Neueste in dieser Sitzung gesehene Version: %s (%s)"
L["No newer version seen this session."] = "In dieser Sitzung wurde keine neuere Version gesehen."
L["Version-check notifications: %s"] = "Benachrichtigungen zur Versionsprüfung: %s"

-------------------------------------------------------------------------------
-- Map Side Panel
-------------------------------------------------------------------------------
L["All"] = "Alle"
L["Vendor"] = "Händler"
L["Vendors"] = "Händler"
L["Decor (search)"] = "Dekoration"
L["Show all %d results"] = "Alle %d Ergebnisse anzeigen"
L["Quest"] = "Quest"
L["Achievement"] = "Erfolg"
L["Profession"] = "Beruf"
L["Event"] = "Ereignis"
L["Drop"] = "Beute"
L["Treasure"] = "Schatz"
L["Zone Collection Progress"] = "Sammlungsfortschritt der Zone"
L["Continent Collection Progress"] = "Sammlungsfortschritt des Kontinents"
L["Global Collection Progress"] = "Globaler Sammlungsfortschritt"
L["Click to preview"] = "Klicken für Vorschau"

-------------------------------------------------------------------------------
-- Output Window
-------------------------------------------------------------------------------
L["Output"] = "Ausgabe"
L["Select All"] = "Alles markieren"
L["All text selected. Press Ctrl+C to copy to clipboard."] = "Gesamter Text markiert. Drückt Strg+C, um ihn in die Zwischenablage zu kopieren."

-------------------------------------------------------------------------------
-- Options - Names
-------------------------------------------------------------------------------
L["Show Pin Decor Details"] = "Gegenstandsdetails in Händlermarkierungen"

L["Auto-Scan Vendors"] = "Händler automatisch scannen"
L["Vendor Visibility"] = "Händlersichtbarkeit"
L["Show Holiday Vendors"] = "Ereignishändler anzeigen"
L["Show Fully-Collected Vendors"] = "Vollständig gesammelte Händler"
L["desc_map_filter_completed_vendors"] = "Abwählen, um Markierungen von Händlern auszublenden, deren Dekoration Ihr vollständig gesammelt habt."
L["Pin Appearance"] = "Aussehen der Markierungen"
L["Pin Color"] = "Markierungsfarbe"
L["Custom Color"] = "Eigene Farbe"
L["Show Accessibility Glow"] = "Leuchten zur Barrierefreiheit anzeigen"
L["Collected Decor Style"] = "Stil gesammelter Gegenstände"
L["Show Collection Status"] = "Besitzstatus anzeigen"
L["Show Requirements"] = "Voraussetzungen anzeigen"
L["Show All Sources"] = "Alle Herkunftsquellen anzeigen"
L["Map Pins"] = "Kartenmarkierungen"
L["Show Homestead Panel"] = "Händlerleiste auf der Weltkarte anzeigen"
L["Decor Source Filter"] = "Herkunftsfilter der Händlerleiste"
L["Join Panel to Map"] = "In den Kartenrahmen integrieren"
L["World Map Zone Badges"] = "Zonenabzeichen auf der Weltkarte"
L["World Map Pin Size"] = "Markierungsgröße auf der Weltkarte"
L["Show Collection Counts"] = "Sammlungszahlen anzeigen"
L["Show Elevation Arrows"] = "Höhenpfeile anzeigen"
L["Minimap Nearby-Zone Pins"] = "Minikartenmarkierungen benachbarter Zonen"
L["Minimap Pin Size"] = "Markierungsgröße auf der Minikarte"
L["Waypoints"] = "Wegpunkte"
L["Show Milestone Progress"] = "Meilensteine in Behausungsübersicht zeigen"
L["Inventory"] = "Inventar"
L["Housing Catalog"] = "Behausungskatalog"

-------------------------------------------------------------------------------
-- Options - Descriptions
-------------------------------------------------------------------------------
L["desc_minimap_button"] = "Den Minikartenknopf anzeigen oder ausblenden"
L["desc_auto_scan_vendors"] = "Scannt beim Besuch von Händlern automatisch deren Angebot nach Daten zu Behausungsdekorationen. Das Deaktivieren kann die Leistung beim Öffnen von Händlerfenstern leicht verbessern."
L["desc_options_general"] = "Grundlegendes Addon-Verhalten, Zugriff über die Minikarte, Händlerscans und Aussehen der Kartenmarkierungen."
L["desc_options_overlays"] = "Sammlungsmarkierungen in Taschen, in der Bank, bei Händlern und im Behausungskatalog."
L["desc_options_tooltips"] = "Zusätzliche Angaben zu Besitz, Herkunft, Voraussetzungen und Händlern in Tooltips von Gegenständen und Kartenmarkierungen."
L["desc_options_world_map"] = "Händlermarkierungen auf der Weltkarte, Zonenabzeichen, Verhalten der Seitenleiste und Anzeige der Kartenmarkierungen."
L["desc_options_minimap"] = "Händlermarkierungen in der Nähe, Höhenpfeile und Wegpunktverhalten auf der Minikarte."
L["desc_options_endeavors"] = "Fortschritt der Behausungsunterfangen in Blizzards Behausungsübersicht."
L["desc_vendor_visibility_section"] = "Wählt, welche Händlergruppen auf Karten und in den Sammlungssummen erscheinen."
L["desc_pin_appearance_section"] = "Farbe und Vorschau der Homestead-Händlermarkierungen anpassen."
L["desc_overlay_inventory_section"] = "Sammlungsmarkierungen auf Gegenstandsplätzen außerhalb des Behausungskatalogs anzeigen."
L["desc_overlay_merchant_section"] = "Gesammelte Dekoration beim Durchsehen von Händlerwaren markieren."
L["desc_overlay_catalog_section"] = "Markierungen, Hervorhebungen und Darstellung gesammelter Gegenstände im Behausungskatalog steuern."
L["desc_tooltip_map_pins_section"] = "Wählt, wie viele Händlerdetails in Tooltips von Kartenmarkierungen erscheinen."
L["desc_minimap_waypoints_section"] = "TomTom und spieleigene Wegpunkte für Klicks auf Karte und Händler einrichten."
L["desc_opposite_faction"] = "Zeigt Händler der gegnerischen Fraktion mit ihrem Fraktionswappen an. Nützlich für Komplettisten, die alle verfügbaren Händler sehen möchten."
L["desc_event_vendors"] = "Zeigt Markierungen von Feiertagshändlern auf der Karte an, während ihr Ereignis aktiv ist (z. B. Mondfest)"
L["desc_pin_color"] = "Wählt eine Farbe für Markierungen auf der Karte und der Minikarte."
L["desc_custom_color"] = "Eine eigene Grundfarbe für Kartenmarkierungen wählen"
L["desc_enable_overlays"] = "Fügt Dekorationsgegenständen im ganzen Spiel kleine Symbole und Hervorhebungen hinzu, damit Ihr auf einen Blick seht, welche Ihr bereits gesammelt habt. Beim Ausschalten werden alle Homestead-Einblendungen überall ausgeblendet."
L["desc_icon_size"] = "Legt fest, wie groß die Sammlungssymbole auf Gegenstandsplätzen erscheinen."
L["desc_icon_position"] = "In welcher Ecke des Gegenstandsplatzes das Sammlungssymbol sitzt."
L["desc_show_on_bags"] = "Fügt Dekorationsgegenständen in Euren Taschen ein |A:homestone-minimap-icon:16:16|a hinzu, dessen Farbe zeigt, ob Ihr den jeweiligen Gegenstand gesammelt habt. Funktioniert mit den Standardtaschen, Baganator und BetterBags."
L["desc_show_on_bank"] = "Markiert Dekorationsgegenstände in Eurer Bank, damit Ihr seht, welche Ihr bereits gesammelt habt."
L["desc_show_on_merchant"] = "Fügt Dekorationsgegenständen bei Händlern ein |A:homestone-minimap-icon:16:16|a hinzu, dessen Farbe zeigt, ob Ihr den jeweiligen Gegenstand gesammelt habt."
L["desc_show_on_housing_catalog"] = "Markiert Gegenstände im Behausungskatalog mit Sammlungssymbolen, die zeigen, woher jeder Gegenstand stammt.\n\n|A:auctionhouse-icon-coin-gold:16:16|a Händler\n|A:QuestNormal:16:16|a Quest\n|A:UI-Achievement-Shield-NoPoints:16:16|a Erfolg\n|A:UI-HUD-MicroMenu-Professions-Mouseover:16:16|a Beruf\n|A:UI-HUD-Calendar-1-Up:16:16|a Ereignis\n|A:Crosshair_lootall_64:16:16|a Beute\n|A:hearthsteel-icon-32x32:16:16|a Battle.net-Shop"
L["desc_accessibility_glow"] = "Fügt Gegenständen im Behausungskatalog einen farbigen Leuchtrand hinzu: grün für Gegenstände in Eurem Besitz, gelb für erhältliche Gegenstände und rot für Gegenstände, deren Voraussetzungen Ihr noch nicht erfüllt habt."
L["desc_owned_item_style"] = "Wählt, wie gesammelte Gegenstände im Behausungskatalog aussehen. Grüne Hervorhebung zeigt das Standardleuchten, Abgedunkelt blendet sie ab und Häkchen fügt ein kleines grünes Häkchen hinzu. Wählt Keine, um sie unverändert zu lassen."
L["desc_enable_tooltips"] = "Fügt Gegenstands-Tooltips Homestead-Informationen hinzu, wenn Ihr mit der Maus über Dekorationsgegenstände fahrt. Beim Ausschalten werden alle Tooltip-Ergänzungen entfernt."
L["desc_show_ownership"] = "Fügt Tooltips eine Zeile hinzu, die zeigt, ob Ihr einen Dekorationsgegenstand bereits gesammelt habt."
L["desc_show_source"] = "Zeigt, wie man einen Dekorationsgegenstand erhält – Händler, Quests, Erfolge, Berufe, Ereignisse und Beute."
L["desc_show_requirements"] = "Zeigt Kaufvoraussetzungen wie Ruf, abgeschlossene Quests oder Erfolge an, die zum Kauf eines Gegenstands nötig sind."
L["desc_show_all_sources"] = "Listet jede bekannte Herkunft eines Gegenstands auf statt nur der besten verfügbaren. Hilfreich, wenn ein Gegenstand bei mehreren Händlern, durch Quests oder aus anderen Quellen erhältlich ist."
L["desc_vendor_details"] = "Zeigt beim Überfahren der Kartenmarkierung eines Händlers dessen gesamtes Angebot und Euren Sammlungsfortschritt. Deaktivieren für einen einfacheren Tooltip nur mit dem Händlernamen."
L["desc_vendor_pin_item_details"] = "Zeigt in Tooltips von Kartenmarkierungen für jeden Gegenstand Symbole alternativer Herkunft und die Händlerkosten sowie die Anzahl der nur beim Händler erhältlichen Gegenstände. Deaktivieren für einen einfacheren Tooltip, der nur Gegenstandsnamen auflistet."
L["desc_show_map_pins"] = "Händlerstandorte auf der Weltkarte anzeigen"
L["desc_show_map_side_panel"] = "Zeigt auf der Weltkarte eine Seitenleiste mit Händlern und dem Sammlungsfortschritt der aktuellen Zone"
L["desc_source_filter"] = "Filtert die Gegenstandszahlen der Seitenleiste und die erweiterten Raster nach Herkunft. Die Sichtbarkeit der Händler auf der Karte bleibt unverändert."
L["desc_integrate_map_border"] = "Verbindet den oberen Rand der Leiste nahtlos mit dem Rahmen der Weltkarte. Deaktivieren, wenn Ihr eine eigene Oberfläche (ElvUI, GW2 usw.) nutzt, die damit kollidiert."
L["desc_zone_badges"] = "Zeigt auf der Weltkarte Händlerzahlen pro Zone verteilt über die Kontinente statt einer einzigen Summe pro Kontinent."
L["desc_world_pin_size"] = "Passt die Größe der Händlermarkierungen auf der Weltkarte an. Der Standard (20) entspricht Blizzards POI-Symbolen."
L["desc_show_pin_counts"] = "Zeigt gesammelte/gesamte Gegenstandszahlen auf Händlermarkierungen an (z. B. 3/12). Deaktivieren, um die Karte übersichtlicher zu halten."
L["desc_show_minimap_pins"] = "Händlerstandorte mit Höhenpfeilen auf der Minikarte anzeigen"
L["desc_elevation_arrows"] = "Zeigt Richtungspfeile an Minikartenmarkierungen, wenn sich ein Händler über oder unter Euch befindet"
L["desc_cross_zone_mode"] = "Steuert zonenübergreifende Minikartenmarkierungen. Bei „Automatisch“ werden zusätzliche Markierungen in belebten Stadtzonen reduziert, für flüssigere Bewegung."
L["desc_minimap_pin_size"] = "Passt die Größe der Händlermarkierungen auf der Minikarte an. Erhöhen, wenn Markierungen schwer zu erkennen sind, oder verringern, um die Minikarte übersichtlicher zu halten."
L["desc_waypoint_info"] = "TomTom zeigt einen Richtungspfeil an und setzt voraus, dass das Addon TomTom installiert ist. Die spieleigene Variante fügt der Weltkarte eine Zielmarkierung hinzu. Beide können gleichzeitig aktiv sein."
L["desc_use_tomtom"] = "Das Addon TomTom für Wegpunktpfeile verwenden (falls installiert)"
L["desc_use_native_waypoints"] = "Das in WoW integrierte Wegpunktsystem mit Kartenmarkierung verwenden"
L["desc_auto_waypoint"] = "Beim Klick auf einen Händler in der Liste oder auf der Karte automatisch einen Wegpunkt setzen"
L["desc_navigate_modifier"] = "Haltet diese Taste beim Klicken gedrückt, um einen Wegpunkt zu setzen (wenn der automatische Wegpunkt aus ist)"
L["desc_milestone_xp"] = "Zeigt den EP-Fortschritt zum nächsten Meilenstein im Reiter „Unterfangen“ von Blizzards Behausungsübersicht an. Deaktivieren, wenn Ihr dafür ein anderes Addon nutzt (z. B. Endeavor Simple Progress Tracker)."

-------------------------------------------------------------------------------
-- Options - Select Values
-------------------------------------------------------------------------------
-- Pin colors
L["Default (Gold)"] = "Standard (Gold)"
L["Bright Green"] = "Leuchtendes Grün"
L["Ice Blue"] = "Eisblau"
L["Light Blue"] = "Hellblau"
L["Purple"] = "Violett"
L["Pink"] = "Rosa"
L["Red"] = "Rot"
L["Cyan"] = "Türkis"
L["White"] = "Weiß"
L["Yellow"] = "Gelb"
L["Custom..."] = "Eigene..."

-- Icon anchor positions
L["Top Left"] = "Oben links"
L["Top Right"] = "Oben rechts"
L["Bottom Left"] = "Unten links"
L["Bottom Right"] = "Unten rechts"
L["Center"] = "Mitte"

-- Owned item styles
L["Green Highlight"] = "Grüne Hervorhebung (Standard)"
L["None"] = "Keine"
L["Dimmed"] = "Abgedunkelt"
L["Checkmark"] = "Häkchen"

-- Source filter
L["All Sources"] = "Alle Herkunftsquellen"

-- Minimap cross-zone mode
L["Auto"] = "Automatisch (empfohlen)"
L["Current Zone Only"] = "Nur aktuelle Zone"
L["Nearby Zones"] = "Benachbarte Zonen immer anzeigen"

-- Navigate modifier
L["None (always)"] = "Keine (immer)"

-- Misc
L["Approximate Map Appearance"] = "Ungefähres Aussehen auf der Karte"
L["Catalog scan is on cooldown. Try again in a few seconds."] = "Der Katalogscan ist noch in Abklingzeit. Versucht es in wenigen Sekunden erneut."
L["A catalog scan is already in progress."] = "Ein Katalogscan läuft bereits."

-------------------------------------------------------------------------------
-- Decor Browser: data adapter
-------------------------------------------------------------------------------
L["Unknown"] = "Unbekannt"
L["A vendor"] = "Ein Händler"
L["Required"] = "Erforderlich"
L["Unknown faction"] = "Unbekannte Fraktion"
L["This Character"] = "Dieser Charakter"
L["Not Your Profession"] = "Nicht dein Beruf"
L["Skill Too Low"] = "Fertigkeitsstufe zu niedrig"
L["Recipe Known"] = "Rezept erlernt"
L["Recipe Unknown"] = "Rezept nicht erlernt"
L["Other requirement"] = "Sonstige Voraussetzung"
L["Source unknown"] = "Herkunft unbekannt"
L["Item %d"] = "Gegenstand %d"
L["%s, %s"] = "%s, %s"
L["%s: %s"] = "%s: %s"
L["%s with %s"] = "%s bei %s"
L["Renown Rank %d with %s"] = "Ruhmrang %d bei %s"
L["Level %s"] = "Stufe %s"
L["Achievement: %s"] = "Erfolg: %s"
L["Quest: %s"] = "Quest: %s"
L["Promotion: %s"] = "Aktion: %s"
L["Profession: %s"] = "Beruf: %s"
L["Profession: %s rank %s"] = "Beruf: %s, Rang %s"
L["Vendor: %s"] = "Händler: %s"
L["Vendor: %s, %s"] = "Händler: %s, %s"
L["Crafted: %s - %s"] = "Hergestellt: %s - %s"
L["Drops from %s"] = "Beute von %s"
L["Drops from %s (%s)"] = "Beute von %s (%s)"
L["Event: %s"] = "Ereignis: %s"
L["Event: %s - %s"] = "Ereignis: %s - %s"
L["Other source"] = "Sonstige Herkunft"
L["Profession requirement"] = "Berufsvoraussetzung"
L["Profession rank requirement"] = "Berufsrang-Voraussetzung"
L["Purchase gated"] = "Kauf gesperrt"
L["Requires %s"] = "Benötigt %s"
L["%s (until %s)"] = "%s (bis %s)"
L["Shop: %s"] = "WoW-Shop: %s"
L["Twitch Drop"] = "Twitch-Drop"
L["Charity Pack"] = "Wohltätigkeitspaket"
L["Promotion"] = "Aktion"
L["Not currently sold"] = "Derzeit nicht im Angebot"
L["%s / %s"] = "%s / %s"
L["%s (%s)"] = "%s (%s)"
L["Source:"] = "Quelle:"
L["Faction:"] = "Fraktion:"
L["Status:"] = "Status:"
L["Available"] = "Verfügbar"
L["Locked"] = "Gesperrt"
L["Not Collected"] = "Nicht gesammelt"
L["Opposite faction only"] = "Nur andere Fraktion"
L["Vendor Price:"] = "Händlerpreis:"
L["Shop Price:"] = "WoW-Shop-Preis:"
L["Pack:"] = "Paket:"
L["Currency:"] = "Währung:"
L["Available until:"] = "Verfügbar bis:"
L["In-Game Shop"] = "WoW-Shop"
L["N/A"] = "k. A."
L["Unknown Vendor"] = "Unbekannter Händler"
L["Unknown Location"] = "Unbekannter Ort"
L["Unknown Quest"] = "Unbekannte Quest"
L["Unknown Achievement"] = "Unbekannter Erfolg"
L["Unknown Recipe"] = "Unbekanntes Rezept"
L["Unknown Event"] = "Unbekanntes Ereignis"
L["Holiday Vendor"] = "Ereignishändler"
L["Unknown Promotion"] = "Unbekannte Aktion"
L["Active Now"] = "Jetzt aktiv"
L["Not Active"] = "Nicht aktiv"
L["Your renown: %s / %s"] = "Dein Ruhm: %s / %s"
L["Your standing: %s / %s"] = "Dein Ruf: %s / %s"
L["Your %s: %s"] = "Deine Fertigkeit in %s: %s"
L["Completing this grants one copy; price applies to additional copies"] = "Der Abschluss gewährt ein Exemplar; der Preis gilt für zusätzliche Exemplare"
L["No longer obtainable"] = "Nicht mehr erhältlich"
L["Promotion reward: %s"] = "Aktionsbelohnung: %s"
L["Promotion reward: %s, through %s"] = "Aktionsbelohnung: %s, bis %s"
L["Vendor access: Opposite-faction vendor on this character"] = "Händlerzugang: Händler der gegnerischen Fraktion für diesen Charakter"
L["Hold Shift for details"] = "Für Details UMSCHALT halten"
L["Not yet mapped by Homestead"] = "Von Homestead noch nicht erfasst"

-- Decor Browser: visuals and widgets
L["Set waypoint"] = "Wegpunkt setzen"

-- Decor Browser: window and navigation
L["Homestead Hub"] = "Homestead Hub"
L["Overview"] = "Übersicht"
L["Decor"] = "Katalog"
L["Back"] = "Zurück"
L["Other Vendors"] = "Andere Händler"
L["Collected: %d/%d"] = "%d von %d gesammelt"
L["Completed: %d/%d"] = "%d von %d abgeschlossen"
L["Reagents"] = "Reagenzien"
L["%d needed"] = "%d benötigt"
L["Help"] = "Hilfe"
L["Hide Collected and Opposite Faction"] = "Gesammeltes und gegnerische Fraktion ausblenden"
L["Hide Locked"] = "Gesperrtes ausblenden"
L["Hide decor with unmet requirements. Decor with unknown requirements stays visible."] = "Blendet Dekorationen aus, deren Voraussetzungen Ihr nicht erfüllt. Dekorationen mit unbekannten Voraussetzungen bleiben sichtbar."
L["%d hidden by '%s'."] = "%d ausgeblendet durch '%s'."
L["%s and %s"] = "%s und %s"
L["Hides decor you have collected, vendors with nothing left to collect, and anything only the opposite faction can get."] = "Blendet gesammelte Dekoration, Händler ohne noch zu sammelnde Waren und alles aus, was nur die gegnerische Fraktion erhalten kann."
L["Opens a page explaining this window."] = "Öffnet eine Seite, die dieses Fenster erklärt."
L["The Homestead Hub opens once Homestead has finished loading."] = "Der Homestead Hub öffnet sich, sobald Homestead fertig geladen hat."
L["Collection"] = "Sammlung"
L["Placed"] = "Platziert"
L["In storage"] = "Im Lager"
L["Not yet redeemed"] = "Noch nicht eingelöst"
L["Counts not loaded yet"] = "Anzahlen noch nicht geladen"
L["Source"] = "Herkunft"
L["Price"] = "Preis"

-- Decor Browser: shop and item pages
L["Holiday: %s"] = "Saisonal: %s"
L["Rotates with the %s Endeavor"] = "Wechselt mit dem Unterfangen %s"
L["Rotates with neighborhood Endeavors"] = "Wechselt mit den Unterfangen der Nachbarschaft"
L["Endeavor"] = "Unterfangen"
L["Not available in combat"] = "Im Kampf nicht verfügbar"
L["Item: %s (%d)"] = "Gegenstand: %s (%d)"
L["Record ID: %s"] = "Datensatz-ID: %s"
L["none"] = "keine"
L["no location"] = "kein Standort"
L["map %d at %.1f, %.1f"] = "Karte %d bei %.1f, %.1f"
L["Vendor %d: %s, %s, %s"] = "Händler %d: %s, %s, %s"
L["Client: %s (%s)"] = "Client: %s (%s)"
L["Homestead: %s"] = "Homestead: %s"

-- Decor Browser: entry points
L["Toggle Homestead Hub"] = "Homestead Hub ein-/ausblenden"
L["Open the Homestead Hub, or bind a key under Keybindings > Homestead"] = "Öffnet den Homestead Hub. Unter Tastaturbelegung > Homestead könnt Ihr auch eine Taste zuweisen."
L["Minimap button"] = "Minikartenknopf"
L["Open options"] = "Optionen öffnen"
L["Right-click minimap button"] = "Rechtsklick auf den Minikartenknopf"
L["Open the Homestead Panel in its own window"] = "Separate Händlerleiste öffnen"
L["Left-click opens the Homestead Hub, right-click opens options"] = "Linksklick öffnet den Homestead Hub, Rechtsklick die Optionen"
L["The Homestead Hub is not available yet."] = "Der Homestead Hub ist noch nicht verfügbar."

-- Welcome window
L["Find every decor vendor on your map and see what you've collected before you buy."] = "Findet jeden Dekorationshändler auf Eurer Karte und seht, was Ihr bereits gesammelt habt, bevor Ihr kauft."
L["What Homestead Does"] = "Was Homestead kann"
L["Every decor vendor pinned on your world map and minimap, with badges showing how much decor you still need per zone."] = "Jeder Dekorationshändler wird auf Eurer Weltkarte und Minikarte markiert, mit Abzeichen, die zeigen, wie viele Gegenstände Euch pro Zone noch fehlen."
L["Homestead Panel"] = "Kartenseitenleiste"
L["Click the Homestead button on the world map to open the Homestead Panel listing that zone's vendors, then click any vendor to browse their wares and see what you still need. Open it in its own window with |cFF00FF00/hs panel|r."] = "Klickt auf der Weltkarte auf den Homestead-Knopf, um die Seitenleiste mit den Händlern der Zone zu öffnen. Klickt dann auf einen Händler, um sein Angebot zu durchsuchen und zu sehen, was Euch noch fehlt. Mit |cFF00FF00/hs panel|r löst Ihr sie als eigenes Fenster ab."
L["Tooltips Expanded"] = "Erweiterte Tooltips"
L["All decor in the Housing Catalog gets tooltips showing where it comes from (vendor, quest, achievement, profession, or drop), what its price is, and what you need to unlock it, so you never have to leave the game to look something up."] = "Jeder Gegenstand im Behausungskatalog erhält Tooltips, die zeigen, woher er stammt (Händler, Quest, Erfolg, Beruf oder Beute), was er kostet und was Ihr zum Freischalten braucht – so müsst Ihr das Spiel nie verlassen, um etwas nachzuschlagen."
L["Key Commands"] = "Wichtige Befehle"
L["Show all commands"] = "Alle Befehle anzeigen"
L["Report bugs or wrong vendor info on GitHub using the link below."] = "Meldet Fehler oder falsche Händlerdaten über den Link unten auf GitHub."
L["Report issues (GitHub):"] = "Probleme melden (GitHub):"
L["CurseForge:"] = "CurseForge:"
L["Don't show this again"] = "Nicht mehr anzeigen"
L["Let's Decorate!"] = "Los geht's!"

-------------------------------------------------------------------------------
-- Decor Browser: source and vendor labels
-------------------------------------------------------------------------------
L["Achievements"] = "Erfolge"
L["Quests"] = "Quests"
L["Professions"] = "Berufe"
L["Drops"] = "Beute"
L["Events"] = "Ereignisse"
L["Talebound"] = "Talebound"
L["Other"] = "Sonstiges"
L["Location unknown"] = "Standort nicht erfasst"
L["Requires"] = "Benötigt"

-------------------------------------------------------------------------------
-- Decor Browser: states and shared parts
-------------------------------------------------------------------------------
L["Collected"] = "Gesammelt"
L["Can get now"] = "Jetzt erhältlich"
L["Requires: %s"] = "Benötigt: %s"
L["Not enough: %s"] = "Nicht genug: %s"
L["(%1$s has %2$s)"] = "(%1$s hat %2$s)"
L["%s only"] = "Nur %s"
L["Counting…"] = "Zähle …"
L["Best to get now"] = "Jetzt am besten erhältlich"
L["Search decor"] = "Dekoration suchen"
L["More vendors here"] = "Weitere Händler hier"
L["Reset filters"] = "Filter zurücksetzen"
L["Show what's missing"] = "Fehlendes anzeigen"
L["Sort by name"] = "Nach Namen sortieren"
L["Show them"] = "Anzeigen"
L["Show vendor"] = "Händler anzeigen"
L["Report a Problem"] = "Problem melden"
L["Reading your collection. This list fills in when it's ready."] = "Eure Sammlung wird gelesen. Diese Liste füllt sich, sobald sie bereit ist."
L["Reading your collection. This list fills in when it's ready, because Best to get now depends on what you have collected."] = "Eure Sammlung wird gelesen. Diese Liste füllt sich, sobald sie bereit ist, weil die Sortierung Jetzt am besten erhältlich davon abhängt, was Ihr gesammelt habt."
L["Nothing missing"] = "Nichts fehlt"
L["You've collected all %d decor Homestead knows about."] = "Ihr habt alle %d Dekorationen gesammelt, die Homestead kennt."
L["Nothing you can get right now"] = "Gerade nichts erhältlich"
L["Everything you're missing needs a reputation, achievement or quest first, is sold only during an event, or is sold only to the %s."] = "Alles, was Euch fehlt, erfordert zuerst einen Ruf, einen Erfolg oder eine Quest, wird nur während eines Ereignisses verkauft oder nur an die %s."
L["Everything you're missing needs a reputation, achievement or quest first, or is sold only during an event."] = "Alles, was Euch fehlt, erfordert zuerst einen Ruf, einen Erfolg oder eine Quest oder wird nur während eines Ereignisses verkauft."
L["Collection not read yet"] = "Sammlung noch nicht gelesen"
L["Collection not refreshed this session"] = "Sammlung in dieser Sitzung nicht aktualisiert"
L["Homestead hasn't read this character's decor collection yet, so it can't tell what you're missing. It reads it shortly after you log in. If this message stays, open the Housing Dashboard once."] = "Homestead hat die Dekorationssammlung dieses Charakters noch nicht gelesen und kann daher nicht sagen, was Euch fehlt. Sie wird kurz nach dem Einloggen gelesen. Bleibt diese Meldung bestehen, öffnet einmal die Behausungsübersicht."
L["These filters need your collection, which Homestead hasn't read yet. If this stays, open the Housing Dashboard once."] = "Diese Filter benötigen Eure Sammlung, die Homestead noch nicht gelesen hat. Bleibt dies so, öffnet einmal die Behausungsübersicht."
L["No results"] = "Keine Ergebnisse"
L["%d hidden by '%s' (%d collected, %d %s only)."] = "%d ausgeblendet durch '%s' (%d gesammelt, %d nur %s)."
L["%d hidden by '%s' (%d collected, %d %s only, %d %s only)."] = "%d ausgeblendet durch '%s' (%d gesammelt, %d nur %s, %d nur %s)."
L["%d hidden by '%s' (%d collected)."] = "%d ausgeblendet durch '%s' (%d gesammelt)."
L["%s or the %s"] = "%s oder die %s"

-------------------------------------------------------------------------------
-- Decor Browser: Summary
-------------------------------------------------------------------------------
L["What can I get now?"] = "Was kann ich jetzt bekommen?"
L["Decor this character can buy or earn today, best first."] = "Dekoration, die dieser Charakter heute kaufen oder verdienen kann, die beste zuerst."
L["Can get now means this character can get it today: the right faction, no requirement left to meet, and enough gold or currency to pay. Gold-only and cheaper items come first. Use See all for the full list."] = "Jetzt erhältlich heißt: Dieser Charakter kann es heute bekommen, mit der richtigen Fraktion, ohne offene Voraussetzung und mit genug Gold oder Währung zum Bezahlen. Reine Goldpreise und günstigere Gegenstände stehen zuerst. „Alles anzeigen“ zeigt die ganze Liste."
L["Show"] = "Anzeigen"
L["%s and %d more"] = "%s und %d weitere"
L["See all you can get now (%d)"] = "Alles anzeigen, was jetzt erhältlich ist (%d)"
L["Sold here in %s"] = "Hier verkauft in %s"
L["Sold on %s"] = "Verkauft auf %s"
L["%s: Active Now"] = "%s: jetzt aktiv"
L["Gold"] = "Gold"
L["Gold only"] = "Nur Gold"
L["Gold only, no requirements left"] = "Nur Gold, keine Voraussetzungen mehr"
L["No requirements left"] = "Keine Voraussetzungen mehr"
L["Reading your collection"] = "Die Sammlung wird gelesen"
L["Your Collection Status"] = "Status Eurer Sammlung"
L["Decor quests"] = "Dekor-Quests"
L["Your decor quests and where you stand."] = "Eure Dekor-Quests und Euer Stand."
L["Daily"] = "Täglich"
L["Weekly"] = "Wöchentlich"
L["Done today"] = "Heute erledigt"
L["Done this week"] = "Diese Woche erledigt"
L["Not done"] = "Nicht erledigt"
L["In progress"] = "In Arbeit"
L["Ready to turn in"] = "Bereit zur Abgabe"
L["Ask The Last Architect"] = "Den letzten Architekten fragen"
L["%d of %d hunt decor still to find"] = "%d von %d Schatzsuche-Dekor noch zu finden"
L["All %d hunt decor collected"] = "Das gesamte Schatzsuche-Dekor (%d) gesammelt"
L["%d of %d gift decor not collected"] = "%d von %d Geschenk-Dekor nicht gesammelt"
L["All %d gift decor collected"] = "Das gesamte Geschenk-Dekor (%d) gesammelt"
L["From The Last Architect"] = "Vom letzten Architekten"
L["Resets in %s"] = "Wird zurückgesetzt in %s"
L["No decor quests to show right now."] = "Gerade keine Dekor-Quests anzuzeigen."
L["All of today's decor quests are done. New ones at the next reset."] = "Alle heutigen Dekor-Quests sind erledigt. Neue gibt es nach dem nächsten Reset."
L["Decor Treasure Hunt"] = "Decor Treasure Hunt"
L["A Curated Gift"] = "A Curated Gift"
-- end: Summary

-------------------------------------------------------------------------------
-- Decor Browser: Catalog
-------------------------------------------------------------------------------
L["All decor"] = "Alle Dekoration"
L["Filters"] = "Filter"
L["Name"] = "Name"
L["Sort: %s"] = "Sortierung: %s"
L["Furnishings"] = "Möbel"
L["Structural"] = "Strukturen"
L["Accents"] = "Akzente"
L["Lighting"] = "Beleuchtung"
L["Neither collected nor not collected"] = "Weder gesammelt noch nicht gesammelt"
L["Sources: %s"] = "Quellen: %s"
L["Filtered: %s"] = "Gefiltert: %s"
L["(+%d more)"] = "(+%d weitere)"
-- end: Catalog

-------------------------------------------------------------------------------
-- Decor Browser: Sources
-------------------------------------------------------------------------------
L["%d decor"] = "%d Dekorationen"
L["No decor"] = "Keine Dekoration"
L["%d can get now"] = "%d jetzt erhältlich"
L["Holiday event"] = "Feiertagsereignis"
L["%s only: can't buy on this character"] = "Nur %s: Auf diesem Charakter nicht kaufbar"
L["Confirmed by a scan on %s"] = "Durch einen Scan bestätigt am %s"
L["Decor from this source"] = "Dekoration aus dieser Quelle"
L["No decor is recorded here. If this source gives decor, report it below."] = "Hier ist keine Dekoration verzeichnet. Wenn diese Quelle Dekoration gibt, meldet es unten."
L["Dig site in %s"] = "Grabungsstelle in %s"
L["No events active right now. Event decor is sold only while its event runs."] = "Gerade sind keine Ereignisse aktiv. Ereignis-Dekoration gibt es nur, solange das Ereignis läuft."
L["Nothing matches your search."] = "Nichts entspricht Eurer Suche."
L["%d match, %s"] = "%d Treffer, %s"
L["%d matches, %s"] = "%d Treffer, %s"
L["Nothing to show here."] = "Hier gibt es nichts anzuzeigen."
L["Collapse all"] = "Alle einklappen"
L["Expand all"] = "Alle ausklappen"
L["Currency"] = "Währung"
L["Wares"] = "Waren"
L["Corners: state top right, bonus top left, event bottom left, copies bottom right."] = "Ecken: Status oben rechts, Bonus oben links, Ereignis unten links, Exemplare unten rechts."
L["Collection unknown"] = "Gesammelt: unbekannt"
L["Totals exclude promotional decor and decor with unknown collection status."] = "Aktionsdekorationen und Dekorationen mit unbekanntem Sammlungsstatus sind in den Gesamtzahlen nicht enthalten."
L["Tile markers"] = "Markierungen auf Feldern"
L["Top right"] = "Oben rechts"
L["Top left"] = "Oben links"
L["Bottom left"] = "Unten links"
L["Bottom right"] = "Unten rechts"
L["Collected: it's in your collection"] = "Gesammelt: Es ist in Eurer Sammlung"
L["Can get now: this character can get it today"] = "Jetzt erhältlich: Dieser Charakter kann es heute bekommen"
L["Not enough: this character can't pay for it yet"] = "Nicht genug: Dieser Charakter kann es noch nicht bezahlen"
L["Locked: a requirement isn't met yet"] = "Gesperrt: Eine Voraussetzung ist noch nicht erfüllt"
L["Opposite faction only: this character's faction can't get it"] = "Nur andere Fraktion: Die Fraktion dieses Charakters kann es nicht bekommen"
L["Event only: available while its event runs"] = "Nur bei Event: Erhältlich, solange sein Event läuft"
L["Its event is active now"] = "Sein Event ist gerade aktiv"
L["How many you have collected, placed and stored"] = "Wie viele Ihr gesammelt habt, platziert und gelagert"
L["Left-click: details"] = "Linksklick: Details"
L["Right-click: open in the Housing Dashboard"] = "Rechtsklick: in der Behausungsübersicht öffnen"
L["Right-click: Housing Dashboard unavailable in combat"] = "Rechtsklick: Behausungsübersicht im Kampf nicht verfügbar"
L["%s; %s"] = "%s; %s"
L["%s · %s"] = "%s · %s"
L["Start:"] = "Start:"
L["Use %s"] = "%s benutzen"
-- end: Sources

-------------------------------------------------------------------------------
-- Decor Browser: Item
-------------------------------------------------------------------------------
L["Vendor:"] = "Händler:"
L["Achievement:"] = "Erfolg:"
L["Quest:"] = "Quest:"
L["Recipe:"] = "Rezept:"
L["Drop:"] = "Beute:"
L["Event:"] = "Ereignis:"
L["Starts in %s"] = "Beginnt in %s"
L["Daily from The Last Architect"] = "Täglich von The Last Architect"
L["Can get now here"] = "Hier jetzt erhältlich"
L["Where to get it"] = "Wo man es bekommt"
L["Show achievement"] = "Erfolg zeigen"
L["Show quest"] = "Quest zeigen"
L["Show recipe"] = "Rezept zeigen"
L["Show drop"] = "Beute zeigen"
L["Show event"] = "Ereignis zeigen"
L["%s (done)"] = "%s (erledigt)"
L["%s (not yet)"] = "%s (noch nicht)"
L["Can't check this requirement yet"] = "Diese Voraussetzung kann noch nicht geprüft werden"
L["Active Now: %s"] = "Jetzt aktiv: %s"
L["Show 3D Preview"] = "3D-Vorschau anzeigen"
L["desc_browser_model3d"] = "Zeigt auf der Seite eines Gegenstands im Homestead Hub ein 3D-Modell."
-- end: Item

-------------------------------------------------------------------------------
-- Dashboard, Options, and Context Menu
-------------------------------------------------------------------------------
L["All Milestones Complete!"] = "Alle Meilensteine abgeschlossen!"
L["Next Milestone: %.0f / %d (%d needed)"] = "Nächster Meilenstein: %.0f / %d (%d benötigt)"
L["%s: Collected %d/%d"] = "%s: Gesammelt %d/%d"
L["Attach to Map"] = "An Karte anheften"
L["Detach Panel"] = "Fenster lösen"
L["Puts the Homestead Panel back on the edge of the world map."] = "Heftet das Homestead-Fenster wieder an den Rand der Weltkarte."
L["Moves the Homestead Panel into its own window. Choose Attach to Map to put it back."] = "Löst das Homestead-Fenster in ein eigenes Fenster. Wählt \"An Karte anheften\", um es zurückzusetzen."
L["Open Settings"] = "Einstellungen öffnen"
L["Open Homestead Options"] = "Homestead-Optionen öffnen"
L["Default (10)"] = "Standard (10)"
