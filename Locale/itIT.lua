--[[
    Homestead - Locale: Italian (itIT)
    Machine-translated, contributions welcome.
]]

local _, HA = ...

if GetLocale() ~= "itIT" then return end

-- Override translated keys; enUS fallbacks remain for missing entries
local L = HA.L

-------------------------------------------------------------------------------
-- Tooltip
-------------------------------------------------------------------------------
L["Used in %d known recipe for decor you haven't collected"] = "Usato in %d ricetta nota per decorazioni non ancora ottenute"
L["Used in %d known recipes for decor you haven't collected"] = "Usato in %d ricette note per decorazioni non ancora ottenute"
L["or"] = "o"

-------------------------------------------------------------------------------
-- Options
-------------------------------------------------------------------------------
L["Homestead"] = "Homestead"
L["Homestead Options"] = "Opzioni di Homestead"
L["Collection Markers"] = "Indicatori"
L["Tooltips"] = "Descrizioni"

L["Show Minimap Button"] = "Mostra pulsante sulla minimappa"
L["Show Collection Markers"] = "Attiva indicatori"
L["Show on Bags"] = "Mostra nelle sacche"
L["Show on Bank"] = "Mostra in banca"
L["Show on Vendors"] = "Mostra presso i mercanti"
L["Show on Housing Catalog"] = "Mostra nel Catalogo degli Alloggi"
L["Marker Size"] = "Dimensioni icona"
L["Marker Position"] = "Posizione icona"
L["Show Opposite Faction Vendors"] = "Mostra mercanti della fazione opposta"

L["Enable Tooltip Additions"] = "Attiva aggiunte alle descrizioni"
L["Show Source Information"] = "Mostra informazioni sull'origine"
L["Show Vendor Details"] = "Mostra dettagli mercante nelle descrizioni"

L["Show Map Pins"] = "Mostra segnalini sulla mappa"
L["Show Minimap Pins"] = "Mostra segnalini sulla minimappa"
L["Use TomTom for Waypoints"] = "Usa TomTom per le tappe"
L["Use Built-In Waypoints"] = "Usa le tappe del gioco"
L["Auto-Create Waypoints"] = "Crea tappa automaticamente al clic"
L["Waypoint Key"] = "Tasto modificatore per la navigazione"

-------------------------------------------------------------------------------
-- Minimap Tooltip
-------------------------------------------------------------------------------
L["Collection: %d/%d"] = "Raccolta: %d/%d"
L["Vendors nearby: %d"] = "Mercanti nelle vicinanze: %d"
L["Vendors scanned: %d"] = "Mercanti scansionati: %d"
L["Left-Click: Toggle Homestead Hub"] = "|cFFFFFFFFClic sinistro:|r Mostra/nascondi Homestead Hub"
L["Right-Click: Open options"] = "|cFFFFFFFFClic destro:|r Apri le opzioni"
L["Toggle options"] = "Mostra/nascondi opzioni"
L["Left-Click: Toggle options"] = "|cFFFFFFFFClic sinistro:|r Mostra/nascondi opzioni"
L["Right-Click: Toggle Homestead Panel in Own Window"] = "|cFFFFFFFFClic destro:|r Stacca/chiudi pannello mercanti"

-------------------------------------------------------------------------------
-- Slash Commands
-------------------------------------------------------------------------------
L["Homestead Commands:"] = "Comandi di Homestead:"

-------------------------------------------------------------------------------
-- Slash Command Feedback
-------------------------------------------------------------------------------
L["Map pins refreshed."] = "Segnalini sulla mappa aggiornati."
L["No active waypoint."] = "Nessuna tappa attiva."
L["Waypoint cleared."] = "Tappa rimossa."
L["Vendor database contains %d vendors."] = "Il database dei mercanti contiene %d mercanti."
L["Use /hs vendor <name or zone> to search."] = "Usa /hs vendor <nome o zona> per cercare."
L["No vendors found matching: %s"] = "Nessun mercante trovato per: %s"
L["Found %d vendor(s) matching: %s"] = "Mercanti trovati (%d) per: %s"
L["... and %d more."] = "... e altri %d."

-------------------------------------------------------------------------------
-- Messages
-------------------------------------------------------------------------------
L["Debug mode: %s"] = "Modalità debug: %s"
L["ON"] = "Attivato"
L["OFF"] = "Disattivato"
L["Unknown command: %s"] = "Comando sconosciuto: %s"
L["Type /hs help for a list of commands."] = "Digita /hs help per l'elenco dei comandi."

-------------------------------------------------------------------------------
-- Version Check
-------------------------------------------------------------------------------
L["Your Homestead version is out-of-date."] = "La tua versione di Homestead non è aggiornata."
L["Version %s (%s) can be downloaded at CurseForge, Wago, or GitHub Releases."] = "La versione %s (%s) può essere scaricata da CurseForge, Wago o GitHub Releases."
L["Homestead version: %s (%s)"] = "Versione di Homestead: %s (%s)"
L["Newest version seen this session: %s (%s)"] = "Versione più recente vista in questa sessione: %s (%s)"
L["No newer version seen this session."] = "Nessuna versione più recente vista in questa sessione."
L["Version-check notifications: %s"] = "Notifiche di controllo versione: %s"

