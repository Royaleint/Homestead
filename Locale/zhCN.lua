--[[
    Homestead - Locale: Simplified Chinese (zhCN)
    Machine-translated — contributions welcome
]]

local _, HA = ...

if GetLocale() ~= "zhCN" then return end

-- Override translated keys; enUS fallbacks remain for missing entries
local L = HA.L

-------------------------------------------------------------------------------
-- Tooltip
-------------------------------------------------------------------------------
L["Used in %d known recipe for decor you haven't collected"] = "可用于%d个已知配方，制作你尚未收集的装饰"
L["Used in %d known recipes for decor you haven't collected"] = "可用于%d个已知配方，制作你尚未收集的装饰"
L["or"] = "或"

-------------------------------------------------------------------------------
-- Options
-------------------------------------------------------------------------------
L["Homestead"] = "Homestead"
L["Homestead Options"] = "Homestead选项"
L["Collection Markers"] = "覆盖图标"
L["Tooltips"] = "说明条"

L["Show Minimap Button"] = "显示微缩地图按钮"
L["Show Collection Markers"] = "启用覆盖图标"
L["Show on Bags"] = "在背包上显示"
L["Show on Bank"] = "在银行中显示"
L["Show on Vendors"] = "在商人界面显示"
L["Show on Housing Catalog"] = "在住宅装饰类别中显示"
L["Marker Size"] = "图标尺寸"
L["Marker Position"] = "图标位置"
L["Show Opposite Faction Vendors"] = "显示对立阵营商人"

L["Enable Tooltip Additions"] = "启用提示信息附加内容"
L["Show Source Information"] = "显示来源信息"
L["Show Vendor Details"] = "在提示信息中显示商人详情"

L["Show Map Pins"] = "显示地图标记"
L["Show Minimap Pins"] = "显示微缩地图标记"
L["Use TomTom for Waypoints"] = "使用TomTom导航点"
L["Use Built-In Waypoints"] = "使用游戏内置导航点"
L["Auto-Create Waypoints"] = "点击时自动创建导航点"
L["Waypoint Key"] = "导航修饰键"

-------------------------------------------------------------------------------
-- Minimap Tooltip
-------------------------------------------------------------------------------
L["Collection: %d/%d"] = "收藏：%d/%d"
L["Vendors nearby: %d"] = "附近商人：%d"
L["Vendors scanned: %d"] = "已扫描商人：%d"
L["Left-Click: Toggle Homestead Hub"] = "|cFFFFFFFF左键点击：|r打开/关闭 Homestead Hub"
L["Right-Click: Open options"] = "|cFFFFFFFF右键点击：|r打开选项"
L["Toggle options"] = "打开/关闭选项"
L["Left-Click: Toggle options"] = "|cFFFFFFFF左键点击：|r打开/关闭选项"
L["Right-Click: Toggle Homestead Panel in Own Window"] = "|cFFFFFFFF右键点击：|r分离/关闭商人面板"

-------------------------------------------------------------------------------
-- Slash Commands
-------------------------------------------------------------------------------
L["Homestead Commands:"] = "Homestead命令："

-------------------------------------------------------------------------------
-- Slash Command Feedback
-------------------------------------------------------------------------------
L["Map pins refreshed."] = "地图标记已刷新。"
L["No active waypoint."] = "当前没有导航点。"
L["Waypoint cleared."] = "导航点已清除。"
L["Vendor database contains %d vendors."] = "商人数据库共有%d个商人。"
L["Use /hs vendor <name or zone> to search."] = "输入 /hs vendor <名称或地区> 进行搜索。"
L["No vendors found matching: %s"] = "未找到匹配的商人：%s"
L["Found %d vendor(s) matching: %s"] = "找到%d个匹配的商人：%s"
L["... and %d more."] = "……另有%d个。"

-------------------------------------------------------------------------------
-- Messages
-------------------------------------------------------------------------------
L["Debug mode: %s"] = "调试模式：%s"
L["ON"] = "已开启"
L["OFF"] = "已关闭"
L["Unknown command: %s"] = "未知命令：%s"
L["Type /hs help for a list of commands."] = "输入 /hs help 查看命令列表。"

-------------------------------------------------------------------------------
-- Version Check
-------------------------------------------------------------------------------
L["Your Homestead version is out-of-date."] = "你的Homestead版本已过期。"
L["Version %s (%s) can be downloaded at CurseForge, Wago, or GitHub Releases."] = "版本%s（%s）可在CurseForge、Wago或GitHub Releases下载。"
L["Homestead version: %s (%s)"] = "Homestead版本：%s（%s）"
L["Newest version seen this session: %s (%s)"] = "本次登录见到的最新版本：%s（%s）"
L["No newer version seen this session."] = "本次登录未发现更新的版本。"
L["Version-check notifications: %s"] = "版本检查通知：%s"

