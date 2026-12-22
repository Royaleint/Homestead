--[[
    Homestead - Locale: Korean (KR)
    Machine-translated — contributions welcome
]]

local _, HA = ...

if GetLocale() ~= "koKR" then return end

-- Override translated keys; enUS fallbacks remain for missing entries
local L = HA.L

-------------------------------------------------------------------------------
-- Tooltip
-------------------------------------------------------------------------------
L["Used in %d known recipe for decor you haven't collected"] = "획득하지 않은 하우징 장식의 알려진 제조법 %d개에 사용됨"
L["Used in %d known recipes for decor you haven't collected"] = "획득하지 않은 하우징 장식의 알려진 제조법 %d개에 사용됨"
L["or"] = "또는"

-------------------------------------------------------------------------------
-- Options
-------------------------------------------------------------------------------
L["Homestead"] = "Homestead"
L["Homestead Options"] = "Homestead 설정"
L["Collection Markers"] = "오버레이"
L["Tooltips"] = "툴팁"

L["Show Minimap Button"] = "미니맵 버튼 표시"
L["Show Collection Markers"] = "오버레이 사용"
L["Show on Bags"] = "가방에 표시"
L["Show on Bank"] = "은행에 표시"
L["Show on Vendors"] = "상인 창에 표시"
L["Show on Housing Catalog"] = "하우징 분류 목록에 표시"
L["Marker Size"] = "아이콘 크기"
L["Marker Position"] = "아이콘 위치"
L["Show Opposite Faction Vendors"] = "상대 진영 상인 표시"

L["Enable Tooltip Additions"] = "툴팁 추가 정보 사용"
L["Show Source Information"] = "획득 방법 정보 표시"
L["Show Vendor Details"] = "툴팁에 상인 세부 정보 표시"

L["Show Map Pins"] = "지도 핀 표시"
L["Show Minimap Pins"] = "미니맵 핀 표시"
L["Use TomTom for Waypoints"] = "웨이포인트에 TomTom 사용"
L["Use Built-In Waypoints"] = "기본 웨이포인트 사용"
L["Auto-Create Waypoints"] = "클릭 시 웨이포인트 자동 생성"
L["Waypoint Key"] = "길 안내 보조 키"

-------------------------------------------------------------------------------
-- Minimap Tooltip
-------------------------------------------------------------------------------
L["Collection: %d/%d"] = "수집품: %d/%d"
L["Vendors nearby: %d"] = "근처 상인: %d"
L["Vendors scanned: %d"] = "스캔한 상인: %d"
L["Left-Click: Toggle Homestead Hub"] = "|cFFFFFFFF왼쪽 클릭:|r Homestead Hub 열기/닫기"
L["Right-Click: Open options"] = "|cFFFFFFFF오른쪽 클릭:|r 설정 창 열기"
L["Toggle options"] = "설정 창 열기/닫기"
L["Left-Click: Toggle options"] = "|cFFFFFFFF왼쪽 클릭:|r 설정 창 열기/닫기"
L["Right-Click: Toggle Homestead Panel in Own Window"] = "|cFFFFFFFF오른쪽 클릭:|r 상인 패널 분리/닫기"

-------------------------------------------------------------------------------
-- Slash Commands
-------------------------------------------------------------------------------
L["Homestead Commands:"] = "Homestead 명령어:"

-------------------------------------------------------------------------------
-- Slash Command Feedback
-------------------------------------------------------------------------------
L["Map pins refreshed."] = "지도 핀을 새로 고쳤습니다."
L["No active waypoint."] = "활성화된 웨이포인트가 없습니다."
L["Waypoint cleared."] = "웨이포인트를 삭제했습니다."
L["Vendor database contains %d vendors."] = "상인 데이터베이스에 상인이 %d명 있습니다."
L["Use /hs vendor <name or zone> to search."] = "검색하려면 /hs vendor <이름 또는 지역>을 입력하십시오."
L["No vendors found matching: %s"] = "일치하는 상인이 없습니다: %s"
L["Found %d vendor(s) matching: %s"] = "일치하는 상인 %d명: %s"
L["... and %d more."] = "... 외 %d명."

-------------------------------------------------------------------------------
-- Messages
-------------------------------------------------------------------------------
L["Debug mode: %s"] = "디버그 모드: %s"
L["ON"] = "켜짐"
L["OFF"] = "꺼짐"
L["Unknown command: %s"] = "알 수 없는 명령어: %s"
L["Type /hs help for a list of commands."] = "명령어 목록을 보려면 /hs help를 입력하십시오."

-------------------------------------------------------------------------------
-- Version Check
-------------------------------------------------------------------------------
L["Your Homestead version is out-of-date."] = "사용 중인 Homestead가 구버전입니다."
L["Version %s (%s) can be downloaded at CurseForge, Wago, or GitHub Releases."] = "%s (%s) 버전은 CurseForge, Wago 또는 GitHub Releases에서 내려받을 수 있습니다."
L["Homestead version: %s (%s)"] = "Homestead 버전: %s (%s)"
L["Newest version seen this session: %s (%s)"] = "이번 접속 중 확인된 최신 버전: %s (%s)"
L["No newer version seen this session."] = "이번 접속 중 확인된 새 버전이 없습니다."
L["Version-check notifications: %s"] = "버전 확인 알림: %s"