-------------------------------------------------------------------------------
-- Map Side Panel
-------------------------------------------------------------------------------
L["All"] = "Tutti"
L["Vendor"] = "Mercanti"
L["Vendors"] = "Mercanti"
L["Decor (search)"] = "Decorazioni"
L["Show all %d results"] = "Mostra tutti i %d risultati"
L["Quest"] = "Missioni"
L["Achievement"] = "Imprese"
L["Profession"] = "Professioni"
L["Event"] = "Evento"
L["Drop"] = "Bottino"
L["Treasure"] = "Tesori"
L["Zone Collection Progress"] = "Progresso raccolta della zona"
L["Continent Collection Progress"] = "Progresso raccolta del continente"
L["Global Collection Progress"] = "Progresso raccolta globale"
L["Click to preview"] = "Clicca per l'anteprima"

-------------------------------------------------------------------------------
-- Output Window
-------------------------------------------------------------------------------
L["Output"] = "Risultato"
L["Select All"] = "Seleziona tutto"
L["All text selected. Press Ctrl+C to copy to clipboard."] = "Tutto il testo è selezionato. Premi Ctrl+C per copiarlo negli appunti."

-------------------------------------------------------------------------------
-- Options - Names
-------------------------------------------------------------------------------
L["Show Pin Decor Details"] = "Dettagli oggetti nei segnalini mercante"

L["Auto-Scan Vendors"] = "Scansione automatica dei mercanti"
L["Vendor Visibility"] = "Visibilità dei mercanti"
L["Show Holiday Vendors"] = "Mostra mercanti degli eventi"
L["Show Fully-Collected Vendors"] = "Mercanti con tutto ottenuto"
L["desc_map_filter_completed_vendors"] = "Deseleziona per nascondere i segnalini dei mercanti di cui hai ottenuto tutte le decorazioni."
L["Pin Appearance"] = "Aspetto dei segnalini"
L["Pin Color"] = "Colore segnalini"
L["Custom Color"] = "Colore personalizzato"
L["Show Accessibility Glow"] = "Mostra bagliore di accessibilità"
L["Collected Decor Style"] = "Stile oggetti posseduti"
L["Show Collection Status"] = "Mostra stato di possesso"
L["Show Requirements"] = "Mostra requisiti"
L["Show All Sources"] = "Mostra tutte le origini"
L["Map Pins"] = "Segnalini sulla mappa"
L["Show Homestead Panel"] = "Mostra pannello mercanti sulla mappa"
L["Decor Source Filter"] = "Filtro origine del pannello mercanti"
L["Join Panel to Map"] = "Integra con il bordo della mappa"
L["World Map Zone Badges"] = "Contrassegni delle zone sulla mappa"
L["World Map Pin Size"] = "Dimensioni segnalini sulla mappa"
L["Show Collection Counts"] = "Mostra conteggi della raccolta"
L["Show Elevation Arrows"] = "Mostra frecce di altitudine"
L["Minimap Nearby-Zone Pins"] = "Segnalini zone vicine sulla minimappa"
L["Minimap Pin Size"] = "Dimensioni segnalini sulla minimappa"
L["Waypoints"] = "Tappe"
L["Show Milestone Progress"] = "Mostra traguardi nel Pannello dell'Alloggio"
L["Inventory"] = "Inventario"
L["Housing Catalog"] = "Catalogo degli Alloggi"