-------------------------------------------------------------------------------
-- Map Side Panel
-------------------------------------------------------------------------------
L["All"] = "全部"
L["Vendor"] = "商人"
L["Vendors"] = "商人"
L["Decor (search)"] = "装饰"
L["Show all %d results"] = "显示全部%d个结果"
L["Quest"] = "任务"
L["Achievement"] = "成就"
L["Profession"] = "专业技能"
L["Event"] = "事件"
L["Drop"] = "掉落"
L["Treasure"] = "宝藏"
L["Zone Collection Progress"] = "地区收藏进度"
L["Continent Collection Progress"] = "大陆收藏进度"
L["Global Collection Progress"] = "全局收藏进度"
L["Click to preview"] = "点击预览"

-------------------------------------------------------------------------------
-- Output Window
-------------------------------------------------------------------------------
L["Output"] = "输出"
L["Select All"] = "全选"
L["All text selected. Press Ctrl+C to copy to clipboard."] = "已选中全部文本。按Ctrl+C复制到剪贴板。"

-------------------------------------------------------------------------------
-- Options - Names
-------------------------------------------------------------------------------
L["Show Pin Decor Details"] = "商人标记物品详情"

L["Auto-Scan Vendors"] = "自动扫描商人"
L["Vendor Visibility"] = "商人显示"
L["Show Holiday Vendors"] = "显示事件商人"
L["Show Fully-Collected Vendors"] = "已收集完毕的商人"
L["desc_map_filter_completed_vendors"] = "取消勾选以隐藏装饰已收集完毕的商人标记。"
L["Pin Appearance"] = "标记外观"
L["Pin Color"] = "标记颜色"
L["Custom Color"] = "自定义颜色"
L["Show Accessibility Glow"] = "显示辅助功能光晕"
L["Collected Decor Style"] = "已拥有物品样式"
L["Show Collection Status"] = "显示拥有状态"
L["Show Requirements"] = "显示所需条件"
L["Show All Sources"] = "显示全部来源"
L["Map Pins"] = "地图标记"
L["Show Homestead Panel"] = "在世界地图上显示商人面板"
L["Decor Source Filter"] = "商人面板来源筛选"
L["Join Panel to Map"] = "与地图边框融合"
L["World Map Zone Badges"] = "世界地图地区徽标"
L["World Map Pin Size"] = "世界地图标记尺寸"
L["Show Collection Counts"] = "显示收藏数量"
L["Show Elevation Arrows"] = "显示高度箭头"
L["Minimap Nearby-Zone Pins"] = "微缩地图邻近地区标记"
L["Minimap Pin Size"] = "微缩地图标记尺寸"
L["Waypoints"] = "导航点"
L["Show Milestone Progress"] = "在住宅信息板上显示里程碑进度"
L["Inventory"] = "物品栏"
L["Housing Catalog"] = "住宅装饰类别"

