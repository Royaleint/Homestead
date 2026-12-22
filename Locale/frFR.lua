--[[
    Homestead - Locale: French (FR)
    Machine-translated — contributions welcome
]]

local _, HA = ...

if GetLocale() ~= "frFR" then return end

-- Override translated keys; enUS fallbacks remain for missing entries
local L = HA.L

-------------------------------------------------------------------------------
-- Tooltip
-------------------------------------------------------------------------------
L["Used in %d known recipe for decor you haven't collected"] = "Utilisé dans %d recette connue pour un élément de décoration non obtenu"
L["Used in %d known recipes for decor you haven't collected"] = "Utilisé dans %d recettes connues pour des éléments de décoration non obtenus"
L["or"] = "ou"

-------------------------------------------------------------------------------
-- Options
-------------------------------------------------------------------------------
L["Homestead"] = "Homestead"
L["Homestead Options"] = "Options de Homestead"
L["Collection Markers"] = "Marqueurs"
L["Tooltips"] = "Encadrés d’aide"

L["Show Minimap Button"] = "Afficher le bouton de la minicarte"
L["Show Collection Markers"] = "Activer les marqueurs"
L["Show on Bags"] = "Afficher dans les sacs"
L["Show on Bank"] = "Afficher dans la banque"
L["Show on Vendors"] = "Afficher chez les marchands"
L["Show on Housing Catalog"] = "Afficher dans le catalogue des logis"
L["Marker Size"] = "Taille des icônes"
L["Marker Position"] = "Position des icônes"
L["Show Opposite Faction Vendors"] = "Afficher les vendeurs de la faction adverse"

L["Enable Tooltip Additions"] = "Activer les ajouts aux bulles d’aide"
L["Show Source Information"] = "Afficher les informations sur les sources"
L["Show Vendor Details"] = "Détails des vendeurs (bulles d’aide)"

L["Show Map Pins"] = "Afficher les repères sur la carte"
L["Show Minimap Pins"] = "Afficher les repères sur la minicarte"
L["Use TomTom for Waypoints"] = "Utiliser TomTom pour les points de passage"
L["Use Built-In Waypoints"] = "Utiliser les points de passage du jeu"
L["Auto-Create Waypoints"] = "Créer un point de passage au clic"
L["Waypoint Key"] = "Touche de modification (navigation)"

-------------------------------------------------------------------------------
-- Minimap Tooltip
-------------------------------------------------------------------------------
L["Collection: %d/%d"] = "Collection : %d/%d"
L["Vendors nearby: %d"] = "Vendeurs à proximité : %d"
L["Vendors scanned: %d"] = "Vendeurs analysés : %d"
L["Left-Click: Toggle Homestead Hub"] = "|cFFFFFFFFClic gauche :|r Afficher/masquer le Homestead Hub"
L["Right-Click: Open options"] = "|cFFFFFFFFClic droit :|r Ouvrir les options"
L["Toggle options"] = "Afficher/masquer les options"
L["Left-Click: Toggle options"] = "|cFFFFFFFFClic gauche :|r Afficher/masquer les options"
L["Right-Click: Toggle Homestead Panel in Own Window"] = "|cFFFFFFFFClic droit :|r Détacher/fermer le panneau des vendeurs"

-------------------------------------------------------------------------------
-- Slash Commands
-------------------------------------------------------------------------------
L["Homestead Commands:"] = "Commandes de Homestead :"

-------------------------------------------------------------------------------
-- Slash Command Feedback
-------------------------------------------------------------------------------
L["Map pins refreshed."] = "Repères de la carte actualisés."
L["No active waypoint."] = "Aucun point de passage actif."
L["Waypoint cleared."] = "Point de passage supprimé."
L["Vendor database contains %d vendors."] = "La base de données des vendeurs contient %d vendeurs."
L["Use /hs vendor <name or zone> to search."] = "Utilisez /hs vendor <nom ou zone> pour rechercher."
L["No vendors found matching: %s"] = "Aucun vendeur ne correspond à : %s"
L["Found %d vendor(s) matching: %s"] = "%d vendeur(s) trouvé(s) pour : %s"
L["... and %d more."] = "... et %d de plus."

-------------------------------------------------------------------------------
-- Messages
-------------------------------------------------------------------------------
L["Debug mode: %s"] = "Mode débogage : %s"
L["ON"] = "Activé"
L["OFF"] = "Désactivé"
L["Unknown command: %s"] = "Commande inconnue : %s"
L["Type /hs help for a list of commands."] = "Tapez /hs help pour afficher la liste des commandes."

-------------------------------------------------------------------------------
-- Version Check
-------------------------------------------------------------------------------
L["Your Homestead version is out-of-date."] = "Votre version de Homestead est obsolète."
L["Version %s (%s) can be downloaded at CurseForge, Wago, or GitHub Releases."] = "La version %s (%s) peut être téléchargée sur CurseForge, Wago ou GitHub Releases."
L["Homestead version: %s (%s)"] = "Version de Homestead : %s (%s)"
L["Newest version seen this session: %s (%s)"] = "Version la plus récente vue durant cette session : %s (%s)"
L["No newer version seen this session."] = "Aucune version plus récente vue durant cette session."
L["Version-check notifications: %s"] = "Notifications de vérification de version : %s"