-------------------------------------------------------------------------------
-- Options - Descriptions
-------------------------------------------------------------------------------
L["desc_minimap_button"] = "Mostra o nasconde il pulsante sulla minimappa"
L["desc_auto_scan_vendors"] = "Scansiona automaticamente la merce dei mercanti che visiti per raccogliere dati sulle decorazioni degli alloggi. Disattivare l'opzione può migliorare leggermente le prestazioni quando apri la finestra di un mercante."
L["desc_options_general"] = "Comportamento principale dell'addon, accesso dalla minimappa, scansione dei mercanti e aspetto dei segnalini sulla mappa."
L["desc_options_overlays"] = "Indicatori di raccolta mostrati nelle sacche, in banca, presso i mercanti e nel Catalogo degli Alloggi."
L["desc_options_tooltips"] = "Dettagli aggiuntivi su possesso, origine, requisiti e mercanti nelle descrizioni degli oggetti e dei segnalini sulla mappa."
L["desc_options_world_map"] = "Segnalini dei mercanti sulla mappa, contrassegni delle zone, comportamento del pannello laterale e visualizzazione dei segnalini."
L["desc_options_minimap"] = "Segnalini dei mercanti vicini, frecce di altitudine e comportamento delle tappe sulla minimappa."
L["desc_options_endeavors"] = "Progresso delle Iniziative degli alloggi mostrato nel Pannello dell'Alloggio di Blizzard."
L["desc_vendor_visibility_section"] = "Scegli quali gruppi di mercanti compaiono sulle mappe e nei totali della raccolta."
L["desc_pin_appearance_section"] = "Regola il colore e l'anteprima dei segnalini dei mercanti di Homestead."
L["desc_overlay_inventory_section"] = "Mostra gli indicatori di raccolta sugli spazi degli oggetti al di fuori del Catalogo degli Alloggi."
L["desc_overlay_merchant_section"] = "Segna le decorazioni ottenute mentre sfogli la merce dei mercanti."
L["desc_overlay_catalog_section"] = "Gestisci indicatori, evidenziazioni e stile degli oggetti ottenuti nel Catalogo degli Alloggi."
L["desc_tooltip_map_pins_section"] = "Scegli quanti dettagli sui mercanti compaiono nelle descrizioni dei segnalini sulla mappa."
L["desc_minimap_waypoints_section"] = "Configura TomTom e il comportamento delle tappe native quando clicchi sulla mappa o su un mercante."
L["desc_opposite_faction"] = "Mostra i mercanti della fazione opposta con il loro emblema di fazione. Utile ai collezionisti più accaniti per vedere tutti i mercanti disponibili."
L["desc_event_vendors"] = "Mostra sulla mappa i segnalini dei mercanti delle festività stagionali quando il loro evento è attivo (es. Festa della Luna)"
L["desc_pin_color"] = "Scegli un colore per i segnalini sulla mappa e sulla minimappa."
L["desc_custom_color"] = "Scegli un colore di base personalizzato per i segnalini sulla mappa"
L["desc_enable_overlays"] = "Aggiunge piccole icone ed evidenziazioni alle decorazioni in tutto il gioco, così puoi capire a colpo d'occhio quali hai già ottenuto. Disattivando l'opzione nascondi ovunque tutti gli indicatori di Homestead."
L["desc_icon_size"] = "Regola la grandezza delle icone di raccolta sugli spazi degli oggetti."
L["desc_icon_position"] = "L'angolo dello spazio dell'oggetto in cui si trova l'icona di raccolta."
L["desc_show_on_bags"] = "Aggiunge l'icona |A:homestone-minimap-icon:16:16|a alle decorazioni nelle tue sacche, colorata per indicare se hai già ottenuto ciascuna di esse. Funziona con le sacche predefinite, Baganator e BetterBags."
L["desc_show_on_bank"] = "Segna le decorazioni nella tua banca, così puoi vedere quali hai già ottenuto."
L["desc_show_on_merchant"] = "Aggiunge l'icona |A:homestone-minimap-icon:16:16|a alle decorazioni presso i mercanti, colorata per indicare se hai già ottenuto ciascuna di esse."
L["desc_show_on_housing_catalog"] = "Segna gli oggetti nel Catalogo degli Alloggi con icone di raccolta che indicano da dove proviene ciascun oggetto.\n\n|A:auctionhouse-icon-coin-gold:16:16|a Mercanti\n|A:QuestNormal:16:16|a Missioni\n|A:UI-Achievement-Shield-NoPoints:16:16|a Imprese\n|A:UI-HUD-MicroMenu-Professions-Mouseover:16:16|a Professioni\n|A:UI-HUD-Calendar-1-Up:16:16|a Evento\n|A:Crosshair_lootall_64:16:16|a Bottino\n|A:hearthsteel-icon-32x32:16:16|a Negozio di Battle.net"
L["desc_accessibility_glow"] = "Aggiunge un bagliore colorato al bordo degli oggetti del Catalogo degli Alloggi: verde per quelli posseduti, giallo per quelli che puoi ottenere e rosso per quelli bloccati da requisiti che non hai ancora soddisfatto."
L["desc_owned_item_style"] = "Scegli come appaiono gli oggetti ottenuti nel Catalogo degli Alloggi. Evidenziazione verde mostra il bagliore predefinito, Attenuati li rende sbiaditi e Segno di spunta aggiunge un piccolo segno verde. Scegli Nessuno per lasciarli invariati."
L["desc_enable_tooltips"] = "Aggiunge informazioni di Homestead alle descrizioni degli oggetti quando passi il puntatore sulle decorazioni. Disattivando l'opzione rimuovi tutte le aggiunte alle descrizioni."
L["desc_show_ownership"] = "Aggiunge una riga alle descrizioni che indica se hai già ottenuto una decorazione."
L["desc_show_source"] = "Mostra come ottenere una decorazione: mercanti, missioni, imprese, professioni, eventi e bottino."
L["desc_show_requirements"] = "Mostra i requisiti d'acquisto, come reputazione, completamento di missioni o imprese, necessari per comprare un oggetto."
L["desc_show_all_sources"] = "Elenca tutti i modi noti per ottenere un oggetto invece della sola origine migliore disponibile. Utile quando un oggetto può essere ottenuto da più mercanti, missioni o altre origini."
L["desc_vendor_details"] = "Mostra l'intera merce di un mercante e il tuo progresso di raccolta quando passi il puntatore sul suo segnalino. Disattiva l'opzione per una descrizione più semplice con il solo nome del mercante."
L["desc_vendor_pin_item_details"] = "Nelle descrizioni dei segnalini mostra per ogni oggetto le icone delle origini alternative e il costo presso il mercante, oltre al numero di oggetti venduti solo dai mercanti. Disattiva l'opzione per una descrizione più semplice con i soli nomi degli oggetti."
L["desc_show_map_pins"] = "Mostra le posizioni dei mercanti sulla mappa"
L["desc_show_map_side_panel"] = "Mostra un pannello laterale sulla mappa con l'elenco dei mercanti e il progresso di raccolta della zona attuale"
L["desc_source_filter"] = "Filtra per origine i conteggi degli oggetti e le griglie espanse del pannello laterale. La visibilità dei mercanti sulla mappa non cambia."
L["desc_integrate_map_border"] = "Unisce il bordo superiore del pannello al bordo della mappa per un aspetto uniforme. Disattiva l'opzione se usi un'interfaccia personalizzata (ElvUI, GW2, ecc.) che crea conflitti."
L["desc_zone_badges"] = "Mostra sulla mappa il numero di mercanti di ogni zona distribuito sui continenti, invece di un unico totale per continente."
L["desc_world_pin_size"] = "Regola le dimensioni dei segnalini dei mercanti sulla mappa. Il valore predefinito (20) corrisponde alle icone dei punti d'interesse di Blizzard."
L["desc_show_pin_counts"] = "Mostra il conteggio degli oggetti ottenuti/totali sui segnalini dei mercanti (es. 3/12). Disattiva l'opzione per ridurre l'ingombro sulla mappa."
L["desc_show_minimap_pins"] = "Mostra le posizioni dei mercanti sulla minimappa con frecce di altitudine"
L["desc_elevation_arrows"] = "Mostra frecce direzionali sui segnalini della minimappa quando un mercante si trova sopra o sotto di te"
L["desc_cross_zone_mode"] = "Gestisce i segnalini della minimappa provenienti da altre zone. Automatico riduce i segnalini extra nelle zone cittadine affollate per un movimento più fluido."
L["desc_minimap_pin_size"] = "Regola le dimensioni dei segnalini dei mercanti sulla minimappa. Aumentale se i segnalini sono difficili da vedere o riducile per diminuire l'ingombro sulla minimappa."
L["desc_waypoint_info"] = "TomTom mostra una freccia direzionale in sovrimpressione e richiede l'installazione dell'addon TomTom. Le tappe native aggiungono un segnalino di destinazione sulla mappa. Entrambi i metodi possono essere attivi contemporaneamente."
L["desc_use_tomtom"] = "Usa l'addon TomTom per le frecce delle tappe (se installato)"
L["desc_use_native_waypoints"] = "Usa il sistema di tappe integrato di WoW con un punto sulla mappa"
L["desc_auto_waypoint"] = "Crea automaticamente una tappa quando clicchi su un mercante nell'elenco o sulla mappa"
L["desc_navigate_modifier"] = "Tieni premuto questo tasto mentre clicchi per creare una tappa (se la tappa automatica è disattivata)"
L["desc_milestone_xp"] = "Mostra il progresso in PE verso il prossimo traguardo nella scheda Iniziative del Pannello dell'Alloggio di Blizzard. Disattiva l'opzione se usi un altro addon per questo (es. Endeavor Simple Progress Tracker)."