-------------------------------------------------------------------------------
-- Options - Descriptions
-------------------------------------------------------------------------------
L["desc_minimap_button"] = "显示或隐藏微缩地图按钮"
L["desc_auto_scan_vendors"] = "拜访商人时自动扫描其货物，收集住宅装饰数据。禁用后打开商人界面时性能可能略有提升。"
L["desc_options_general"] = "插件核心行为、微缩地图入口、商人扫描和地图标记外观。"
L["desc_options_overlays"] = "在背包、银行、商人界面和住宅装饰类别中显示的收藏标记。"
L["desc_options_tooltips"] = "在物品和地图标记提示信息中添加的拥有状态、来源、所需条件和商人详情。"
L["desc_options_world_map"] = "世界地图商人标记、地区徽标、侧边面板行为和地图标记显示。"
L["desc_options_minimap"] = "微缩地图上的附近商人标记、高度箭头和导航点行为。"
L["desc_options_endeavors"] = "在暴雪的住宅信息板上显示住宅文化节进度。"
L["desc_vendor_visibility_section"] = "选择哪些商人分组显示在地图上并计入收藏总数。"
L["desc_pin_appearance_section"] = "调整Homestead商人标记的颜色和预览。"
L["desc_overlay_inventory_section"] = "在住宅装饰类别以外的物品栏位上显示收藏标记。"
L["desc_overlay_merchant_section"] = "浏览商人物品时标记已收集的装饰。"
L["desc_overlay_catalog_section"] = "设置住宅装饰类别中的标记、高亮和已收集物品的样式。"
L["desc_tooltip_map_pins_section"] = "选择地图标记提示信息中显示多少商人详情。"
L["desc_minimap_waypoints_section"] = "设置点击地图和商人时TomTom与游戏内置导航点的行为。"
L["desc_opposite_faction"] = "显示对立阵营的商人及其阵营徽记。适合想查看所有可用商人的收集爱好者。"
L["desc_event_vendors"] = "节日事件进行期间，在地图上显示节日商人标记（例如春节）"
L["desc_pin_color"] = "为地图和微缩地图标记选择颜色。"
L["desc_custom_color"] = "为地图标记选择自定义基础颜色"
L["desc_enable_overlays"] = "在游戏中各处的装饰物品上添加小图标和高亮，让你一眼看出哪些已收集。关闭后将隐藏所有Homestead覆盖图标。"
L["desc_icon_size"] = "控制物品栏位上收藏图标的大小。"
L["desc_icon_position"] = "收藏图标位于物品栏位的哪个角落。"
L["desc_show_on_bags"] = "为背包中的装饰物品添加|A:homestone-minimap-icon:16:16|a，用颜色表示每件是否已收集。支持默认背包、Baganator和BetterBags。"
L["desc_show_on_bank"] = "标记银行中的装饰物品，以便查看哪些已收集。"
L["desc_show_on_merchant"] = "为商人处的装饰物品添加|A:homestone-minimap-icon:16:16|a，用颜色表示每件是否已收集。"
L["desc_show_on_housing_catalog"] = "用收藏图标标记住宅装饰类别中的物品，显示每件物品的来源。\n\n|A:auctionhouse-icon-coin-gold:16:16|a 商人\n|A:QuestNormal:16:16|a 任务\n|A:UI-Achievement-Shield-NoPoints:16:16|a 成就\n|A:UI-HUD-MicroMenu-Professions-Mouseover:16:16|a 专业技能\n|A:UI-HUD-Calendar-1-Up:16:16|a 事件\n|A:Crosshair_lootall_64:16:16|a 掉落\n|A:hearthsteel-icon-32x32:16:16|a 战网商城"
L["desc_accessibility_glow"] = "为住宅装饰类别中的物品添加彩色边框光晕：绿色表示已拥有，黄色表示可获得，红色表示因未满足所需条件而锁定。"
L["desc_owned_item_style"] = "选择已收集物品在住宅装饰类别中的外观。“绿色高亮”显示默认光晕，“变暗”使其淡出，“对勾”添加一个绿色小勾。选择“无”则保持原样。"
L["desc_enable_tooltips"] = "鼠标悬停在装饰物品上时，在物品提示信息中添加Homestead信息。关闭后将移除所有提示信息附加内容。"
L["desc_show_ownership"] = "在提示信息中添加一行，显示你是否已收集该装饰物品。"
L["desc_show_source"] = "显示装饰物品的获取方式——商人、任务、成就、专业技能、事件和掉落。"
L["desc_show_requirements"] = "显示购买物品的所需条件，如声望、任务完成或成就。"
L["desc_show_all_sources"] = "列出物品所有已知的获取方式，而不只是最佳来源。物品可从多个商人、任务或其他来源获得时很有用。"
L["desc_vendor_details"] = "鼠标悬停在商人的地图标记上时，显示其全部货物和你的收藏进度。禁用后提示信息只显示商人名称。"
L["desc_vendor_pin_item_details"] = "在地图标记提示信息中显示每件物品的其他来源图标和商人售价，以及仅限商人出售的物品数量。禁用后提示信息只列出物品名称。"
L["desc_show_map_pins"] = "在世界地图上显示商人位置"
L["desc_show_map_side_panel"] = "在世界地图旁显示侧边面板，列出当前地区的商人和收藏进度"
L["desc_source_filter"] = "按获取来源筛选侧边面板的物品数量和展开的物品网格。地图上的商人显示不受影响。"
L["desc_integrate_map_border"] = "将面板顶部边框与世界地图边框融为一体，外观更加无缝。如果你使用的自定义界面（ElvUI、GW2等）与之冲突，请禁用此项。"
L["desc_zone_badges"] = "在世界地图的大陆上分别显示各地区的商人数量，而不是每个大陆只显示一个总数。"
L["desc_world_pin_size"] = "调整世界地图上商人标记的大小。默认值（20）与暴雪的兴趣点图标一致。"
L["desc_show_pin_counts"] = "在商人标记上显示已收集/总计物品数量（例如3/12）。禁用可减少地图杂乱。"
L["desc_show_minimap_pins"] = "在微缩地图上显示商人位置及高度箭头"
L["desc_elevation_arrows"] = "商人位于你上方或下方时，在微缩地图标记上显示方向箭头"
L["desc_cross_zone_mode"] = "控制跨地区的微缩地图标记。“自动”会在密集的城市地区减少额外标记，使移动更流畅。"
L["desc_minimap_pin_size"] = "调整微缩地图上商人标记的大小。标记看不清时可调大，也可调小以减少微缩地图杂乱。"
L["desc_waypoint_info"] = "TomTom会显示方向箭头覆盖层，需要安装TomTom插件。游戏内置导航点会在世界地图上添加目的地标记。两者可以同时启用。"
L["desc_use_tomtom"] = "使用TomTom插件显示导航箭头（如已安装）"
L["desc_use_native_waypoints"] = "使用魔兽世界内置的导航点系统和地图标记"
L["desc_auto_waypoint"] = "点击列表或地图中的商人时自动创建导航点"
L["desc_navigate_modifier"] = "点击时按住此键以创建导航点（自动导航点关闭时）"
L["desc_milestone_xp"] = "在暴雪住宅信息板的文化节标签页上显示下一个里程碑的经验值进度。如果你已使用其他插件实现此功能（例如Endeavor Simple Progress Tracker），请禁用此项。"