-------------------------------------------------------------------------------
-- Map Side Panel
-------------------------------------------------------------------------------
L["All"] = "Tout"
L["Vendor"] = "Vendeur"
L["Vendors"] = "Vendeurs"
L["Decor (search)"] = "Décor"
L["Show all %d results"] = "Montrer les %d résultats"
L["Quest"] = "Quête"
L["Achievement"] = "Haut fait"
L["Profession"] = "Métier"
L["Event"] = "Évènement"
L["Drop"] = "Butin"
L["Treasure"] = "Trésor"
L["Zone Collection Progress"] = "Progression de la collection de la zone"
L["Continent Collection Progress"] = "Progression de la collection du continent"
L["Global Collection Progress"] = "Progression globale de la collection"
L["Click to preview"] = "Cliquez pour afficher un aperçu"

-------------------------------------------------------------------------------
-- Output Window
-------------------------------------------------------------------------------
L["Output"] = "Résultat"
L["Select All"] = "Tout sélectionner"
L["All text selected. Press Ctrl+C to copy to clipboard."] = "Tout le texte est sélectionné. Appuyez sur Ctrl+C pour le copier dans le presse-papiers."

-------------------------------------------------------------------------------
-- Options - Names
-------------------------------------------------------------------------------
L["Show Pin Decor Details"] = "Détails des objets (repères de vendeur)"

L["Auto-Scan Vendors"] = "Analyser automatiquement les vendeurs"
L["Vendor Visibility"] = "Visibilité des vendeurs"
L["Show Holiday Vendors"] = "Afficher les vendeurs d’évènement"
L["Show Fully-Collected Vendors"] = "Vendeurs dont tout est obtenu"
L["desc_map_filter_completed_vendors"] = "Décochez pour masquer les repères des vendeurs dont vous avez obtenu tous les éléments de décoration."
L["Pin Appearance"] = "Apparence des repères"
L["Pin Color"] = "Couleur des repères"
L["Custom Color"] = "Couleur personnalisée"
L["Show Accessibility Glow"] = "Afficher la lueur d’accessibilité"
L["Collected Decor Style"] = "Style des objets possédés"
L["Show Collection Status"] = "Afficher le statut de possession"
L["Show Requirements"] = "Afficher les prérequis"
L["Show All Sources"] = "Afficher toutes les sources"
L["Map Pins"] = "Repères de la carte"
L["Show Homestead Panel"] = "Panneau des vendeurs sur la carte du monde"
L["Decor Source Filter"] = "Filtre de sources du panneau des vendeurs"
L["Join Panel to Map"] = "Intégrer à la bordure de la carte"
L["World Map Zone Badges"] = "Badges de zone sur la carte du monde"
L["World Map Pin Size"] = "Taille des repères sur la carte du monde"
L["Show Collection Counts"] = "Afficher les compteurs de collection"
L["Show Elevation Arrows"] = "Afficher les flèches d’altitude"
L["Minimap Nearby-Zone Pins"] = "Minicarte : repères des zones voisines"
L["Minimap Pin Size"] = "Taille des repères sur la minicarte"
L["Waypoints"] = "Points de passage"
L["Show Milestone Progress"] = "Paliers dans le tableau de bord des logis"
L["Inventory"] = "Inventaire"
L["Housing Catalog"] = "Catalogue des logis"