-------------------------------------------------------------------------------
-- Map Side Panel
-------------------------------------------------------------------------------
L["All"] = "전체"
L["Vendor"] = "상인"
L["Vendors"] = "상인"
L["Decor (search)"] = "장식"
L["Show all %d results"] = "%d개 결과 모두 보기"
L["Quest"] = "퀘스트"
L["Achievement"] = "업적"
L["Profession"] = "전문 기술"
L["Event"] = "이벤트"
L["Drop"] = "전리품"
L["Treasure"] = "보물"
L["Zone Collection Progress"] = "지역 수집품 진행도"
L["Continent Collection Progress"] = "대륙 수집품 진행도"
L["Global Collection Progress"] = "전체 수집품 진행도"
L["Click to preview"] = "클릭하여 미리 보기"

-------------------------------------------------------------------------------
-- Output Window
-------------------------------------------------------------------------------
L["Output"] = "출력"
L["Select All"] = "모두 선택"
L["All text selected. Press Ctrl+C to copy to clipboard."] = "모든 텍스트를 선택했습니다. Ctrl+C를 눌러 클립보드에 복사하십시오."

-------------------------------------------------------------------------------
-- Options - Names
-------------------------------------------------------------------------------
L["Show Pin Decor Details"] = "상인 핀 아이템 세부 정보"

L["Auto-Scan Vendors"] = "상인 자동 스캔"
L["Vendor Visibility"] = "상인 표시"
L["Show Holiday Vendors"] = "이벤트 상인 표시"
L["Show Fully-Collected Vendors"] = "모두 획득한 상인"
L["desc_map_filter_completed_vendors"] = "선택을 해제하면 하우징 장식을 모두 획득한 상인의 핀을 숨깁니다."
L["Pin Appearance"] = "핀 모양"
L["Pin Color"] = "핀 색상"
L["Custom Color"] = "사용자 지정 색상"
L["Show Accessibility Glow"] = "접근성 강조 효과 표시"
L["Collected Decor Style"] = "보유 아이템 스타일"
L["Show Collection Status"] = "보유 상태 표시"
L["Show Requirements"] = "요구 사항 표시"
L["Show All Sources"] = "모든 획득 방법 표시"
L["Map Pins"] = "지도 핀"
L["Show Homestead Panel"] = "세계 지도에 상인 패널 표시"
L["Decor Source Filter"] = "상인 패널 획득 방법 필터"
L["Join Panel to Map"] = "지도 창 테두리와 통합"
L["World Map Zone Badges"] = "세계 지도에 지역 배지 표시"
L["World Map Pin Size"] = "세계 지도 핀 크기"
L["Show Collection Counts"] = "수집품 개수 표시"
L["Show Elevation Arrows"] = "높이 화살표 표시"
L["Minimap Nearby-Zone Pins"] = "미니맵 인접 지역 핀"
L["Minimap Pin Size"] = "미니맵 핀 크기"
L["Waypoints"] = "웨이포인트"
L["Show Milestone Progress"] = "하우징 대시보드에 이정표 진행도 표시"
L["Inventory"] = "소지품"
L["Housing Catalog"] = "하우징 분류 목록"