-------------------------------------------------------------------------------
-- Options - Select Values
-------------------------------------------------------------------------------
-- Pin colors
L["Default (Gold)"] = "默认（金色）"
L["Bright Green"] = "亮绿色"
L["Ice Blue"] = "冰蓝色"
L["Light Blue"] = "浅蓝色"
L["Purple"] = "紫色"
L["Pink"] = "粉色"
L["Red"] = "红色"
L["Cyan"] = "青色"
L["White"] = "白色"
L["Yellow"] = "黄色"
L["Custom..."] = "自定义..."

-- Icon anchor positions
L["Top Left"] = "左上"
L["Top Right"] = "右上"
L["Bottom Left"] = "左下"
L["Bottom Right"] = "右下"
L["Center"] = "居中"

-- Owned item styles
L["Green Highlight"] = "绿色高亮（默认）"
L["None"] = "无"
L["Dimmed"] = "变暗"
L["Checkmark"] = "对勾"

-- Source filter
L["All Sources"] = "全部来源"

-- Minimap cross-zone mode
L["Auto"] = "自动（推荐）"
L["Current Zone Only"] = "仅当前地区"
L["Nearby Zones"] = "始终显示邻近地区"

-- Navigate modifier
L["None (always)"] = "无（始终）"

-- Misc
L["Approximate Map Appearance"] = "地图上的大致外观"
L["Catalog scan is on cooldown. Try again in a few seconds."] = "装饰类别扫描正在冷却中。请在几秒后重试。"
L["A catalog scan is already in progress."] = "装饰类别扫描已在进行中。"

-------------------------------------------------------------------------------
-- Decor Browser: data adapter
-------------------------------------------------------------------------------
L["Unknown"] = "未知"
L["A vendor"] = "某个商人"
L["Required"] = "必需"
L["Unknown faction"] = "未知阵营"
L["This Character"] = "此角色"
L["Not Your Profession"] = "非你的专业技能"
L["Skill Too Low"] = "技能等级过低"
L["Recipe Known"] = "配方已学习"
L["Recipe Unknown"] = "配方未学习"
L["Other requirement"] = "其他要求"
L["Source unknown"] = "来源未知"
L["Item %d"] = "物品%d"
L["%s, %s"] = "%s, %s"
L["%s: %s"] = "%s：%s"
L["%s with %s"] = "%s（%s声望）"
L["Renown Rank %d with %s"] = "名望等级%d（%s）"
L["Level %s"] = "等级%s"
L["Achievement: %s"] = "成就：%s"
L["Quest: %s"] = "任务：%s"
L["Promotion: %s"] = "促销活动：%s"
L["Profession: %s"] = "专业技能：%s"
L["Profession: %s rank %s"] = "专业技能：%s，等级%s"
L["Vendor: %s"] = "商人：%s"
L["Vendor: %s, %s"] = "商人：%s，%s"
L["Crafted: %s - %s"] = "制作：%s - %s"
L["Drops from %s"] = "掉落自%s"
L["Drops from %s (%s)"] = "掉落自%s（%s）"
L["Event: %s"] = "事件：%s"
L["Event: %s - %s"] = "事件：%s - %s"
L["Other source"] = "其他来源"
L["Profession requirement"] = "专业技能所需条件"
L["Profession rank requirement"] = "专业技能等级所需条件"
L["Purchase gated"] = "购买未解锁"
L["Requires %s"] = "需要%s"
L["%s (until %s)"] = "%s（至%s）"
L["Shop: %s"] = "游戏商城：%s"
L["Twitch Drop"] = "Twitch 掉落"
L["Charity Pack"] = "慈善礼包"
L["Promotion"] = "促销活动"
L["Not currently sold"] = "当前未出售"
L["%s / %s"] = "%s / %s"
L["%s (%s)"] = "%s (%s)"
L["Source:"] = "来源："
L["Faction:"] = "阵营："
L["Status:"] = "状态："
L["Available"] = "可获得"
L["Locked"] = "未解锁"
L["Not Collected"] = "未收集"
L["Opposite faction only"] = "仅限另一阵营"
L["Vendor Price:"] = "商人价格："
L["Shop Price:"] = "游戏商城价格："
L["Pack:"] = "礼包："
L["Currency:"] = "货币："
L["Available until:"] = "可用至："
L["In-Game Shop"] = "游戏商城"
L["N/A"] = "不适用"
L["Unknown Vendor"] = "未知商人"
L["Unknown Location"] = "所在地区未知"
L["Unknown Quest"] = "未知任务"
L["Unknown Achievement"] = "未知成就"
L["Unknown Recipe"] = "未知配方"
L["Unknown Event"] = "未知事件"
L["Holiday Vendor"] = "事件商人"
L["Unknown Promotion"] = "未知促销活动"
L["Active Now"] = "当前开放"
L["Not Active"] = "未激活"
L["Your renown: %s / %s"] = "你的名望：%s / %s"
L["Your standing: %s / %s"] = "你的声望：%s / %s"
L["Your %s: %s"] = "你的%s：%s"
L["Completing this grants one copy; price applies to additional copies"] = "完成后获得一份；额外的份数按价格购买"
L["No longer obtainable"] = "已无法获得"
L["Promotion reward: %s"] = "促销活动奖励：%s"
L["Promotion reward: %s, through %s"] = "促销活动奖励：%s，至%s"
L["Vendor access: Opposite-faction vendor on this character"] = "商人不可用：属于此角色的对立阵营"
L["Hold Shift for details"] = "按住 SHIFT 查看详情"
L["Not yet mapped by Homestead"] = "Homestead 尚未收录"