-------------------------------------------------------------------------------
-- Options - Descriptions
-------------------------------------------------------------------------------
L["desc_minimap_button"] = "Affiche ou masque le bouton de la minicarte"
L["desc_auto_scan_vendors"] = "Analyse automatiquement l’inventaire des marchands pour relever les éléments de décoration de logis lors de vos visites chez les vendeurs. La désactivation peut légèrement améliorer les performances à l’ouverture des marchands."
L["desc_options_general"] = "Comportement général de l’addon, accès par la minicarte, analyse des vendeurs et apparence des repères."
L["desc_options_overlays"] = "Marqueurs de collection affichés sur les sacs, la banque, les marchands et le catalogue des logis."
L["desc_options_tooltips"] = "Détails supplémentaires sur la possession, les sources, les prérequis et les vendeurs, ajoutés aux bulles d’aide des objets et des repères."
L["desc_options_world_map"] = "Repères des vendeurs sur la carte du monde, badges de zone, comportement du panneau latéral et affichage des repères."
L["desc_options_minimap"] = "Repères des vendeurs à proximité, flèches d’altitude et comportement des points de passage sur la minicarte."
L["desc_options_endeavors"] = "Progression des initiatives de logis affichée dans le tableau de bord des logis de Blizzard."
L["desc_vendor_visibility_section"] = "Choisissez quels groupes de vendeurs apparaissent sur les cartes et dans les totaux de collection."
L["desc_pin_appearance_section"] = "Réglez la couleur et l’aperçu des repères de vendeurs de Homestead."
L["desc_overlay_inventory_section"] = "Affiche les marqueurs de collection sur les emplacements d’objets hors du catalogue des logis."
L["desc_overlay_merchant_section"] = "Marque les éléments de décoration obtenus lorsque vous parcourez les objets des vendeurs."
L["desc_overlay_catalog_section"] = "Gérez les marqueurs, les surbrillances et le style des objets obtenus dans le catalogue des logis."
L["desc_tooltip_map_pins_section"] = "Choisissez le niveau de détail sur les vendeurs dans les bulles d’aide des repères."
L["desc_minimap_waypoints_section"] = "Configurez TomTom et les points de passage du jeu lors des clics sur la carte et sur les vendeurs."
L["desc_opposite_faction"] = "Affiche les vendeurs de la faction adverse avec l’emblème de leur faction. Utile pour les collectionneurs qui veulent voir tous les vendeurs disponibles."
L["desc_event_vendors"] = "Affiche sur la carte les repères des vendeurs des évènements saisonniers lorsque leur évènement est actif (par ex. Fête lunaire)"
L["desc_pin_color"] = "Choisissez une couleur pour les repères de la carte et de la minicarte."
L["desc_custom_color"] = "Choisissez une couleur de base personnalisée pour les repères de la carte"
L["desc_enable_overlays"] = "Ajoute de petites icônes et des surbrillances aux éléments de décoration partout dans le jeu pour voir d’un coup d’œil ceux que vous avez obtenus. Désactiver cette option masque tous les marqueurs de Homestead."
L["desc_icon_size"] = "Règle la taille des icônes de collection sur les emplacements d’objets."
L["desc_icon_position"] = "Coin de l’emplacement d’objet où se trouve l’icône de collection."
L["desc_show_on_bags"] = "Ajoute une icône |A:homestone-minimap-icon:16:16|a aux éléments de décoration de vos sacs, colorée pour indiquer si vous avez obtenu chacun d’eux. Fonctionne avec les sacs par défaut, Baganator et BetterBags."
L["desc_show_on_bank"] = "Marque les éléments de décoration de votre banque pour voir ceux que vous avez déjà obtenus."
L["desc_show_on_merchant"] = "Ajoute une icône |A:homestone-minimap-icon:16:16|a aux éléments de décoration des vendeurs, colorée pour indiquer si vous avez obtenu chacun d’eux."
L["desc_show_on_housing_catalog"] = "Marque les objets du catalogue des logis avec des icônes de collection indiquant l’origine de chaque objet.\n\n|A:auctionhouse-icon-coin-gold:16:16|a Vendeur\n|A:QuestNormal:16:16|a Quête\n|A:UI-Achievement-Shield-NoPoints:16:16|a Haut fait\n|A:UI-HUD-MicroMenu-Professions-Mouseover:16:16|a Métier\n|A:UI-HUD-Calendar-1-Up:16:16|a Évènement\n|A:Crosshair_lootall_64:16:16|a Butin\n|A:hearthsteel-icon-32x32:16:16|a Boutique Battle.net"
L["desc_accessibility_glow"] = "Ajoute une lueur colorée en bordure des objets du catalogue des logis : vert pour les objets possédés, jaune pour ceux que vous pouvez obtenir et rouge pour ceux bloqués par des prérequis que vous ne remplissez pas encore."
L["desc_owned_item_style"] = "Choisissez l’apparence des objets obtenus dans le catalogue des logis. Surbrillance verte affiche la lueur par défaut, Atténué les estompe et Coche ajoute une petite coche verte. Choisissez Aucun pour les laisser inchangés."
L["desc_enable_tooltips"] = "Ajoute les informations de Homestead aux bulles d’aide des objets lorsque vous survolez des éléments de décoration. Désactiver cette option supprime tous les ajouts aux bulles d’aide."
L["desc_show_ownership"] = "Ajoute une ligne aux bulles d’aide indiquant si vous avez déjà obtenu un élément de décoration."
L["desc_show_source"] = "Indique comment obtenir un élément de décoration : vendeurs, quêtes, hauts faits, métiers, évènements et butin."
L["desc_show_requirements"] = "Affiche les prérequis d’achat, comme la réputation, l’accomplissement de quêtes ou les hauts faits nécessaires pour acheter un objet."
L["desc_show_all_sources"] = "Liste toutes les façons connues d’obtenir un objet au lieu de la seule meilleure source disponible. Utile quand un objet peut s’obtenir auprès de plusieurs vendeurs, quêtes ou autres sources."
L["desc_vendor_details"] = "Affiche l’inventaire complet d’un vendeur et votre progression de collection lorsque vous survolez son repère. Désactivez pour une bulle d’aide plus simple avec le seul nom du vendeur."
L["desc_vendor_pin_item_details"] = "Affiche dans les bulles d’aide des repères les icônes des autres sources de chaque objet et son coût chez le vendeur, ainsi que le nombre d’objets disponibles uniquement chez un vendeur. Désactivez pour une bulle d’aide plus simple listant seulement le nom des objets."
L["desc_show_map_pins"] = "Affiche l’emplacement des vendeurs sur la carte du monde"
L["desc_show_map_side_panel"] = "Affiche à côté de la carte du monde un panneau latéral listant les vendeurs et la progression de collection de la zone actuelle"
L["desc_source_filter"] = "Filtre les nombres d’objets du panneau latéral et les grilles développées selon la source d’obtention. La visibilité des vendeurs sur la carte n’est pas modifiée."
L["desc_integrate_map_border"] = "Fusionne la bordure supérieure du panneau avec celle de la carte du monde pour un rendu homogène. Désactivez si vous utilisez une interface personnalisée (ElvUI, GW2, etc.) qui entre en conflit."
L["desc_zone_badges"] = "Affiche sur la carte du monde le nombre de vendeurs par zone, réparti sur les continents, au lieu d’un total unique par continent."
L["desc_world_pin_size"] = "Règle la taille des repères de vendeurs sur la carte du monde. La valeur par défaut (20) correspond aux icônes de points d’intérêt de Blizzard."
L["desc_show_pin_counts"] = "Affiche le nombre d’objets obtenus/total sur les repères de vendeurs (par ex. 3/12). Désactivez pour alléger la carte."
L["desc_show_minimap_pins"] = "Affiche l’emplacement des vendeurs sur la minicarte avec des flèches d’altitude"
L["desc_elevation_arrows"] = "Affiche des flèches directionnelles sur les repères de la minicarte lorsqu’un vendeur se trouve au-dessus ou en dessous de vous"
L["desc_cross_zone_mode"] = "Gère les repères de la minicarte provenant d’autres zones. Auto réduit les repères supplémentaires dans les zones urbaines denses pour des déplacements plus fluides."
L["desc_minimap_pin_size"] = "Règle la taille des repères de vendeurs sur la minicarte. Augmentez-la si les repères sont difficiles à voir, ou réduisez-la pour alléger la minicarte."
L["desc_waypoint_info"] = "TomTom affiche une flèche directionnelle à l’écran et nécessite l’installation de l’addon TomTom. Le système du jeu ajoute un repère de destination sur la carte du monde. Les deux peuvent être actifs en même temps."
L["desc_use_tomtom"] = "Utilise l’addon TomTom pour les flèches de points de passage (s’il est installé)"
L["desc_use_native_waypoints"] = "Utilise le système de points de passage intégré de WoW avec un repère cartographique"
L["desc_auto_waypoint"] = "Crée automatiquement un point de passage lorsque vous cliquez sur un vendeur dans la liste ou sur la carte"
L["desc_navigate_modifier"] = "Maintenez cette touche en cliquant pour créer un point de passage (si la création automatique est désactivée)"
L["desc_milestone_xp"] = "Affiche la progression en EXP du prochain palier dans l’onglet Initiatives du tableau de bord des logis de Blizzard. Désactivez si vous utilisez un autre addon pour cela (par ex. Endeavor Simple Progress Tracker)."