-------------------------------------------------------------------------------
-- Options - Descriptions
-------------------------------------------------------------------------------
L["desc_minimap_button"] = "미니맵 버튼을 표시하거나 숨깁니다."
L["desc_auto_scan_vendors"] = "상인을 방문하면 상품 목록에서 하우징 장식 정보를 자동으로 스캔합니다. 끄면 상인 창을 열 때 성능이 약간 향상될 수 있습니다."
L["desc_options_general"] = "애드온 기본 동작, 미니맵 버튼, 상인 스캔, 지도 핀 모양 설정입니다."
L["desc_options_overlays"] = "가방, 은행, 상인 창, 하우징 분류 목록에 나타나는 수집품 표식입니다."
L["desc_options_tooltips"] = "아이템 및 지도 핀 툴팁에 추가되는 보유 상태, 획득 방법, 요구 사항, 상인 세부 정보입니다."
L["desc_options_world_map"] = "세계 지도의 상인 핀, 지역 배지, 측면 패널 동작, 지도 핀 표시 방식입니다."
L["desc_options_minimap"] = "미니맵의 근처 상인 핀, 높이 화살표, 웨이포인트 동작입니다."
L["desc_options_endeavors"] = "블리자드 하우징 대시보드에 표시되는 하우징 교류회 진행도입니다."
L["desc_vendor_visibility_section"] = "지도와 수집품 합계에 포함할 상인 그룹을 선택합니다."
L["desc_pin_appearance_section"] = "Homestead 상인 핀의 색상과 미리 보기를 조정합니다."
L["desc_overlay_inventory_section"] = "하우징 분류 목록 밖의 아이템 칸에 수집품 표식을 표시합니다."
L["desc_overlay_merchant_section"] = "상인의 아이템을 둘러볼 때 획득한 하우징 장식을 표시합니다."
L["desc_overlay_catalog_section"] = "하우징 분류 목록의 표식, 강조 효과, 획득한 아이템 스타일을 설정합니다."
L["desc_tooltip_map_pins_section"] = "지도 핀 툴팁에 표시할 상인 정보의 양을 선택합니다."
L["desc_minimap_waypoints_section"] = "지도와 상인 클릭 시의 TomTom 및 기본 웨이포인트 동작을 설정합니다."
L["desc_opposite_faction"] = "상대 진영의 상인을 진영 문장과 함께 표시합니다. 이용 가능한 모든 상인을 확인하려는 수집가에게 유용합니다."
L["desc_event_vendors"] = "축제 이벤트가 진행 중일 때 해당 축제 상인 핀을 지도에 표시합니다 (예: 달의 축제)"
L["desc_pin_color"] = "지도 및 미니맵 핀의 색상을 선택합니다."
L["desc_custom_color"] = "지도 핀의 기본 색상을 직접 선택합니다"
L["desc_enable_overlays"] = "게임 곳곳의 하우징 장식 아이템에 작은 아이콘과 강조 효과를 추가하여 어떤 아이템을 획득했는지 한눈에 알 수 있게 합니다. 끄면 모든 Homestead 오버레이가 숨겨집니다."
L["desc_icon_size"] = "아이템 칸에 표시되는 수집품 아이콘의 크기를 조절합니다."
L["desc_icon_position"] = "수집품 아이콘이 놓일 아이템 칸의 모서리를 선택합니다."
L["desc_show_on_bags"] = "가방 속 하우징 장식 아이템에 |A:homestone-minimap-icon:16:16|a 아이콘을 추가하며, 색상으로 각 아이템의 획득 여부를 보여 줍니다. 기본 가방, Baganator, BetterBags와 호환됩니다."
L["desc_show_on_bank"] = "은행에 있는 하우징 장식 아이템을 표시하여 이미 획득한 아이템을 확인할 수 있게 합니다."
L["desc_show_on_merchant"] = "상인이 판매하는 하우징 장식 아이템에 |A:homestone-minimap-icon:16:16|a 아이콘을 추가하며, 색상으로 각 아이템의 획득 여부를 보여 줍니다."
L["desc_show_on_housing_catalog"] = "하우징 분류 목록의 아이템에 각 아이템을 얻는 방법을 알려 주는 수집품 아이콘을 표시합니다.\n\n|A:auctionhouse-icon-coin-gold:16:16|a 상인\n|A:QuestNormal:16:16|a 퀘스트\n|A:UI-Achievement-Shield-NoPoints:16:16|a 업적\n|A:UI-HUD-MicroMenu-Professions-Mouseover:16:16|a 전문 기술\n|A:UI-HUD-Calendar-1-Up:16:16|a 이벤트\n|A:Crosshair_lootall_64:16:16|a 전리품\n|A:hearthsteel-icon-32x32:16:16|a 블리자드 샵"
L["desc_accessibility_glow"] = "하우징 분류 목록 아이템에 색깔 테두리 빛을 추가합니다. 보유한 아이템은 녹색, 얻을 수 있는 아이템은 노란색, 아직 충족하지 못한 요구 사항 때문에 잠긴 아이템은 빨간색입니다."
L["desc_owned_item_style"] = "하우징 분류 목록에서 획득한 아이템의 모양을 선택합니다. '녹색 강조'는 기본 빛 효과를 표시하고, '흐리게'는 아이템을 흐리게 만들며, '확인 표시'는 작은 녹색 확인 표시를 추가합니다. 그대로 두려면 '없음'을 선택하십시오."
L["desc_enable_tooltips"] = "하우징 장식 아이템에 마우스를 올리면 아이템 툴팁에 Homestead 정보를 추가합니다. 끄면 모든 툴팁 추가 정보가 제거됩니다."
L["desc_show_ownership"] = "하우징 장식 아이템을 이미 획득했는지 알려 주는 줄을 툴팁에 추가합니다."
L["desc_show_source"] = "하우징 장식 아이템을 얻는 방법을 표시합니다: 상인, 퀘스트, 업적, 전문 기술, 이벤트, 전리품."
L["desc_show_requirements"] = "아이템 구매에 필요한 평판, 퀘스트 완료, 업적 등의 구매 요구 사항을 표시합니다."
L["desc_show_all_sources"] = "가장 좋은 획득 방법 하나만이 아니라 알려진 모든 획득 방법을 나열합니다. 여러 상인, 퀘스트 또는 기타 방법으로 얻을 수 있는 아이템에 유용합니다."
L["desc_vendor_details"] = "상인의 지도 핀에 마우스를 올리면 전체 상품 목록과 수집품 진행도를 표시합니다. 끄면 상인 이름만 있는 간단한 툴팁이 표시됩니다."
L["desc_vendor_pin_item_details"] = "지도 핀 툴팁에 각 아이템의 다른 획득 방법 아이콘과 상인 판매 가격, 상인 전용 아이템 개수를 표시합니다. 끄면 아이템 이름만 나열하는 간단한 툴팁이 표시됩니다."
L["desc_show_map_pins"] = "세계 지도에 상인 위치를 표시합니다"
L["desc_show_map_side_panel"] = "세계 지도에 현재 지역의 상인 목록과 수집품 진행도를 보여 주는 측면 패널을 표시합니다"
L["desc_source_filter"] = "측면 패널의 아이템 개수와 펼친 목록을 획득 방법별로 필터링합니다. 지도의 상인 표시에는 영향을 주지 않습니다."
L["desc_integrate_map_border"] = "패널 상단 테두리를 세계 지도 테두리와 합쳐 자연스럽게 보이게 합니다. 충돌하는 사용자 UI(ElvUI, GW2 등)를 사용한다면 끄십시오."
L["desc_zone_badges"] = "세계 지도에서 대륙별 합계 하나 대신 대륙 곳곳에 지역별 상인 수를 표시합니다."
L["desc_world_pin_size"] = "세계 지도의 상인 핀 크기를 조정합니다. 기본값(20)은 블리자드 관심 지점 아이콘과 같은 크기입니다."
L["desc_show_pin_counts"] = "상인 핀에 획득한 아이템 수/전체 아이템 수를 표시합니다 (예: 3/12). 끄면 지도가 덜 복잡해집니다."
L["desc_show_minimap_pins"] = "미니맵에 상인 위치를 높이 화살표와 함께 표시합니다"
L["desc_elevation_arrows"] = "상인이 자신보다 위나 아래에 있을 때 미니맵 핀에 방향 화살표를 표시합니다"
L["desc_cross_zone_mode"] = "미니맵의 다른 지역 핀 표시 방식을 설정합니다. 자동은 복잡한 도시 지역에서 추가 핀을 줄여 움직임을 부드럽게 합니다."
L["desc_minimap_pin_size"] = "미니맵의 상인 핀 크기를 조정합니다. 핀이 잘 보이지 않으면 키우고, 미니맵을 덜 복잡하게 하려면 줄이십시오."
L["desc_waypoint_info"] = "TomTom은 화면에 방향 화살표를 표시하며 TomTom 애드온이 설치되어 있어야 합니다. 기본 방식은 세계 지도에 목적지 핀을 추가합니다. 두 방식을 동시에 사용할 수 있습니다."
L["desc_use_tomtom"] = "웨이포인트 화살표에 TomTom 애드온을 사용합니다 (설치된 경우)"
L["desc_use_native_waypoints"] = "WoW 기본 웨이포인트 시스템과 지도 핀을 사용합니다"
L["desc_auto_waypoint"] = "목록이나 지도에서 상인을 클릭하면 자동으로 웨이포인트를 생성합니다"
L["desc_navigate_modifier"] = "이 키를 누른 채 클릭하면 웨이포인트를 생성합니다 (자동 웨이포인트가 꺼져 있을 때)"
L["desc_milestone_xp"] = "블리자드 하우징 대시보드의 교류회 탭에 다음 이정표까지의 경험치 진행도를 표시합니다. 이 기능에 다른 애드온을 사용한다면 끄십시오 (예: Endeavor Simple Progress Tracker)."