-- Decor Browser: visuals and widgets
L["Set waypoint"] = "设置导航点"

-- Decor Browser: window and navigation
L["Homestead Hub"] = "Homestead Hub"
L["Overview"] = "概览"
L["Decor"] = "目录"
L["Back"] = "返回"
L["Other Vendors"] = "其他商人"
L["Collected: %d/%d"] = "已收集 %d/%d"
L["Completed: %d/%d"] = "已完成 %d/%d"
L["Reagents"] = "材料"
L["%d needed"] = "需要 %d"
L["Help"] = "帮助"
L["Hide Collected and Opposite Faction"] = "隐藏已收集和对立阵营内容"
L["Hide Locked"] = "隐藏锁定项"
L["Hide decor with unmet requirements. Decor with unknown requirements stays visible."] = "隐藏未满足所需条件的装饰。所需条件未知的装饰仍会显示。"
L["%d hidden by '%s'."] = "已隐藏 %d 项（「%s」）。"
L["%s and %s"] = "%s 和 %s"
L["Hides decor you have collected, vendors with nothing left to collect, and anything only the opposite faction can get."] = "隐藏已收集的装饰、已无可收集物品的商人，以及仅对立阵营可获得的一切内容。"
L["Opens a page explaining this window."] = "打开一个介绍此窗口的页面。"
L["The Homestead Hub opens once Homestead has finished loading."] = "Homestead Hub 将在Homestead加载完成后打开。"
L["Collection"] = "收藏"
L["Placed"] = "已摆放"
L["In storage"] = "储存中"
L["Not yet redeemed"] = "尚未领取"
L["Counts not loaded yet"] = "数量尚未加载"
L["Source"] = "来源"
L["Price"] = "价格"

-- Decor Browser: shop and item pages
L["Holiday: %s"] = "季节限定：%s"
L["Rotates with the %s Endeavor"] = "随%s文化节轮换"
L["Rotates with neighborhood Endeavors"] = "随社区文化节轮换"
L["Endeavor"] = "文化节"
L["Not available in combat"] = "战斗中不可用"
L["Item: %s (%d)"] = "物品：%s（%d）"
L["Record ID: %s"] = "记录ID：%s"
L["none"] = "无"
L["no location"] = "无位置"
L["map %d at %.1f, %.1f"] = "地图%d，%.1f, %.1f"
L["Vendor %d: %s, %s, %s"] = "商人%d：%s，%s，%s"
L["Client: %s (%s)"] = "客户端：%s（%s）"
L["Homestead: %s"] = "Homestead: %s"