-------------------------------------------------------------------------------
-- Options - Select Values
-------------------------------------------------------------------------------
-- Pin colors
L["Default (Gold)"] = "Par défaut (or)"
L["Bright Green"] = "Vert vif"
L["Ice Blue"] = "Bleu glacier"
L["Light Blue"] = "Bleu clair"
L["Purple"] = "Violet"
L["Pink"] = "Rose"
L["Red"] = "Rouge"
L["Cyan"] = "Bleu cyan"
L["White"] = "Blanc"
L["Yellow"] = "Jaune"
L["Custom..."] = "Personnalisée..."

-- Icon anchor positions
L["Top Left"] = "En haut à gauche"
L["Top Right"] = "En haut à droite"
L["Bottom Left"] = "En bas à gauche"
L["Bottom Right"] = "En bas à droite"
L["Center"] = "Centre"

-- Owned item styles
L["Green Highlight"] = "Surbrillance verte (par défaut)"
L["None"] = "Aucun"
L["Dimmed"] = "Atténué"
L["Checkmark"] = "Coche"

-- Source filter
L["All Sources"] = "Toutes les sources"

-- Minimap cross-zone mode
L["Auto"] = "Auto (recommandé)"
L["Current Zone Only"] = "Zone actuelle uniquement"
L["Nearby Zones"] = "Toujours afficher les zones voisines"

-- Navigate modifier
L["None (always)"] = "Aucune (toujours)"

-- Misc
L["Approximate Map Appearance"] = "Aperçu approximatif sur la carte"
L["Catalog scan is on cooldown. Try again in a few seconds."] = "L’analyse du catalogue est en recharge. Réessayez dans quelques secondes."
L["A catalog scan is already in progress."] = "Une analyse du catalogue est déjà en cours."