-------------------------------------------------------------------------------
-- Options - Select Values
-------------------------------------------------------------------------------
-- Pin colors
L["Default (Gold)"] = "기본 (금색)"
L["Bright Green"] = "밝은 녹색"
L["Ice Blue"] = "얼음빛 파란색"
L["Light Blue"] = "하늘색"
L["Purple"] = "보라색"
L["Pink"] = "분홍색"
L["Red"] = "빨간색"
L["Cyan"] = "청록색"
L["White"] = "흰색"
L["Yellow"] = "노란색"
L["Custom..."] = "사용자 지정..."

-- Icon anchor positions
L["Top Left"] = "왼쪽 위"
L["Top Right"] = "오른쪽 위"
L["Bottom Left"] = "왼쪽 아래"
L["Bottom Right"] = "오른쪽 아래"
L["Center"] = "가운데"

-- Owned item styles
L["Green Highlight"] = "녹색 강조 (기본)"
L["None"] = "없음"
L["Dimmed"] = "흐리게"
L["Checkmark"] = "확인 표시"

-- Source filter
L["All Sources"] = "모든 획득 방법"

-- Minimap cross-zone mode
L["Auto"] = "자동 (권장)"
L["Current Zone Only"] = "현재 지역만"
L["Nearby Zones"] = "인접 지역 항상 표시"

-- Navigate modifier
L["None (always)"] = "없음 (항상)"

-- Misc
L["Approximate Map Appearance"] = "지도에서의 대략적인 모양"
L["Catalog scan is on cooldown. Try again in a few seconds."] = "분류 목록 스캔은 재사용 대기 중입니다. 잠시 후에 다시 시도하십시오."
L["A catalog scan is already in progress."] = "분류 목록 스캔이 이미 진행 중입니다."