-- Decor Browser: entry points
L["Toggle Homestead Hub"] = "打开/关闭 Homestead Hub"
L["Open the Homestead Hub, or bind a key under Keybindings > Homestead"] = "打开 Homestead Hub，也可以在“按键设置” > Homestead 中绑定按键"
L["Minimap button"] = "微缩地图按钮"
L["Open options"] = "打开选项"
L["Right-click minimap button"] = "右键点击微缩地图按钮"
L["Open the Homestead Panel in its own window"] = "打开独立的商人面板"
L["Left-click opens the Homestead Hub, right-click opens options"] = "左键点击打开 Homestead Hub，右键点击打开选项"
L["The Homestead Hub is not available yet."] = "Homestead Hub 尚不可用。"

-- Welcome window
L["Find every decor vendor on your map and see what you've collected before you buy."] = "在地图上找到每一位装饰商人，购买前先看看你已经收集了什么。"
L["What Homestead Does"] = "Homestead 的功能"
L["Every decor vendor pinned on your world map and minimap, with badges showing how much decor you still need per zone."] = "每位装饰商人都会标记在你的世界地图和微缩地图上，并用徽章显示每个区域你还缺少多少件物品。"
L["Homestead Panel"] = "地图侧边面板"
L["Click the Homestead button on the world map to open the Homestead Panel listing that zone's vendors, then click any vendor to browse their wares and see what you still need. Open it in its own window with |cFF00FF00/hs panel|r."] = "点击世界地图上的 Homestead 按钮，打开列出该区域商人的侧边面板，再点击任意商人即可浏览其商品，并查看你还缺少什么。使用 |cFF00FF00/hs panel|r 可将其弹出为独立窗口。"
L["Tooltips Expanded"] = "增强说明条"
L["All decor in the Housing Catalog gets tooltips showing where it comes from (vendor, quest, achievement, profession, or drop), what its price is, and what you need to unlock it, so you never have to leave the game to look something up."] = "住宅装饰类别中的每件物品都会显示说明条，列出它的来源（商人、任务、成就、专业技能或掉落）、价格以及解锁所需条件，让你无需离开游戏去查询。"
L["Key Commands"] = "常用命令"
L["Show all commands"] = "显示所有命令"
L["Report bugs or wrong vendor info on GitHub using the link below."] = "请通过下方链接在 GitHub 上报告错误或有误的商人信息。"
L["Report issues (GitHub):"] = "报告问题（GitHub）："
L["CurseForge:"] = "CurseForge:"
L["Don't show this again"] = "不再显示"
L["Let's Decorate!"] = "开始装饰吧！"

-------------------------------------------------------------------------------
-- Decor Browser: source and vendor labels
-------------------------------------------------------------------------------
L["Achievements"] = "成就"
L["Quests"] = "任务"
L["Professions"] = "专业技能"
L["Drops"] = "掉落"
L["Events"] = "事件"
L["Talebound"] = "Talebound"
L["Other"] = "其他"
L["Location unknown"] = "未记录位置"
L["Requires"] = "需要"

-------------------------------------------------------------------------------
-- Decor Browser: states and shared parts
-------------------------------------------------------------------------------
L["Collected"] = "已收集"
L["Can get now"] = "现在可获得"
L["Requires: %s"] = "需要：%s"
L["Not enough: %s"] = "不足：%s"
L["(%1$s has %2$s)"] = "(%1$s 拥有 %2$s)"
L["%s only"] = "仅限%s"
L["Counting…"] = "统计中…"
L["Best to get now"] = "现在最易获得"
L["Search decor"] = "搜索装饰"
L["More vendors here"] = "此处更多商人"
L["Reset filters"] = "重置筛选"
L["Show what's missing"] = "显示缺少的"
L["Sort by name"] = "按名称排序"
L["Show them"] = "显示"
L["Show vendor"] = "显示商人"
L["Report a Problem"] = "报告问题"
L["Reading your collection. This list fills in when it's ready."] = "正在读取你的收藏。准备好后，此列表会自动填充。"
L["Reading your collection. This list fills in when it's ready, because Best to get now depends on what you have collected."] = "正在读取你的收藏。准备好后，此列表会自动填充，因为现在最易获得的排序取决于你已收集的物品。"
L["Nothing missing"] = "没有缺少的"
L["You've collected all %d decor Homestead knows about."] = "你已收集 Homestead 所知的全部 %d 件装饰。"
L["Nothing you can get right now"] = "目前没有可获得的"
L["Everything you're missing needs a reputation, achievement or quest first, is sold only during an event, or is sold only to the %s."] = "你缺少的物品都需要先满足声望、成就或任务要求，或只在活动期间出售，或只出售给%s。"
L["Everything you're missing needs a reputation, achievement or quest first, or is sold only during an event."] = "你缺少的物品都需要先满足声望、成就或任务要求，或只在活动期间出售。"
L["Collection not read yet"] = "尚未读取收藏"
L["Collection not refreshed this session"] = "本次登录未刷新收藏"
L["Homestead hasn't read this character's decor collection yet, so it can't tell what you're missing. It reads it shortly after you log in. If this message stays, open the Housing Dashboard once."] = "Homestead 尚未读取此角色的装饰收藏，因此无法得知你缺少什么。它会在你登录后不久读取。若此消息一直存在，请打开一次住宅面板。"
L["These filters need your collection, which Homestead hasn't read yet. If this stays, open the Housing Dashboard once."] = "这些筛选需要你的收藏，但 Homestead 尚未读取。若一直如此，请打开一次住宅面板。"
L["No results"] = "没有结果"
L["%d hidden by '%s' (%d collected, %d %s only)."] = "已隐藏 %d 项（'%s'）：已收集 %d 项，另有 %d 项仅限%s。"
L["%d hidden by '%s' (%d collected, %d %s only, %d %s only)."] = "已隐藏 %d 项（'%s'）：已收集 %d 项，另有 %d 项仅限%s，%d 项仅限%s。"
L["%d hidden by '%s' (%d collected)."] = "已隐藏 %d 项（'%s'）：已收集 %d 项。"
L["%s or the %s"] = "%s或%s"