-------------------------------------------------------------------------------
-- Decor Browser: data adapter
-------------------------------------------------------------------------------
L["Unknown"] = "Inconnu"
L["A vendor"] = "Un marchand"
L["Required"] = "Requis"
L["Unknown faction"] = "Faction inconnue"
L["This Character"] = "Ce personnage"
L["Not Your Profession"] = "Pas votre métier"
L["Skill Too Low"] = "Niveau de compétence trop bas"
L["Recipe Known"] = "Recette apprise"
L["Recipe Unknown"] = "Recette non apprise"
L["Other requirement"] = "Autre prérequis"
L["Source unknown"] = "Source inconnue"
L["Item %d"] = "Objet %d"
L["%s, %s"] = "%s, %s"
L["%s: %s"] = "%s : %s"
L["%s with %s"] = "%s auprès de %s"
L["Renown Rank %d with %s"] = "Rang de renom %d auprès de %s"
L["Level %s"] = "Niveau %s"
L["Achievement: %s"] = "Haut fait : %s"
L["Quest: %s"] = "Quête : %s"
L["Promotion: %s"] = "Promotion : %s"
L["Profession: %s"] = "Métier : %s"
L["Profession: %s rank %s"] = "Métier : %s, rang %s"
L["Vendor: %s"] = "Vendeur : %s"
L["Vendor: %s, %s"] = "Vendeur : %s, %s"
L["Crafted: %s - %s"] = "Fabriqué : %s - %s"
L["Drops from %s"] = "Butin de %s"
L["Drops from %s (%s)"] = "Butin de %s (%s)"
L["Event: %s"] = "Évènement : %s"
L["Event: %s - %s"] = "Évènement : %s - %s"
L["Other source"] = "Autre source"
L["Profession requirement"] = "Prérequis de métier"
L["Profession rank requirement"] = "Prérequis de rang de métier"
L["Purchase gated"] = "Achat verrouillé"
L["Requires %s"] = "Nécessite %s"
L["%s (until %s)"] = "%s (jusqu'à %s)"
L["Shop: %s"] = "Boutique en jeu : %s"
L["Twitch Drop"] = "Drop Twitch"
L["Charity Pack"] = "Pack caritatif"
L["Promotion"] = "Promotion"
L["Not currently sold"] = "Actuellement non vendu"
L["%s / %s"] = "%s / %s"
L["%s (%s)"] = "%s (%s)"
L["Source:"] = "Source :"
L["Faction:"] = "Faction :"
L["Status:"] = "État :"
L["Available"] = "Disponible"
L["Locked"] = "Verrouillé"
L["Not Collected"] = "Non obtenu"
L["Opposite faction only"] = "Autre faction uniquement"
L["Vendor Price:"] = "Prix du vendeur :"
L["Shop Price:"] = "Prix en boutique en jeu :"
L["Pack:"] = "Pack :"
L["Currency:"] = "Monnaie :"
L["Available until:"] = "Disponible jusqu'à :"
L["In-Game Shop"] = "Boutique en jeu"
L["N/A"] = "N/D"
L["Unknown Vendor"] = "Vendeur inconnu"
L["Unknown Location"] = "Position inconnue"
L["Unknown Quest"] = "Quête inconnue"
L["Unknown Achievement"] = "Haut fait inconnu"
L["Unknown Recipe"] = "Recette inconnue"
L["Unknown Event"] = "Évènement inconnu"
L["Holiday Vendor"] = "Vendeur de l'évènement"
L["Unknown Promotion"] = "Promotion inconnue"
L["Active Now"] = "Actif maintenant"
L["Not Active"] = "Inactif"
L["Your renown: %s / %s"] = "Votre renom : %s / %s"
L["Your standing: %s / %s"] = "Votre réputation : %s / %s"
L["Your %s: %s"] = "Votre niveau en %s : %s"
L["Completing this grants one copy; price applies to additional copies"] = "L'accomplir accorde un exemplaire ; le prix s'applique aux exemplaires supplémentaires"
L["No longer obtainable"] = "N'est plus obtenable"
L["Promotion reward: %s"] = "Récompense de promotion : %s"
L["Promotion reward: %s, through %s"] = "Récompense de promotion : %s, jusqu'à %s"
L["Vendor access: Opposite-faction vendor on this character"] = "Accès au vendeur : vendeur de la faction adverse pour ce personnage"
L["Hold Shift for details"] = "Maintenez MAJ pour les détails"
L["Not yet mapped by Homestead"] = "Pas encore répertorié par Homestead"

-- Decor Browser: visuals and widgets
L["Set waypoint"] = "Placer un point de passage"

-- Decor Browser: window and navigation
L["Homestead Hub"] = "Homestead Hub"
L["Overview"] = "Aperçu"
L["Decor"] = "Catalogue"
L["Back"] = "Retour"
L["Other Vendors"] = "Autres vendeurs"
L["Collected: %d/%d"] = "%d sur %d collectés"
L["Completed: %d/%d"] = "%d sur %d terminés"
L["Reagents"] = "Composants"
L["%d needed"] = "%d requis"
L["Help"] = "Aide"
L["Hide Collected and Opposite Faction"] = "Masquer collecté et faction adverse"
L["Hide Locked"] = "Masquer les verrouillés"
L["Hide decor with unmet requirements. Decor with unknown requirements stays visible."] = "Masque les éléments de décoration dont vous ne remplissez pas les prérequis. Ceux dont les prérequis sont inconnus restent visibles."
L["%d hidden by '%s'."] = "%d masqués par « %s »."
L["%s and %s"] = "%s et %s"
L["Hides decor you have collected, vendors with nothing left to collect, and anything only the opposite faction can get."] = "Masque les décors collectés, les vendeurs qui n'ont plus rien à collecter et tout ce que seule la faction adverse peut obtenir."
L["Opens a page explaining this window."] = "Ouvre une page qui explique cette fenêtre."
L["The Homestead Hub opens once Homestead has finished loading."] = "Le Homestead Hub s’ouvrira une fois Homestead entièrement chargé."
L["Collection"] = "Collection"
L["Placed"] = "Posés"
L["In storage"] = "En réserve"
L["Not yet redeemed"] = "Pas encore récupéré"
L["Counts not loaded yet"] = "Totaux pas encore chargés"
L["Source"] = "Source"
L["Price"] = "Prix"

-- Decor Browser: shop and item pages
L["Holiday: %s"] = "Saisonnier : %s"
L["Rotates with the %s Endeavor"] = "Change avec l’initiative %s"
L["Rotates with neighborhood Endeavors"] = "Change avec les initiatives du quartier"
L["Endeavor"] = "Initiative"
L["Not available in combat"] = "Indisponible en combat"
L["Item: %s (%d)"] = "Objet : %s (%d)"
L["Record ID: %s"] = "ID d’enregistrement : %s"
L["none"] = "aucun"
L["no location"] = "aucun emplacement"
L["map %d at %.1f, %.1f"] = "carte %d en %.1f, %.1f"
L["Vendor %d: %s, %s, %s"] = "Vendeur %d : %s, %s, %s"
L["Client: %s (%s)"] = "Client : %s (%s)"
L["Homestead: %s"] = "Homestead : %s"