-------------------------------------------------------------------------------
-- Decor Browser: data adapter
-------------------------------------------------------------------------------
L["Unknown"] = "알 수 없음"
L["A vendor"] = "상인"
L["Required"] = "필수"
L["Unknown faction"] = "알 수 없는 진영"
L["This Character"] = "이 캐릭터"
L["Not Your Profession"] = "내 전문 기술이 아님"
L["Skill Too Low"] = "기술 레벨 부족"
L["Recipe Known"] = "제조법 배움"
L["Recipe Unknown"] = "제조법 배우지 않음"
L["Other requirement"] = "기타 조건"
L["Source unknown"] = "출처 알 수 없음"
L["Item %d"] = "아이템 %d"
L["%s, %s"] = "%s, %s"
L["%s: %s"] = "%s: %s"
L["%s with %s"] = "%s (%s 평판)"
L["Renown Rank %d with %s"] = "영예 %d 등급 (%s)"
L["Level %s"] = "레벨 %s"
L["Achievement: %s"] = "업적: %s"
L["Quest: %s"] = "퀘스트: %s"
L["Promotion: %s"] = "프로모션: %s"
L["Profession: %s"] = "전문 기술: %s"
L["Profession: %s rank %s"] = "전문 기술: %s %s 등급"
L["Vendor: %s"] = "상인: %s"
L["Vendor: %s, %s"] = "상인: %s, %s"
L["Crafted: %s - %s"] = "제작: %s - %s"
L["Drops from %s"] = "%s의 전리품"
L["Drops from %s (%s)"] = "%s의 전리품 (%s)"
L["Event: %s"] = "이벤트: %s"
L["Event: %s - %s"] = "이벤트: %s - %s"
L["Other source"] = "기타 출처"
L["Profession requirement"] = "전문 기술 요구 사항"
L["Profession rank requirement"] = "전문 기술 등급 요구 사항"
L["Purchase gated"] = "구매 잠김"
L["Requires %s"] = "%s 필요"
L["%s (until %s)"] = "%s (%s까지)"
L["Shop: %s"] = "게임 내 상점: %s"
L["Twitch Drop"] = "Twitch 드롭"
L["Charity Pack"] = "자선 팩"
L["Promotion"] = "프로모션"
L["Not currently sold"] = "현재 판매되지 않음"
L["%s / %s"] = "%s / %s"
L["%s (%s)"] = "%s (%s)"
L["Source:"] = "획득 방법:"
L["Faction:"] = "진영:"
L["Status:"] = "상태:"
L["Available"] = "획득 가능"
L["Locked"] = "잠김"
L["Not Collected"] = "미수집"
L["Opposite faction only"] = "다른 진영 전용"
L["Vendor Price:"] = "상인 가격:"
L["Shop Price:"] = "게임 내 상점 가격:"
L["Pack:"] = "팩:"
L["Currency:"] = "화폐:"
L["Available until:"] = "이용 가능 기한:"
L["In-Game Shop"] = "게임 내 상점"
L["N/A"] = "해당 없음"
L["Unknown Vendor"] = "알 수 없는 상인"
L["Unknown Location"] = "알 수 없는 위치"
L["Unknown Quest"] = "알 수 없는 퀘스트"
L["Unknown Achievement"] = "알 수 없는 업적"
L["Unknown Recipe"] = "알 수 없는 제조법"
L["Unknown Event"] = "알 수 없는 이벤트"
L["Holiday Vendor"] = "이벤트 상인"
L["Unknown Promotion"] = "알 수 없는 프로모션"
L["Active Now"] = "현재 진행 중"
L["Not Active"] = "비활성"
L["Your renown: %s / %s"] = "나의 영예: %s / %s"
L["Your standing: %s / %s"] = "나의 평판: %s / %s"
L["Your %s: %s"] = "나의 %s: %s"
L["Completing this grants one copy; price applies to additional copies"] = "완료하면 1개를 받습니다. 추가분에는 가격이 적용됩니다"
L["No longer obtainable"] = "더 이상 획득할 수 없음"
L["Promotion reward: %s"] = "프로모션 보상: %s"
L["Promotion reward: %s, through %s"] = "프로모션 보상: %s, %s까지"
L["Vendor access: Opposite-faction vendor on this character"] = "상인 이용: 이 캐릭터에게는 상대 진영 상인"
L["Hold Shift for details"] = "SHIFT 키를 누른 채로 자세히 보기"
L["Not yet mapped by Homestead"] = "Homestead에 아직 등록되지 않음"

-- Decor Browser: visuals and widgets
L["Set waypoint"] = "웨이포인트 설정"

-- Decor Browser: window and navigation
L["Homestead Hub"] = "Homestead Hub"
L["Overview"] = "개요"
L["Decor"] = "카탈로그"
L["Back"] = "뒤로"
L["Other Vendors"] = "기타 상인"
L["Collected: %d/%d"] = "%d/%d 수집함"
L["Completed: %d/%d"] = "%d/%d 완료"
L["Reagents"] = "재료"
L["%d needed"] = "%d개 필요"
L["Help"] = "도움말"
L["Hide Collected and Opposite Faction"] = "수집함 및 상대 진영 항목 숨기기"
L["Hide Locked"] = "잠긴 항목 숨기기"
L["Hide decor with unmet requirements. Decor with unknown requirements stays visible."] = "요구 사항을 충족하지 못한 하우징 장식을 숨깁니다. 요구 사항을 알 수 없는 장식은 계속 표시됩니다."
L["%d hidden by '%s'."] = "%d개 숨김 ('%s')."
L["%s and %s"] = "%s 및 %s"
L["Hides decor you have collected, vendors with nothing left to collect, and anything only the opposite faction can get."] = "수집한 장식, 더 수집할 것이 없는 상인, 상대 진영만 얻을 수 있는 모든 항목을 숨깁니다."
L["Opens a page explaining this window."] = "이 창을 설명하는 페이지를 엽니다."
L["The Homestead Hub opens once Homestead has finished loading."] = "Homestead 로딩이 끝나면 Homestead Hub가 열립니다."
L["Collection"] = "수집품"
L["Placed"] = "배치됨"
L["In storage"] = "보관함"
L["Not yet redeemed"] = "아직 수령하지 않음"
L["Counts not loaded yet"] = "수량을 아직 불러오지 못했습니다"
L["Source"] = "출처"
L["Price"] = "가격"

-- Decor Browser: shop and item pages
L["Holiday: %s"] = "계절 한정: %s"
L["Rotates with the %s Endeavor"] = "%s 교류회와 함께 교체됨"
L["Rotates with neighborhood Endeavors"] = "지역 교류회와 함께 교체됨"
L["Endeavor"] = "교류회"
L["Not available in combat"] = "전투 중에는 사용할 수 없음"
L["Item: %s (%d)"] = "아이템: %s (%d)"
L["Record ID: %s"] = "기록 ID: %s"
L["none"] = "없음"
L["no location"] = "위치 없음"
L["map %d at %.1f, %.1f"] = "지도 %d, %.1f, %.1f"
L["Vendor %d: %s, %s, %s"] = "상인 %d: %s, %s, %s"
L["Client: %s (%s)"] = "클라이언트: %s (%s)"
L["Homestead: %s"] = "Homestead: %s"