-------------------------------------------------------------------------------
-- Options - Select Values
-------------------------------------------------------------------------------
-- Pin colors
L["Default (Gold)"] = "Predefinito (oro)"
L["Bright Green"] = "Verde brillante"
L["Ice Blue"] = "Blu ghiaccio"
L["Light Blue"] = "Azzurro"
L["Purple"] = "Viola"
L["Pink"] = "Rosa"
L["Red"] = "Rosso"
L["Cyan"] = "Ciano"
L["White"] = "Bianco"
L["Yellow"] = "Giallo"
L["Custom..."] = "Personalizzato..."

-- Icon anchor positions
L["Top Left"] = "In alto a sinistra"
L["Top Right"] = "In alto a destra"
L["Bottom Left"] = "In basso a sinistra"
L["Bottom Right"] = "In basso a destra"
L["Center"] = "Al centro"

-- Owned item styles
L["Green Highlight"] = "Evidenziazione verde (predefinito)"
L["None"] = "Nessuno"
L["Dimmed"] = "Attenuati"
L["Checkmark"] = "Segno di spunta"

-- Source filter
L["All Sources"] = "Tutte le origini"

-- Minimap cross-zone mode
L["Auto"] = "Automatico (consigliato)"
L["Current Zone Only"] = "Solo zona attuale"
L["Nearby Zones"] = "Mostra sempre le zone vicine"

-- Navigate modifier
L["None (always)"] = "Nessuno (sempre)"

-- Misc
L["Approximate Map Appearance"] = "Aspetto approssimativo sulla mappa"
L["Catalog scan is on cooldown. Try again in a few seconds."] = "La scansione del catalogo è in tempo di recupero. Riprova tra qualche secondo."
L["A catalog scan is already in progress."] = "Una scansione del catalogo è già in corso."