-- Decor Browser: entry points
L["Toggle Homestead Hub"] = "Afficher/masquer le Homestead Hub"
L["Open the Homestead Hub, or bind a key under Keybindings > Homestead"] = "Ouvre le Homestead Hub, ou assignez une touche dans Raccourcis > Homestead"
L["Minimap button"] = "Bouton de la minicarte"
L["Open options"] = "Ouvrir les options"
L["Right-click minimap button"] = "Clic droit sur le bouton de la minicarte"
L["Open the Homestead Panel in its own window"] = "Ouvrir le panneau indépendant des vendeurs"
L["Left-click opens the Homestead Hub, right-click opens options"] = "Le clic gauche ouvre le Homestead Hub, le clic droit ouvre les options"
L["The Homestead Hub is not available yet."] = "Le Homestead Hub n’est pas encore disponible."

-- Welcome window
L["Find every decor vendor on your map and see what you've collected before you buy."] = "Trouvez chaque vendeur de décoration sur votre carte et voyez ce que vous avez déjà collecté avant d’acheter."
L["What Homestead Does"] = "Ce que fait Homestead"
L["Every decor vendor pinned on your world map and minimap, with badges showing how much decor you still need per zone."] = "Chaque vendeur de décoration est repéré sur votre carte du monde et votre minicarte, avec des pastilles indiquant combien d’objets il vous reste à obtenir par zone."
L["Homestead Panel"] = "Panneau latéral de la carte"
L["Click the Homestead button on the world map to open the Homestead Panel listing that zone's vendors, then click any vendor to browse their wares and see what you still need. Open it in its own window with |cFF00FF00/hs panel|r."] = "Cliquez sur le bouton Homestead de la carte du monde pour ouvrir le panneau latéral listant les vendeurs de la zone, puis cliquez sur un vendeur pour parcourir ses marchandises et voir ce qu’il vous manque. Détachez-le en fenêtre indépendante avec |cFF00FF00/hs panel|r."
L["Tooltips Expanded"] = "Encadrés d’aide enrichis"
L["All decor in the Housing Catalog gets tooltips showing where it comes from (vendor, quest, achievement, profession, or drop), what its price is, and what you need to unlock it, so you never have to leave the game to look something up."] = "Chaque objet du catalogue des logis affiche un encadré d’aide indiquant son origine (vendeur, quête, haut fait, métier ou butin), son prix et ce qu’il faut pour le débloquer, afin de ne jamais avoir à quitter le jeu pour vous renseigner."
L["Key Commands"] = "Commandes principales"
L["Show all commands"] = "Afficher toutes les commandes"
L["Report bugs or wrong vendor info on GitHub using the link below."] = "Signalez les bugs ou les informations erronées sur les vendeurs sur GitHub via le lien ci-dessous."
L["Report issues (GitHub):"] = "Signaler un problème (GitHub) :"
L["CurseForge:"] = "CurseForge :"
L["Don't show this again"] = "Ne plus afficher"
L["Let's Decorate!"] = "À vos décors !"

-------------------------------------------------------------------------------
-- Decor Browser: source and vendor labels
-------------------------------------------------------------------------------
L["Achievements"] = "Hauts faits"
L["Quests"] = "Quêtes"
L["Professions"] = "Métiers"
L["Drops"] = "Butins"
L["Events"] = "Évènements"
L["Talebound"] = "Talebound"
L["Other"] = "Autre"
L["Location unknown"] = "Emplacement non enregistré"
L["Requires"] = "Nécessite"

-------------------------------------------------------------------------------
-- Decor Browser: states and shared parts
-------------------------------------------------------------------------------
L["Collected"] = "Collecté"
L["Can get now"] = "Obtenable maintenant"
L["Requires: %s"] = "Requiert : %s"
L["Not enough: %s"] = "Pas assez : %s"
L["(%1$s has %2$s)"] = "(%1$s a %2$s)"
L["%s only"] = "%s uniquement"
L["Counting…"] = "Décompte…"
L["Best to get now"] = "Meilleur à obtenir maintenant"
L["Search decor"] = "Rechercher un décor"
L["More vendors here"] = "Plus de vendeurs ici"
L["Reset filters"] = "Réinitialiser les filtres"
L["Show what's missing"] = "Afficher ce qui manque"
L["Sort by name"] = "Trier par nom"
L["Show them"] = "Les afficher"
L["Show vendor"] = "Afficher le marchand"
L["Report a Problem"] = "Signaler un problème"
L["Reading your collection. This list fills in when it's ready."] = "Lecture de votre collection. Cette liste se remplira dès que ce sera prêt."
L["Reading your collection. This list fills in when it's ready, because Best to get now depends on what you have collected."] = "Lecture de votre collection. Cette liste se remplira dès que ce sera prêt, car Meilleur à obtenir maintenant dépend de ce que vous avez collecté."
L["Nothing missing"] = "Rien ne manque"
L["You've collected all %d decor Homestead knows about."] = "Vous avez collecté les %d décors que Homestead connaît."
L["Nothing you can get right now"] = "Rien d'obtenable pour le moment"
L["Everything you're missing needs a reputation, achievement or quest first, is sold only during an event, or is sold only to the %s."] = "Tout ce qui vous manque exige d'abord une réputation, un haut fait ou une quête, n'est vendu que pendant un événement, ou n'est vendu qu'à l'autre faction (%s)."
L["Everything you're missing needs a reputation, achievement or quest first, or is sold only during an event."] = "Tout ce qui vous manque exige d'abord une réputation, un haut fait ou une quête, ou n'est vendu que pendant un événement."
L["Collection not read yet"] = "Collection non lue"
L["Collection not refreshed this session"] = "Collection non actualisée durant cette session"
L["Homestead hasn't read this character's decor collection yet, so it can't tell what you're missing. It reads it shortly after you log in. If this message stays, open the Housing Dashboard once."] = "Homestead n'a pas encore lu la collection de décors de ce personnage et ne peut donc pas savoir ce qui vous manque. Elle est lue peu après la connexion. Si ce message persiste, ouvrez une fois le tableau de bord de l'habitation."
L["These filters need your collection, which Homestead hasn't read yet. If this stays, open the Housing Dashboard once."] = "Ces filtres ont besoin de votre collection, que Homestead n'a pas encore lue. Si cela persiste, ouvrez une fois le tableau de bord de l'habitation."
L["No results"] = "Aucun résultat"
L["%d hidden by '%s' (%d collected, %d %s only)."] = "%d masqués par '%s' (%d collectés, %d pour %s uniquement)."
L["%d hidden by '%s' (%d collected, %d %s only, %d %s only)."] = "%d masqués par '%s' (%d collectés, %d pour %s uniquement, %d pour %s uniquement)."
L["%d hidden by '%s' (%d collected)."] = "%d masqués par '%s' (%d collectés)."
L["%s or the %s"] = "%s ou %s"