-------------------------------------------------------------------------------
-- Decor Browser: Summary
-------------------------------------------------------------------------------
L["What can I get now?"] = "现在能获得什么？"
L["Decor this character can buy or earn today, best first."] = "此角色今天可以购买或赚取的装饰，最好的排在前面。"
L["Can get now means this character can get it today: the right faction, no requirement left to meet, and enough gold or currency to pay. Gold-only and cheaper items come first. Use See all for the full list."] = "“现在可获得”表示此角色今天就能获得：阵营符合，没有未满足的条件，且有足够的金币或货币支付。仅需金币和更便宜的排在前面。使用“查看全部”可看完整列表。"
L["Show"] = "显示"
L["%s and %d more"] = "%s 等另外 %d 项"
L["See all you can get now (%d)"] = "查看现在可获得的全部装饰 (%d)"
L["Sold here in %s"] = "在 %s 出售"
L["Sold on %s"] = "在 %s 大陆出售"
L["%s: Active Now"] = "%s：当前开放"
L["Gold"] = "金币"
L["Gold only"] = "仅需金币"
L["Gold only, no requirements left"] = "仅需金币，已无其他条件"
L["No requirements left"] = "已无其他条件"
L["Reading your collection"] = "正在读取你的收藏"
L["Your Collection Status"] = "你的收藏状态"
L["Decor quests"] = "装饰任务"
L["Your decor quests and where you stand."] = "你的装饰任务以及完成进度。"
L["Daily"] = "每日"
L["Weekly"] = "每周"
L["Done today"] = "今日已完成"
L["Done this week"] = "本周已完成"
L["Not done"] = "未完成"
L["In progress"] = "进行中"
L["Ready to turn in"] = "可交付"
L["Ask The Last Architect"] = "询问最后的建筑师"
L["%d of %d hunt decor still to find"] = "寻宝装饰：还有 %d 件待寻找（共 %d 件）"
L["All %d hunt decor collected"] = "已收集全部 %d 件寻宝装饰"
L["%d of %d gift decor not collected"] = "礼物装饰：%d 件未收集（共 %d 件）"
L["All %d gift decor collected"] = "已收集全部 %d 件礼物装饰"
L["From The Last Architect"] = "来自最后的建筑师"
L["Resets in %s"] = "%s后重置"
L["No decor quests to show right now."] = "目前没有可显示的装饰任务。"
L["All of today's decor quests are done. New ones at the next reset."] = "今天的装饰任务已全部完成。下次重置后会有新任务。"
L["Decor Treasure Hunt"] = "Decor Treasure Hunt"
L["A Curated Gift"] = "A Curated Gift"
-- end: Summary

-------------------------------------------------------------------------------
-- Decor Browser: Catalog
-------------------------------------------------------------------------------
L["All decor"] = "全部装饰"
L["Filters"] = "筛选"
L["Name"] = "名称"
L["Sort: %s"] = "排序：%s"
L["Furnishings"] = "家具"
L["Structural"] = "结构"
L["Accents"] = "点缀"
L["Lighting"] = "照明"
L["Neither collected nor not collected"] = "既非已收集也非未收集"
L["Sources: %s"] = "来源：%s"
L["Filtered: %s"] = "已筛选：%s"
L["(+%d more)"] = "(另外 %d 项)"
-- end: Catalog