-- Decor Browser: entry points
L["Toggle Homestead Hub"] = "Homestead Hub 열기/닫기"
L["Open the Homestead Hub, or bind a key under Keybindings > Homestead"] = "Homestead Hub를 엽니다. 단축키 설정 > Homestead에서 키를 지정할 수도 있습니다."
L["Minimap button"] = "미니맵 버튼"
L["Open options"] = "설정 창 열기"
L["Right-click minimap button"] = "미니맵 버튼 오른쪽 클릭"
L["Open the Homestead Panel in its own window"] = "독립된 상인 패널 열기"
L["Left-click opens the Homestead Hub, right-click opens options"] = "왼쪽 클릭은 Homestead Hub를, 오른쪽 클릭은 설정 창을 엽니다"
L["The Homestead Hub is not available yet."] = "Homestead Hub를 아직 사용할 수 없습니다."

-- Welcome window
L["Find every decor vendor on your map and see what you've collected before you buy."] = "지도에서 모든 장식 상인을 찾고, 구매하기 전에 이미 수집한 장식을 확인하세요."
L["What Homestead Does"] = "Homestead의 기능"
L["Every decor vendor pinned on your world map and minimap, with badges showing how much decor you still need per zone."] = "모든 장식 상인이 월드 지도와 미니맵에 표시되며, 지역별로 아직 필요한 아이템 수를 배지로 보여 줍니다."
L["Homestead Panel"] = "지도 측면 패널"
L["Click the Homestead button on the world map to open the Homestead Panel listing that zone's vendors, then click any vendor to browse their wares and see what you still need. Open it in its own window with |cFF00FF00/hs panel|r."] = "월드 지도의 Homestead 버튼을 클릭하면 해당 지역의 상인 목록이 있는 측면 패널이 열립니다. 상인을 클릭하면 판매 상품과 아직 필요한 항목을 볼 수 있습니다. |cFF00FF00/hs panel|r 명령어로 독립된 창으로 분리할 수 있습니다."
L["Tooltips Expanded"] = "확장 툴팁"
L["All decor in the Housing Catalog gets tooltips showing where it comes from (vendor, quest, achievement, profession, or drop), what its price is, and what you need to unlock it, so you never have to leave the game to look something up."] = "하우징 분류 목록의 모든 아이템에 획득처(상인, 퀘스트, 업적, 전문 기술, 전리품), 가격, 잠금 해제 조건을 보여 주는 툴팁이 표시되므로 게임을 벗어나 따로 찾아볼 필요가 없습니다."
L["Key Commands"] = "주요 명령어"
L["Show all commands"] = "모든 명령어 표시"
L["Report bugs or wrong vendor info on GitHub using the link below."] = "버그나 잘못된 상인 정보는 아래 링크를 통해 GitHub에 제보해 주세요."
L["Report issues (GitHub):"] = "문제 신고 (GitHub):"
L["CurseForge:"] = "CurseForge:"
L["Don't show this again"] = "다시 표시하지 않기"
L["Let's Decorate!"] = "꾸미러 가요!"

-------------------------------------------------------------------------------
-- Decor Browser: source and vendor labels
-------------------------------------------------------------------------------
L["Achievements"] = "업적"
L["Quests"] = "퀘스트"
L["Professions"] = "전문 기술"
L["Drops"] = "전리품"
L["Events"] = "이벤트"
L["Talebound"] = "Talebound"
L["Other"] = "기타"
L["Location unknown"] = "위치가 기록되지 않음"
L["Requires"] = "필요 조건"

-------------------------------------------------------------------------------
-- Decor Browser: states and shared parts
-------------------------------------------------------------------------------
L["Collected"] = "수집함"
L["Can get now"] = "지금 획득 가능"
L["Requires: %s"] = "필요: %s"
L["Not enough: %s"] = "부족: %s"
L["(%1$s has %2$s)"] = "(%1$s 보유: %2$s)"
L["%s only"] = "%s 전용"
L["Counting…"] = "집계 중…"
L["Best to get now"] = "지금 얻기 좋은 순"
L["Search decor"] = "장식 검색"
L["More vendors here"] = "이 지역의 다른 상인"
L["Reset filters"] = "필터 초기화"
L["Show what's missing"] = "부족한 항목 보기"
L["Sort by name"] = "이름순 정렬"
L["Show them"] = "보기"
L["Show vendor"] = "상인 보기"
L["Report a Problem"] = "문제 신고"
L["Reading your collection. This list fills in when it's ready."] = "수집품을 읽는 중입니다. 준비되면 이 목록이 채워집니다."
L["Reading your collection. This list fills in when it's ready, because Best to get now depends on what you have collected."] = "수집품을 읽는 중입니다. 준비되면 이 목록이 채워집니다. 지금 얻기 좋은 순은 수집 여부에 따라 달라지기 때문입니다."
L["Nothing missing"] = "부족한 항목 없음"
L["You've collected all %d decor Homestead knows about."] = "Homestead가 아는 장식 %d개를 모두 수집했습니다."
L["Nothing you can get right now"] = "지금 얻을 수 있는 항목 없음"
L["Everything you're missing needs a reputation, achievement or quest first, is sold only during an event, or is sold only to the %s."] = "부족한 항목은 모두 먼저 평판, 업적 또는 퀘스트가 필요하거나, 이벤트 기간에만 판매되거나, %s에게만 판매됩니다."
L["Everything you're missing needs a reputation, achievement or quest first, or is sold only during an event."] = "부족한 항목은 모두 먼저 평판, 업적 또는 퀘스트가 필요하거나, 이벤트 기간에만 판매됩니다."
L["Collection not read yet"] = "수집품을 아직 읽지 못함"
L["Collection not refreshed this session"] = "이번 세션에서 수집품을 갱신하지 못함"
L["Homestead hasn't read this character's decor collection yet, so it can't tell what you're missing. It reads it shortly after you log in. If this message stays, open the Housing Dashboard once."] = "Homestead가 이 캐릭터의 장식 수집품을 아직 읽지 못해 부족한 항목을 알 수 없습니다. 접속 직후 잠시 뒤에 읽습니다. 이 메시지가 계속 표시되면 주거 대시보드를 한 번 열어 주세요."
L["These filters need your collection, which Homestead hasn't read yet. If this stays, open the Housing Dashboard once."] = "이 필터는 아직 읽지 못한 수집품 정보가 필요합니다. 계속되면 주거 대시보드를 한 번 열어 주세요."
L["No results"] = "결과 없음"
L["%d hidden by '%s' (%d collected, %d %s only)."] = "%d개 숨김: '%s' 설정 (수집 %d개, %d개는 %s 전용)."
L["%d hidden by '%s' (%d collected, %d %s only, %d %s only)."] = "%d개 숨김: '%s' 설정 (수집 %d개, %d개는 %s 전용, %d개는 %s 전용)."
L["%d hidden by '%s' (%d collected)."] = "%d개 숨김: '%s' 설정 (수집 %d개)."
L["%s or the %s"] = "%s 또는 %s"