-------------------------------------------------------------------------------
-- Decor Browser: Summary
-------------------------------------------------------------------------------
L["What can I get now?"] = "Que puis-je obtenir maintenant ?"
L["Decor this character can buy or earn today, best first."] = "Les décors que ce personnage peut acheter ou gagner aujourd'hui, les meilleurs d'abord."
L["Can get now means this character can get it today: the right faction, no requirement left to meet, and enough gold or currency to pay. Gold-only and cheaper items come first. Use See all for the full list."] = "Obtenable maintenant signifie que ce personnage peut l'obtenir aujourd'hui : bonne faction, aucune condition restante et assez d'or ou de monnaie pour payer. Les objets payables en or seul et les moins chers viennent en premier. Utilisez Afficher tout pour voir la liste complète."
L["Show"] = "Afficher"
L["%s and %d more"] = "%s et %d autre(s)"
L["See all you can get now (%d)"] = "Afficher tout ce que vous pouvez obtenir maintenant (%d)"
L["Sold here in %s"] = "Vendu ici, à %s"
L["Sold on %s"] = "Vendu sur %s"
L["%s: Active Now"] = "%s : actif maintenant"
L["Gold"] = "Or"
L["Gold only"] = "Or uniquement"
L["Gold only, no requirements left"] = "Or uniquement, plus aucune condition"
L["No requirements left"] = "Plus aucune condition"
L["Reading your collection"] = "Lecture de votre collection"
L["Your Collection Status"] = "État de votre collection"
L["Decor quests"] = "Quêtes de décor"
L["Your decor quests and where you stand."] = "Vos quêtes de décor et où vous en êtes."
L["Daily"] = "Quotidienne"
L["Weekly"] = "Hebdomadaire"
L["Done today"] = "Terminée aujourd'hui"
L["Done this week"] = "Terminée cette semaine"
L["Not done"] = "À faire"
L["In progress"] = "En cours"
L["Ready to turn in"] = "À rendre"
L["Ask The Last Architect"] = "Demandez à L'architecte ultime"
L["%d of %d hunt decor still to find"] = "%d sur %d décors de la chasse encore à trouver"
L["All %d hunt decor collected"] = "Les %d décors de la chasse sont collectés"
L["%d of %d gift decor not collected"] = "%d sur %d décors du cadeau non collectés"
L["All %d gift decor collected"] = "Les %d décors du cadeau sont collectés"
L["From The Last Architect"] = "De L'architecte ultime"
L["Resets in %s"] = "Réinitialisation dans %s"
L["No decor quests to show right now."] = "Aucune quête de décor à afficher pour le moment."
L["All of today's decor quests are done. New ones at the next reset."] = "Toutes les quêtes de décor du jour sont terminées. De nouvelles arrivent à la prochaine réinitialisation."
L["Decor Treasure Hunt"] = "Decor Treasure Hunt"
L["A Curated Gift"] = "A Curated Gift"
-- end: Summary

-------------------------------------------------------------------------------
-- Decor Browser: Catalog
-------------------------------------------------------------------------------
L["All decor"] = "Tous les décors"
L["Filters"] = "Filtres"
L["Name"] = "Nom"
L["Sort: %s"] = "Tri : %s"
L["Furnishings"] = "Mobilier"
L["Structural"] = "Structures"
L["Accents"] = "Accents"
L["Lighting"] = "Éclairage"
L["Neither collected nor not collected"] = "Ni collecté ni non collecté"
L["Sources: %s"] = "Provenances : %s"
L["Filtered: %s"] = "Filtré : %s"
L["(+%d more)"] = "(+%d autres)"
-- end: Catalog