-------------------------------------------------------------------------------
-- Decor Browser: Sources
-------------------------------------------------------------------------------
L["%d decor"] = "%d 件装饰"
L["No decor"] = "无装饰"
L["%d can get now"] = "现在可获得 %d 件"
L["Holiday event"] = "节日活动"
L["%s only: can't buy on this character"] = "仅限%s：此角色无法购买"
L["Confirmed by a scan on %s"] = "已于 %s 通过扫描确认"
L["Decor from this source"] = "此来源的装饰"
L["No decor is recorded here. If this source gives decor, report it below."] = "此处没有已记录的装饰。如果此来源提供装饰，请在下方报告。"
L["Dig site in %s"] = "%s 的挖掘点"
L["No events active right now. Event decor is sold only while its event runs."] = "目前没有进行中的事件。事件装饰仅在事件期间出售。"
L["Nothing matches your search."] = "没有符合搜索的结果。"
L["%d match, %s"] = "符合 %d 项，%s"
L["%d matches, %s"] = "符合 %d 项，%s"
L["Nothing to show here."] = "此处没有可显示的内容。"
L["Collapse all"] = "全部收起"
L["Expand all"] = "全部展开"
L["Currency"] = "货币"
L["Wares"] = "商品"
L["Corners: state top right, bonus top left, event bottom left, copies bottom right."] = "角标：右上为状态，左上为奖励，左下为活动，右下为拥有数量。"
L["Collection unknown"] = "收集状态未知"
L["Totals exclude promotional decor and decor with unknown collection status."] = "促销活动装饰和收藏状态未知的装饰均不计入总数。"
L["Tile markers"] = "格子标记"
L["Top right"] = "右上"
L["Top left"] = "左上"
L["Bottom left"] = "左下"
L["Bottom right"] = "右下"
L["Collected: it's in your collection"] = "已收集：已在你的收藏中"
L["Can get now: this character can get it today"] = "现在可获得：该角色今天就能获得"
L["Not enough: this character can't pay for it yet"] = "不足：该角色暂时付不起"
L["Locked: a requirement isn't met yet"] = "未解锁：还有条件未满足"
L["Opposite faction only: this character's faction can't get it"] = "仅限另一阵营：该角色的阵营无法获得"
L["Event only: available while its event runs"] = "仅限活动：在其活动期间可获得"
L["Its event is active now"] = "其活动正在进行"
L["How many you have collected, placed and stored"] = "你已收集的数量，含已摆放和已存放"
L["Left-click: details"] = "左键点击：详细信息"
L["Right-click: open in the Housing Dashboard"] = "右键点击：在住宅信息板中打开"
L["Right-click: Housing Dashboard unavailable in combat"] = "右键点击：战斗中无法使用住宅信息板"
L["%s; %s"] = "%s；%s"
L["%s · %s"] = "%s · %s"
L["Start:"] = "开始："
L["Use %s"] = "使用%s"
-- end: Sources

-------------------------------------------------------------------------------
-- Decor Browser: Item
-------------------------------------------------------------------------------
L["Vendor:"] = "商人："
L["Achievement:"] = "成就："
L["Quest:"] = "任务："
L["Recipe:"] = "配方："
L["Drop:"] = "掉落："
L["Event:"] = "事件："
L["Starts in %s"] = "在%s开始"
L["Daily from The Last Architect"] = "来自The Last Architect的每日任务"
L["Can get now here"] = "现在可在此获得"
L["Where to get it"] = "获取方式"
L["Show achievement"] = "显示成就"
L["Show quest"] = "显示任务"
L["Show recipe"] = "显示配方"
L["Show drop"] = "显示掉落"
L["Show event"] = "显示事件"
L["%s (done)"] = "%s（已完成）"
L["%s (not yet)"] = "%s（尚未）"
L["Can't check this requirement yet"] = "暂时无法检查此要求"
L["Active Now: %s"] = "当前活跃：%s"
L["Show 3D Preview"] = "显示3D预览"
L["desc_browser_model3d"] = "在 Homestead Hub 的物品页面上显示物品的3D模型。"
-- end: Item

-------------------------------------------------------------------------------
-- Dashboard, Options, and Context Menu
-------------------------------------------------------------------------------
L["All Milestones Complete!"] = "所有里程碑已完成！"
L["Next Milestone: %.0f / %d (%d needed)"] = "下一里程碑：%.0f / %d（还需 %d）"
L["%s: Collected %d/%d"] = "%s：已收集 %d/%d"
L["Attach to Map"] = "吸附到地图"
L["Detach Panel"] = "分离面板"
L["Puts the Homestead Panel back on the edge of the world map."] = "将 Homestead 面板放回世界地图边缘。"
L["Moves the Homestead Panel into its own window. Choose Attach to Map to put it back."] = "将 Homestead 面板移至独立窗口。选择“吸附到地图”即可放回。"
L["Open Settings"] = "打开设置"
L["Open Homestead Options"] = "打开 Homestead 选项"
L["Default (10)"] = "默认 (10)"