-------------------------------------------------------------------------------
-- Decor Browser: data adapter
-------------------------------------------------------------------------------
L["Unknown"] = "Sconosciuto"
L["A vendor"] = "Un mercante"
L["Required"] = "Richiesto"
L["Unknown faction"] = "Fazione sconosciuta"
L["This Character"] = "Questo personaggio"
L["Not Your Profession"] = "Non è la tua professione"
L["Skill Too Low"] = "Livello di competenza basso"
L["Recipe Known"] = "Ricetta appresa"
L["Recipe Unknown"] = "Ricetta non appresa"
L["Other requirement"] = "Altro requisito"
L["Source unknown"] = "Origine sconosciuta"
L["Item %d"] = "Oggetto %d"
L["%s, %s"] = "%s, %s"
L["%s: %s"] = "%s: %s"
L["%s with %s"] = "%s presso %s"
L["Renown Rank %d with %s"] = "Grado di fama %d presso %s"
L["Level %s"] = "Livello %s"
L["Achievement: %s"] = "Impresa: %s"
L["Quest: %s"] = "Missione: %s"
L["Promotion: %s"] = "Promozione: %s"
L["Profession: %s"] = "Professione: %s"
L["Profession: %s rank %s"] = "Professione: %s, grado %s"
L["Vendor: %s"] = "Mercante: %s"
L["Vendor: %s, %s"] = "Mercante: %s, %s"
L["Crafted: %s - %s"] = "Creato: %s - %s"
L["Drops from %s"] = "Bottino da %s"
L["Drops from %s (%s)"] = "Bottino da %s (%s)"
L["Event: %s"] = "Evento: %s"
L["Event: %s - %s"] = "Evento: %s - %s"
L["Other source"] = "Altra origine"
L["Profession requirement"] = "Requisito di professione"
L["Profession rank requirement"] = "Requisito di grado della professione"
L["Purchase gated"] = "Acquisto bloccato"
L["Requires %s"] = "Richiede %s"
L["%s (until %s)"] = "%s (fino a %s)"
L["Shop: %s"] = "Negozio: %s"
L["Twitch Drop"] = "Drop Twitch"
L["Charity Pack"] = "Pacchetto benefico"
L["Promotion"] = "Promozione"
L["Not currently sold"] = "Attualmente non in vendita"
L["%s / %s"] = "%s / %s"
L["%s (%s)"] = "%s (%s)"
L["Source:"] = "Fonte:"
L["Faction:"] = "Fazione:"
L["Status:"] = "Stato:"
L["Available"] = "Disponibile"
L["Locked"] = "Bloccato"
L["Not Collected"] = "Non in possesso"
L["Opposite faction only"] = "Solo l'altra fazione"
L["Vendor Price:"] = "Prezzo del mercante:"
L["Shop Price:"] = "Prezzo nel negozio:"
L["Pack:"] = "Pacchetto:"
L["Currency:"] = "Valuta:"
L["Available until:"] = "Disponibile fino a:"
L["In-Game Shop"] = "Negozio"
L["N/A"] = "N/D"
L["Unknown Vendor"] = "Mercante sconosciuto"
L["Unknown Location"] = "Luogo sconosciuto"
L["Unknown Quest"] = "Missione sconosciuta"
L["Unknown Achievement"] = "Impresa sconosciuta"
L["Unknown Recipe"] = "Ricetta sconosciuta"
L["Unknown Event"] = "Evento sconosciuto"
L["Holiday Vendor"] = "Mercante dell'evento"
L["Unknown Promotion"] = "Promozione sconosciuta"
L["Active Now"] = "Attivo ora"
L["Not Active"] = "Non attivo"
L["Your renown: %s / %s"] = "La tua fama: %s / %s"
L["Your standing: %s / %s"] = "La tua reputazione: %s / %s"
L["Your %s: %s"] = "La tua abilità in %s: %s"
L["Completing this grants one copy; price applies to additional copies"] = "Completarlo concede una copia; il prezzo vale per le copie aggiuntive"
L["No longer obtainable"] = "Non più ottenibile"
L["Promotion reward: %s"] = "Ricompensa della promozione: %s"
L["Promotion reward: %s, through %s"] = "Ricompensa della promozione: %s, fino a %s"
L["Vendor access: Opposite-faction vendor on this character"] = "Accesso al mercante: mercante della fazione opposta per questo personaggio"
L["Hold Shift for details"] = "Tieni premuto MAIUSC per i dettagli"
L["Not yet mapped by Homestead"] = "Non ancora mappato da Homestead"

-- Decor Browser: visuals and widgets
L["Set waypoint"] = "Imposta tappa"

-- Decor Browser: window and navigation
L["Homestead Hub"] = "Homestead Hub"
L["Overview"] = "Panoramica"
L["Decor"] = "Catalogo"
L["Back"] = "Indietro"
L["Other Vendors"] = "Altri mercanti"
L["Collected: %d/%d"] = "%d di %d raccolte"
L["Completed: %d/%d"] = "%d di %d completati"
L["Reagents"] = "Reagenti"
L["%d needed"] = "%d necessari"
L["Help"] = "Aiuto"
L["Hide Collected and Opposite Faction"] = "Nascondi già raccolte e fazione opposta"
L["Hide Locked"] = "Nascondi bloccati"
L["Hide decor with unmet requirements. Decor with unknown requirements stays visible."] = "Nasconde le decorazioni di cui non soddisfi i requisiti. Quelle con requisiti sconosciuti restano visibili."
L["%d hidden by '%s'."] = "%d nascosti da '%s'."
L["%s and %s"] = "%s e %s"
L["Hides decor you have collected, vendors with nothing left to collect, and anything only the opposite faction can get."] = "Nasconde le decorazioni raccolte, i mercanti senza più nulla da raccogliere e tutto ciò che solo la fazione opposta può ottenere."
L["Opens a page explaining this window."] = "Apre una pagina che spiega questa finestra."
L["The Homestead Hub opens once Homestead has finished loading."] = "Homestead Hub si apre non appena Homestead ha finito di caricarsi."
L["Collection"] = "Raccolta"
L["Placed"] = "Posizionate"
L["In storage"] = "In deposito"
L["Not yet redeemed"] = "Non ancora riscattato"
L["Counts not loaded yet"] = "Conteggi non ancora caricati"
L["Source"] = "Origine"
L["Price"] = "Prezzo"

-- Decor Browser: shop and item pages
L["Holiday: %s"] = "Stagionale: %s"
L["Rotates with the %s Endeavor"] = "Ruota con l'iniziativa %s"
L["Rotates with neighborhood Endeavors"] = "Ruota con le iniziative del quartiere"
L["Endeavor"] = "Iniziativa"
L["Not available in combat"] = "Non disponibile in combattimento"
L["Item: %s (%d)"] = "Oggetto: %s (%d)"
L["Record ID: %s"] = "ID record: %s"
L["none"] = "nessuno"
L["no location"] = "nessuna posizione"
L["map %d at %.1f, %.1f"] = "mappa %d a %.1f, %.1f"
L["Vendor %d: %s, %s, %s"] = "Mercante %d: %s, %s, %s"
L["Client: %s (%s)"] = "Client: %s (%s)"
L["Homestead: %s"] = "Homestead: %s"