-------------------------------------------------------------------------------
-- Decor Browser: Sources
-------------------------------------------------------------------------------
L["%d decor"] = "%d décors"
L["No decor"] = "Aucun décor"
L["%d can get now"] = "%d obtenables maintenant"
L["Holiday event"] = "Évènement festif"
L["%s only: can't buy on this character"] = "%s uniquement : achat impossible avec ce personnage"
L["Confirmed by a scan on %s"] = "Confirmé par un scan le %s"
L["Decor from this source"] = "Décors de cette source"
L["No decor is recorded here. If this source gives decor, report it below."] = "Aucun décor n'est enregistré ici. Si cette source donne des décors, signalez-le ci-dessous."
L["Dig site in %s"] = "Site de fouille à %s"
L["No events active right now. Event decor is sold only while its event runs."] = "Aucun évènement actif pour le moment. Les décors d'évènement ne sont vendus que pendant l'évènement."
L["Nothing matches your search."] = "Rien ne correspond à votre recherche."
L["%d match, %s"] = "%d résultat, %s"
L["%d matches, %s"] = "%d résultats, %s"
L["Nothing to show here."] = "Rien à afficher ici."
L["Collapse all"] = "Tout réduire"
L["Expand all"] = "Tout développer"
L["Currency"] = "Monnaie"
L["Wares"] = "Marchandises"
L["Corners: state top right, bonus top left, event bottom left, copies bottom right."] = "Coins : état en haut à droite, bonus en haut à gauche, événement en bas à gauche, exemplaires en bas à droite."
L["Collection unknown"] = "Collecté : inconnu"
L["Totals exclude promotional decor and decor with unknown collection status."] = "Les totaux excluent les éléments de décoration promotionnels et ceux dont l’état dans la collection est inconnu."
L["Tile markers"] = "Marqueurs des cases"
L["Top right"] = "En haut à droite"
L["Top left"] = "En haut à gauche"
L["Bottom left"] = "En bas à gauche"
L["Bottom right"] = "En bas à droite"
L["Collected: it's in your collection"] = "Collecté : il est dans votre collection"
L["Can get now: this character can get it today"] = "Obtenable maintenant : ce personnage peut l'obtenir aujourd'hui"
L["Not enough: this character can't pay for it yet"] = "Pas assez : ce personnage ne peut pas encore le payer"
L["Locked: a requirement isn't met yet"] = "Verrouillé : une condition n'est pas encore remplie"
L["Opposite faction only: this character's faction can't get it"] = "Autre faction uniquement : la faction de ce personnage ne peut pas l'obtenir"
L["Event only: available while its event runs"] = "Événement uniquement : disponible pendant son événement"
L["Its event is active now"] = "Son événement est actif en ce moment"
L["How many you have collected, placed and stored"] = "Combien vous en avez collecté, placés et rangés"
L["Left-click: details"] = "Clic gauche : détails"
L["Right-click: open in the Housing Dashboard"] = "Clic droit : ouvrir dans le tableau de bord des logis"
L["Right-click: Housing Dashboard unavailable in combat"] = "Clic droit : tableau de bord des logis indisponible en combat"
L["%s; %s"] = "%s; %s"
L["%s · %s"] = "%s · %s"
L["Start:"] = "Début :"
L["Use %s"] = "Utiliser %s"
-- end: Sources

-------------------------------------------------------------------------------
-- Decor Browser: Item
-------------------------------------------------------------------------------
L["Vendor:"] = "Vendeur :"
L["Achievement:"] = "Haut fait :"
L["Quest:"] = "Quête :"
L["Recipe:"] = "Recette :"
L["Drop:"] = "Butin :"
L["Event:"] = "Évènement :"
L["Starts in %s"] = "Commence à %s"
L["Daily from The Last Architect"] = "Quotidienne de The Last Architect"
L["Can get now here"] = "Disponible maintenant ici"
L["Where to get it"] = "Où l'obtenir"
L["Show achievement"] = "Afficher le haut fait"
L["Show quest"] = "Afficher la quête"
L["Show recipe"] = "Afficher la recette"
L["Show drop"] = "Afficher le butin"
L["Show event"] = "Afficher l'évènement"
L["%s (done)"] = "%s (fait)"
L["%s (not yet)"] = "%s (pas encore)"
L["Can't check this requirement yet"] = "Impossible de vérifier ce prérequis pour l'instant"
L["Active Now: %s"] = "Actif maintenant : %s"
L["Show 3D Preview"] = "Afficher l'aperçu 3D"
L["desc_browser_model3d"] = "Affiche un modèle 3D de l'objet sur sa page dans le Homestead Hub."
-- end: Item

-------------------------------------------------------------------------------
-- Dashboard, Options, and Context Menu
-------------------------------------------------------------------------------
L["All Milestones Complete!"] = "Tous les paliers terminés !"
L["Next Milestone: %.0f / %d (%d needed)"] = "Prochain palier : %.0f / %d (%d requis)"
L["%s: Collected %d/%d"] = "%s : %d/%d obtenus"
L["Attach to Map"] = "Attacher à la carte"
L["Detach Panel"] = "Détacher le panneau"
L["Puts the Homestead Panel back on the edge of the world map."] = "Replace le panneau Homestead sur le bord de la carte du monde."
L["Moves the Homestead Panel into its own window. Choose Attach to Map to put it back."] = "Place le panneau Homestead dans sa propre fenêtre. Choisissez \"Attacher à la carte\" pour le remettre."
L["Open Settings"] = "Ouvrir les paramètres"
L["Open Homestead Options"] = "Ouvrir les options de Homestead"
L["Default (10)"] = "Par défaut (10)"