-------------------------------------------------------------------------------
-- Decor Browser: Summary
-------------------------------------------------------------------------------
L["What can I get now?"] = "지금 무엇을 얻을 수 있을까요?"
L["Decor this character can buy or earn today, best first."] = "이 캐릭터가 오늘 구매하거나 얻을 수 있는 장식, 가장 좋은 것부터."
L["Can get now means this character can get it today: the right faction, no requirement left to meet, and enough gold or currency to pay. Gold-only and cheaper items come first. Use See all for the full list."] = "지금 획득 가능은 이 캐릭터가 오늘 얻을 수 있다는 뜻입니다. 진영이 맞고, 남은 조건이 없고, 지불할 골드나 화폐가 충분합니다. 골드만 필요한 항목과 더 저렴한 항목이 먼저 나옵니다. 전체 목록은 모두 보기를 사용하세요."
L["Show"] = "보기"
L["%s and %d more"] = "%s 외 %d개"
L["See all you can get now (%d)"] = "지금 얻을 수 있는 항목 모두 보기 (%d)"
L["Sold here in %s"] = "%s에서 판매"
L["Sold on %s"] = "%s 대륙에서 판매"
L["%s: Active Now"] = "%s: 현재 진행 중"
L["Gold"] = "골드"
L["Gold only"] = "골드만 필요"
L["Gold only, no requirements left"] = "골드만 필요, 남은 조건 없음"
L["No requirements left"] = "남은 조건 없음"
L["Reading your collection"] = "수집품을 읽는 중"
L["Your Collection Status"] = "내 수집 현황"
L["Decor quests"] = "장식 퀘스트"
L["Your decor quests and where you stand."] = "장식 퀘스트와 현재 진행 상황입니다."
L["Daily"] = "일일"
L["Weekly"] = "주간"
L["Done today"] = "오늘 완료"
L["Done this week"] = "이번 주 완료"
L["Not done"] = "미완료"
L["In progress"] = "진행 중"
L["Ready to turn in"] = "완료 보고 가능"
L["Ask The Last Architect"] = "최후의 설계사에게 문의"
L["%d of %d hunt decor still to find"] = "보물찾기 장식 %d/%d 남음"
L["All %d hunt decor collected"] = "보물찾기 장식 %d개 모두 수집"
L["%d of %d gift decor not collected"] = "선물 장식 %d/%d 미수집"
L["All %d gift decor collected"] = "선물 장식 %d개 모두 수집"
L["From The Last Architect"] = "최후의 설계사 제공"
L["Resets in %s"] = "초기화까지 %s"
L["No decor quests to show right now."] = "지금 표시할 장식 퀘스트가 없습니다."
L["All of today's decor quests are done. New ones at the next reset."] = "오늘의 장식 퀘스트를 모두 완료했습니다. 새 퀘스트는 다음 초기화 때 나옵니다."
L["Decor Treasure Hunt"] = "Decor Treasure Hunt"
L["A Curated Gift"] = "A Curated Gift"
-- end: Summary

-------------------------------------------------------------------------------
-- Decor Browser: Catalog
-------------------------------------------------------------------------------
L["All decor"] = "모든 장식"
L["Filters"] = "필터"
L["Name"] = "이름"
L["Sort: %s"] = "정렬: %s"
L["Furnishings"] = "가구"
L["Structural"] = "구조물"
L["Accents"] = "소품"
L["Lighting"] = "조명"
L["Neither collected nor not collected"] = "수집도 미수집도 아님"
L["Sources: %s"] = "획득처: %s"
L["Filtered: %s"] = "필터 적용: %s"
L["(+%d more)"] = "(+%d개 더)"
-- end: Catalog