-- Decor Browser: entry points
L["Toggle Homestead Hub"] = "Mostra/nascondi Homestead Hub"
L["Open the Homestead Hub, or bind a key under Keybindings > Homestead"] = "Apre Homestead Hub, oppure assegna un tasto in Assegnazione tasti > Homestead"
L["Minimap button"] = "Pulsante sulla minimappa"
L["Open options"] = "Apri le opzioni"
L["Right-click minimap button"] = "Clic destro sul pulsante della minimappa"
L["Open the Homestead Panel in its own window"] = "Apri il pannello separato dei mercanti"
L["Left-click opens the Homestead Hub, right-click opens options"] = "Il clic sinistro apre Homestead Hub, il clic destro apre le opzioni"
L["The Homestead Hub is not available yet."] = "Homestead Hub non è ancora disponibile."

-- Welcome window
L["Find every decor vendor on your map and see what you've collected before you buy."] = "Trova ogni mercante di decorazioni sulla tua mappa e scopri cosa hai già raccolto prima di comprare."
L["What Homestead Does"] = "Cosa fa Homestead"
L["Every decor vendor pinned on your world map and minimap, with badges showing how much decor you still need per zone."] = "Ogni mercante di decorazioni segnato sulla mappa del mondo e sulla minimappa, con indicatori che mostrano quanti oggetti ti mancano in ogni zona."
L["Homestead Panel"] = "Pannello laterale della mappa"
L["Click the Homestead button on the world map to open the Homestead Panel listing that zone's vendors, then click any vendor to browse their wares and see what you still need. Open it in its own window with |cFF00FF00/hs panel|r."] = "Clicca sul pulsante Homestead sulla mappa del mondo per aprire il pannello laterale con i mercanti della zona, poi clicca su un mercante per sfogliarne le merci e vedere cosa ti manca. Staccalo come finestra indipendente con |cFF00FF00/hs panel|r."
L["Tooltips Expanded"] = "Descrizioni estese"
L["All decor in the Housing Catalog gets tooltips showing where it comes from (vendor, quest, achievement, profession, or drop), what its price is, and what you need to unlock it, so you never have to leave the game to look something up."] = "Ogni oggetto del Catalogo degli Alloggi mostra una descrizione con la sua origine (mercante, missione, impresa, professione o bottino), il suo costo e ciò che serve per sbloccarlo, così non devi mai uscire dal gioco per cercare un'informazione."
L["Key Commands"] = "Comandi principali"
L["Show all commands"] = "Mostra tutti i comandi"
L["Report bugs or wrong vendor info on GitHub using the link below."] = "Segnala bug o dati errati sui mercanti su GitHub tramite il link qui sotto."
L["Report issues (GitHub):"] = "Segnala problemi (GitHub):"
L["CurseForge:"] = "CurseForge:"
L["Don't show this again"] = "Non mostrare più"
L["Let's Decorate!"] = "Si decora!"

-------------------------------------------------------------------------------
-- Decor Browser: source and vendor labels
-------------------------------------------------------------------------------
L["Achievements"] = "Imprese"
L["Quests"] = "Missioni"
L["Professions"] = "Professioni"
L["Drops"] = "Bottini"
L["Events"] = "Eventi"
L["Talebound"] = "Talebound"
L["Other"] = "Altro"
L["Location unknown"] = "Posizione non registrata"
L["Requires"] = "Richiede"

-------------------------------------------------------------------------------
-- Decor Browser: states and shared parts
-------------------------------------------------------------------------------
L["Collected"] = "Raccolto"
L["Can get now"] = "Ottenibile ora"
L["Requires: %s"] = "Richiede: %s"
L["Not enough: %s"] = "Non basta: %s"
L["(%1$s has %2$s)"] = "(%1$s ha %2$s)"
L["%s only"] = "Solo %s"
L["Counting…"] = "Conteggio…"
L["Best to get now"] = "Il meglio da ottenere ora"
L["Search decor"] = "Cerca decorazioni"
L["More vendors here"] = "Altri mercanti qui"
L["Reset filters"] = "Reimposta filtri"
L["Show what's missing"] = "Mostra ciò che manca"
L["Sort by name"] = "Ordina per nome"
L["Show them"] = "Mostrali"
L["Show vendor"] = "Mostra venditore"
L["Report a Problem"] = "Segnala un problema"
L["Reading your collection. This list fills in when it's ready."] = "Lettura della tua collezione. Questo elenco si riempie quando è pronto."
L["Reading your collection. This list fills in when it's ready, because Best to get now depends on what you have collected."] = "Lettura della tua collezione. Questo elenco si riempie quando è pronto, perché Il meglio da ottenere ora dipende da ciò che hai raccolto."
L["Nothing missing"] = "Non manca nulla"
L["You've collected all %d decor Homestead knows about."] = "Hai raccolto tutte le %d decorazioni che Homestead conosce."
L["Nothing you can get right now"] = "Niente da ottenere in questo momento"
L["Everything you're missing needs a reputation, achievement or quest first, is sold only during an event, or is sold only to the %s."] = "Tutto ciò che ti manca richiede prima una reputazione, un'impresa o una missione, è venduto solo durante un evento oppure è venduto solo a: %s."
L["Everything you're missing needs a reputation, achievement or quest first, or is sold only during an event."] = "Tutto ciò che ti manca richiede prima una reputazione, un'impresa o una missione, oppure è venduto solo durante un evento."
L["Collection not read yet"] = "Collezione non ancora letta"
L["Collection not refreshed this session"] = "Collezione non aggiornata in questa sessione"
L["Homestead hasn't read this character's decor collection yet, so it can't tell what you're missing. It reads it shortly after you log in. If this message stays, open the Housing Dashboard once."] = "Homestead non ha ancora letto la collezione di decorazioni di questo personaggio, quindi non può dire cosa ti manca. La legge poco dopo l'accesso. Se questo messaggio resta, apri una volta il pannello dell'alloggio."
L["These filters need your collection, which Homestead hasn't read yet. If this stays, open the Housing Dashboard once."] = "Questi filtri richiedono la tua collezione, che Homestead non ha ancora letto. Se resta così, apri una volta il pannello dell'alloggio."
L["No results"] = "Nessun risultato"
L["%d hidden by '%s' (%d collected, %d %s only)."] = "%d nascosti da '%s' (%d raccolti, %d solo %s)."
L["%d hidden by '%s' (%d collected, %d %s only, %d %s only)."] = "%d nascosti da '%s' (%d raccolti, %d solo %s, %d solo %s)."
L["%d hidden by '%s' (%d collected)."] = "%d nascosti da '%s' (%d raccolti)."
L["%s or the %s"] = "%s o %s"