-------------------------------------------------------------------------------
-- Decor Browser: Sources
-------------------------------------------------------------------------------
L["%d decor"] = "장식 %d개"
L["No decor"] = "장식 없음"
L["%d can get now"] = "지금 %d개 획득 가능"
L["Holiday event"] = "축제 이벤트"
L["%s only: can't buy on this character"] = "%s 전용: 이 캐릭터로는 구매할 수 없음"
L["Confirmed by a scan on %s"] = "%s에 스캔으로 확인됨"
L["Decor from this source"] = "이 출처의 장식"
L["No decor is recorded here. If this source gives decor, report it below."] = "여기에 기록된 장식이 없습니다. 이 출처가 장식을 준다면 아래에서 신고해 주세요."
L["Dig site in %s"] = "%s의 발굴 지점"
L["No events active right now. Event decor is sold only while its event runs."] = "지금 진행 중인 이벤트가 없습니다. 이벤트 장식은 이벤트가 진행되는 동안에만 판매됩니다."
L["Nothing matches your search."] = "검색과 일치하는 항목이 없습니다."
L["%d match, %s"] = "일치 %d개, %s"
L["%d matches, %s"] = "일치 %d개, %s"
L["Nothing to show here."] = "표시할 항목이 없습니다."
L["Collapse all"] = "모두 접기"
L["Expand all"] = "모두 펼치기"
L["Currency"] = "화폐"
L["Wares"] = "판매 상품"
L["Corners: state top right, bonus top left, event bottom left, copies bottom right."] = "모서리: 오른쪽 위는 상태, 왼쪽 위는 보너스, 왼쪽 아래는 이벤트, 오른쪽 아래는 보유 수량."
L["Collection unknown"] = "수집 여부 알 수 없음"
L["Totals exclude promotional decor and decor with unknown collection status."] = "프로모션 하우징 장식과 수집품 등록 상태를 알 수 없는 하우징 장식은 총계에서 제외됩니다."
L["Tile markers"] = "칸 표시"
L["Top right"] = "오른쪽 위"
L["Top left"] = "왼쪽 위"
L["Bottom left"] = "왼쪽 아래"
L["Bottom right"] = "오른쪽 아래"
L["Collected: it's in your collection"] = "수집함: 내 수집품에 있습니다"
L["Can get now: this character can get it today"] = "지금 획득 가능: 이 캐릭터가 오늘 얻을 수 있습니다"
L["Not enough: this character can't pay for it yet"] = "부족: 이 캐릭터가 아직 비용을 낼 수 없습니다"
L["Locked: a requirement isn't met yet"] = "잠김: 아직 충족하지 않은 조건이 있습니다"
L["Opposite faction only: this character's faction can't get it"] = "다른 진영 전용: 이 캐릭터의 진영은 얻을 수 없습니다"
L["Event only: available while its event runs"] = "이벤트 전용: 해당 이벤트 기간에 얻을 수 있습니다"
L["Its event is active now"] = "해당 이벤트가 지금 진행 중입니다"
L["How many you have collected, placed and stored"] = "수집한 수량 (배치 및 보관 포함)"
L["Left-click: details"] = "왼쪽 클릭: 상세 정보"
L["Right-click: open in the Housing Dashboard"] = "오른쪽 클릭: 하우징 대시보드에서 열기"
L["Right-click: Housing Dashboard unavailable in combat"] = "오른쪽 클릭: 전투 중에는 하우징 대시보드 사용 불가"
L["%s; %s"] = "%s; %s"
L["%s · %s"] = "%s · %s"
L["Start:"] = "시작:"
L["Use %s"] = "%s 사용"
-- end: Sources

-------------------------------------------------------------------------------
-- Decor Browser: Item
-------------------------------------------------------------------------------
L["Vendor:"] = "상인:"
L["Achievement:"] = "업적:"
L["Quest:"] = "퀘스트:"
L["Recipe:"] = "제조법:"
L["Drop:"] = "전리품:"
L["Event:"] = "이벤트:"
L["Starts in %s"] = "%s에서 시작"
L["Daily from The Last Architect"] = "The Last Architect의 일일 퀘스트"
L["Can get now here"] = "지금 여기서 획득 가능"
L["Where to get it"] = "획득처"
L["Show achievement"] = "업적 보기"
L["Show quest"] = "퀘스트 보기"
L["Show recipe"] = "제조법 보기"
L["Show drop"] = "전리품 보기"
L["Show event"] = "이벤트 보기"
L["%s (done)"] = "%s (완료)"
L["%s (not yet)"] = "%s (아직 아님)"
L["Can't check this requirement yet"] = "아직 이 조건을 확인할 수 없습니다"
L["Active Now: %s"] = "현재 활성: %s"
L["Show 3D Preview"] = "3D 미리보기 표시"
L["desc_browser_model3d"] = "Homestead Hub의 아이템 페이지에 3D 모델을 표시합니다."
-- end: Item

-------------------------------------------------------------------------------
-- Dashboard, Options, and Context Menu
-------------------------------------------------------------------------------
L["All Milestones Complete!"] = "모든 목표 완료!"
L["Next Milestone: %.0f / %d (%d needed)"] = "다음 목표: %.0f / %d (%d 필요)"
L["%s: Collected %d/%d"] = "%s: 수집 %d/%d"
L["Attach to Map"] = "지도에 고정"
L["Detach Panel"] = "창 분리"
L["Puts the Homestead Panel back on the edge of the world map."] = "Homestead 창을 세계 지도 가장자리에 다시 고정합니다."
L["Moves the Homestead Panel into its own window. Choose Attach to Map to put it back."] = "Homestead 창을 별도 창으로 분리합니다. 지도에 고정을 선택하면 되돌립니다."
L["Open Settings"] = "설정 열기"
L["Open Homestead Options"] = "Homestead 설정 열기"
L["Default (10)"] = "기본값 (10)"