-------------------------------------------------------------------------------
-- Decor Browser: Summary
-------------------------------------------------------------------------------
L["What can I get now?"] = "Cosa posso ottenere adesso?"
L["Decor this character can buy or earn today, best first."] = "Decorazioni che questo personaggio può comprare o ottenere oggi, le migliori per prime."
L["Can get now means this character can get it today: the right faction, no requirement left to meet, and enough gold or currency to pay. Gold-only and cheaper items come first. Use See all for the full list."] = "Ottenibile ora significa che questo personaggio può ottenerlo oggi: fazione giusta, nessun requisito ancora da soddisfare e abbastanza oro o valuta per pagare. Gli oggetti solo oro e quelli più economici vengono prima. Usa Mostra tutto per l'elenco completo."
L["Show"] = "Mostra"
L["%s and %d more"] = "%s e altri %d"
L["See all you can get now (%d)"] = "Mostra tutto ciò che puoi ottenere ora (%d)"
L["Sold here in %s"] = "Venduto qui a %s"
L["Sold on %s"] = "Venduto su %s"
L["%s: Active Now"] = "%s: attivo ora"
L["Gold"] = "Oro"
L["Gold only"] = "Solo oro"
L["Gold only, no requirements left"] = "Solo oro, nessun requisito rimasto"
L["No requirements left"] = "Nessun requisito rimasto"
L["Reading your collection"] = "Lettura della tua collezione"
L["Your Collection Status"] = "Stato della tua collezione"
L["Decor quests"] = "Missioni di arredo"
L["Your decor quests and where you stand."] = "Le tue missioni di arredo e a che punto sei."
L["Daily"] = "Giornaliera"
L["Weekly"] = "Settimanale"
L["Done today"] = "Fatta oggi"
L["Done this week"] = "Fatta questa settimana"
L["Not done"] = "Da fare"
L["In progress"] = "In corso"
L["Ready to turn in"] = "Pronta da consegnare"
L["Ask The Last Architect"] = "Chiedi a Ultimo Architetto"
L["%d of %d hunt decor still to find"] = "%d su %d decorazioni della caccia ancora da trovare"
L["All %d hunt decor collected"] = "Tutte le %d decorazioni della caccia raccolte"
L["%d of %d gift decor not collected"] = "%d su %d decorazioni del regalo non raccolte"
L["All %d gift decor collected"] = "Tutte le %d decorazioni del regalo raccolte"
L["From The Last Architect"] = "Da Ultimo Architetto"
L["Resets in %s"] = "Si reimposta tra %s"
L["No decor quests to show right now."] = "Nessuna missione di arredo da mostrare al momento."
L["All of today's decor quests are done. New ones at the next reset."] = "Tutte le missioni di arredo di oggi sono completate. Le nuove arrivano al prossimo reset."
L["Decor Treasure Hunt"] = "Decor Treasure Hunt"
L["A Curated Gift"] = "A Curated Gift"
-- end: Summary

-------------------------------------------------------------------------------
-- Decor Browser: Catalog
-------------------------------------------------------------------------------
L["All decor"] = "Tutte le decorazioni"
L["Filters"] = "Filtri"
L["Name"] = "Nome"
L["Sort: %s"] = "Ordina: %s"
L["Furnishings"] = "Arredi"
L["Structural"] = "Strutture"
L["Accents"] = "Accenti"
L["Lighting"] = "Illuminazione"
L["Neither collected nor not collected"] = "Né raccolto né non raccolto"
L["Sources: %s"] = "Fonti: %s"
L["Filtered: %s"] = "Filtrato: %s"
L["(+%d more)"] = "(+%d altri)"
-- end: Catalog

-------------------------------------------------------------------------------
-- Decor Browser: Sources
-------------------------------------------------------------------------------
L["%d decor"] = "%d decorazioni"
L["No decor"] = "Nessuna decorazione"
L["%d can get now"] = "%d ottenibili ora"
L["Holiday event"] = "Evento festivo"
L["%s only: can't buy on this character"] = "Solo %s: non acquistabile con questo personaggio"
L["Confirmed by a scan on %s"] = "Confermato da una scansione il %s"
L["Decor from this source"] = "Decorazioni di questa fonte"
L["No decor is recorded here. If this source gives decor, report it below."] = "Nessuna decorazione registrata qui. Se questa fonte dà decorazioni, segnalalo qui sotto."
L["Dig site in %s"] = "Sito di scavo a %s"
L["No events active right now. Event decor is sold only while its event runs."] = "Nessun evento attivo al momento. Le decorazioni degli eventi si vendono solo mentre l'evento è in corso."
L["Nothing matches your search."] = "Nessun risultato per la tua ricerca."
L["%d match, %s"] = "%d corrispondenza, %s"
L["%d matches, %s"] = "%d corrispondenze, %s"
L["Nothing to show here."] = "Niente da mostrare qui."
L["Collapse all"] = "Riduci tutto"
L["Expand all"] = "Espandi tutto"
L["Currency"] = "Valuta"
L["Wares"] = "Merci"
L["Corners: state top right, bonus top left, event bottom left, copies bottom right."] = "Angoli: stato in alto a destra, bonus in alto a sinistra, evento in basso a sinistra, copie in basso a destra."
L["Collection unknown"] = "Raccolto: sconosciuto"
L["Totals exclude promotional decor and decor with unknown collection status."] = "I totali escludono le decorazioni promozionali e quelle con stato di raccolta sconosciuto."
L["Tile markers"] = "Indicatori delle caselle"
L["Top right"] = "In alto a destra"
L["Top left"] = "In alto a sinistra"
L["Bottom left"] = "In basso a sinistra"
L["Bottom right"] = "In basso a destra"
L["Collected: it's in your collection"] = "Raccolto: è nella tua collezione"
L["Can get now: this character can get it today"] = "Ottenibile ora: questo personaggio può ottenerlo oggi"
L["Not enough: this character can't pay for it yet"] = "Non basta: questo personaggio non può ancora pagarlo"
L["Locked: a requirement isn't met yet"] = "Bloccato: un requisito non è ancora soddisfatto"
L["Opposite faction only: this character's faction can't get it"] = "Solo l'altra fazione: la fazione di questo personaggio non può ottenerlo"
L["Event only: available while its event runs"] = "Solo durante l'evento: disponibile finché il suo evento è in corso"
L["Its event is active now"] = "Il suo evento è attivo ora"
L["How many you have collected, placed and stored"] = "Quanti ne hai raccolti, piazzati e riposti"
L["Left-click: details"] = "Clic sinistro: dettagli"
L["Right-click: open in the Housing Dashboard"] = "Clic destro: apri nel Pannello dell'Alloggio"
L["Right-click: Housing Dashboard unavailable in combat"] = "Clic destro: Pannello dell'Alloggio non disponibile in combattimento"
L["%s; %s"] = "%s; %s"
L["%s · %s"] = "%s · %s"
L["Start:"] = "Inizio:"
L["Use %s"] = "Usa %s"
-- end: Sources

-------------------------------------------------------------------------------
-- Decor Browser: Item
-------------------------------------------------------------------------------
L["Vendor:"] = "Venditore:"
L["Achievement:"] = "Impresa:"
L["Quest:"] = "Missione:"
L["Recipe:"] = "Ricetta:"
L["Drop:"] = "Bottino:"
L["Event:"] = "Evento:"
L["Starts in %s"] = "Inizia a %s"
L["Daily from The Last Architect"] = "Giornaliera da The Last Architect"
L["Can get now here"] = "Ottenibile ora qui"
L["Where to get it"] = "Dove ottenerlo"
L["Show achievement"] = "Mostra impresa"
L["Show quest"] = "Mostra missione"
L["Show recipe"] = "Mostra ricetta"
L["Show drop"] = "Mostra bottino"
L["Show event"] = "Mostra evento"
L["%s (done)"] = "%s (fatto)"
L["%s (not yet)"] = "%s (non ancora)"
L["Can't check this requirement yet"] = "Non è ancora possibile verificare questo requisito"
L["Active Now: %s"] = "Attivo ora: %s"
L["Show 3D Preview"] = "Mostra anteprima 3D"
L["desc_browser_model3d"] = "Mostra un modello 3D dell'oggetto nella sua pagina di Homestead Hub."
-- end: Item

-------------------------------------------------------------------------------
-- Dashboard, Options, and Context Menu
-------------------------------------------------------------------------------
L["All Milestones Complete!"] = "Tutti i traguardi completati!"
L["Next Milestone: %.0f / %d (%d needed)"] = "Prossimo traguardo: %.0f / %d (%d necessari)"
L["%s: Collected %d/%d"] = "%s: Raccolti %d/%d"
L["Attach to Map"] = "Aggancia alla mappa"
L["Detach Panel"] = "Sgancia pannello"
L["Puts the Homestead Panel back on the edge of the world map."] = "Riposiziona il pannello di Homestead sul bordo della mappa del mondo."
L["Moves the Homestead Panel into its own window. Choose Attach to Map to put it back."] = "Sposta il pannello di Homestead in una finestra separata. Scegli \"Aggancia alla mappa\" per riposizionarlo."
L["Open Settings"] = "Apri impostazioni"
L["Open Homestead Options"] = "Apri opzioni di Homestead"
L["Default (10)"] = "Predefinito (10)"
