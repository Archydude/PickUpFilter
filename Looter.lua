-- PickUp Filter: the loot window
-- When loot opens, picks up every slot the filter wants, then closes the window so the rest
-- stays behind (or leaves it open, when the profile says so). The game's own Auto Loot would take everything first, so the filter needs it off;
-- holding the game's Auto Loot key (Shift by default) still has the game take everything.

local _, ns = ...

-- The loot window being worked on, from LOOT_READY to LOOT_CLOSED, or nil.
--   pending        [slot] = true for slots asked for and not picked up yet
--   keepOpen       true once something wanted couldn't be picked up (full bags)
local session

-- Money, currencies, quest items and always-list items go first (priority 2); other items
-- sort by the value of what actually dropped (each * count), including Uncommon+ items.
local function sortOrder(entry)
	local item = entry.item
	if item.kind == "money" or item.kind == "currency" or item.isQuest or entry.questNeeded
		or (item.itemID and ns.db.always[item.itemID]) then
		return 2, math.huge
	end
	if entry.droppedValue ~= nil then return 1, entry.droppedValue end
	if item.known then
		local row = ns.QualityRow(item.quality)
		local each = ns.ItemPrice(item, row and row.price or "best")
		if each then return 1, each * (item.count or 1) end
	end
	return 1, entry.value or 0
end

local UNCACHE_WAIT = 0.15 -- brief wait for uncached loot items before falling back to noPrice
local RETRY_WAIT = 0.25   -- interval between retries when an early LootSlot call is dropped or locked
local MAX_RETRIES = 3     -- up to ~0.75s of retries per session, never looping on errors

local function reportLeft(left)
	if not ns.db.reportLeft or #left == 0 then return end
	local parts = {}
	for _, entry in ipairs(left) do
		local item = entry.item
		local text = item.link or item.name or "?"
		if (item.count or 1) > 1 then text = text .. " x" .. item.count end
		if entry.value then
			local worth = ns.Money(entry.value)
			if item.stackable then
				if ns.db.stackValue ~= "each" then
					worth = "stack of " .. item.maxStack .. ": " .. worth
				else
					worth = worth .. " each"
				end
			end
			text = text .. " (" .. worth .. (entry.priceName and ", " .. entry.priceName or "") .. ")"
		end
		parts[#parts + 1] = text
	end
	ns.Print("left behind: " .. table.concat(parts, ", "))
end

local function closeIfDone()
	if session and session.evaluated and ns.db.afterLoot == "close"
		and not session.keepOpen and next(session.pending) == nil then
		CloseLoot()
	end
end

-- Gathering: herbs, ore, fishing, skinning, disenchanting, and items you open (lockboxes, clams).
-- A skinned corpse is a creature like a killed one, so skinning is known by the cast that opened
-- the loot. Only gathering casts count: any other cast just before looting (a shot at the next
-- enemy while looting the last one) is still a kill's loot.
local GATHER_CAST_WINDOW = 1 -- seconds between a finished gathering cast and the loot opening
-- One spell of each kind; its other ranks and versions share its name.
local GATHER_SPELLS = {
	8613,    -- Skinning
	2366,    -- Herbalism
	1235236, -- Herb Gathering
	2575,    -- Mining
	7620,    -- Fishing
	13262,   -- Disenchant
}
local gatherNames -- [spell name] = true, filled on the first cast
local lastGatherCast = 0

local function spellName(spellID)
	if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spellID) end
	return (GetSpellInfo(spellID))
end

local function isGatherSpell(spellID)
	-- The game can hide which spell was cast; a hidden one can't be told apart, so it doesn't count.
	if type(spellID) ~= "number" or (issecretvalue and issecretvalue(spellID)) then return false end
	if not gatherNames then
		gatherNames = {}
		for _, id in ipairs(GATHER_SPELLS) do
			local name = spellName(id)
			if name then gatherNames[name] = true end
		end
	end
	local name = spellName(spellID)
	return name ~= nil and gatherNames[name] == true
end

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	if unit == "player" and isGatherSpell(spellID) then lastGatherCast = GetTime() end
end)

local function isSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

local function hasItemSource(...)
	for i = 1, select("#", ...), 2 do
		local guid = select(i, ...)
		if type(guid) == "string" and not isSecret(guid) and guid:find("^Item") then return true end
	end
	return false
end

local SKINNING = 393 -- SkillLine ID for Skinning, so skinnable corpses can be cleared
local SKINNABLE_TYPES = {
	-- Beast (CreatureType 1)
	Beast = true,
	Wildtier = true,     -- deDE
	Bestia = true,       -- esES / esMX / itIT
	["Bête"] = true,     -- frFR
	["야수"] = true,      -- koKR
	Fera = true,         -- ptBR
	["Животное"] = true, -- ruRU
	["Зверь"] = true,
	["野兽"] = true,      -- zhCN
	["野獸"] = true,      -- zhTW
	-- Dragonkin (CreatureType 2)
	Dragonkin = true,
	Drachkin = true,     -- deDE
	Dragonante = true,   -- esES / esMX
	Draconien = true,    -- frFR
	["용족"] = true,      -- koKR
	Draconiano = true,   -- ptBR
	["Дракон"] = true,   -- ruRU
	["龙类"] = true,      -- zhCN
	["龍類"] = true,      -- zhTW
}
local NON_SKINNABLE_FAMILIES = {
	-- Spider (CreatureFamily 3)
	Spider = true,
	Spinne = true,       -- deDE
	["Araña"] = true,    -- esES / esMX
	["Araignée"] = true, -- frFR
	["거미"] = true,      -- koKR
	Aranha = true,       -- ptBR
	["Паук"] = true,     -- ruRU
	["蜘蛛"] = true,      -- zhCN / zhTW
	-- Crab (CreatureFamily 8)
	Crab = true,
	Krebs = true,        -- deDE
	Cangrejo = true,     -- esES / esMX
	Crabe = true,        -- frFR
	["게"] = true,        -- koKR
	Caranguejo = true,   -- ptBR
	["Краб"] = true,     -- ruRU
	["螃蟹"] = true,      -- zhCN / zhTW
	-- Carrion Bird (CreatureFamily 7)
	["Carrion Bird"] = true,
	Aasvogel = true,         -- deDE
	["Carroñero"] = true,    -- esES / esMX
	Charognard = true,       -- frFR
	["독수리"] = true,        -- koKR
	["Ave Carniceira"] = true, -- ptBR
	["Падальщик"] = true,    -- ruRU
	["食腐鸟"] = true,        -- zhCN
	["食腐鳥"] = true,        -- zhTW
	-- Bird of Prey (CreatureFamily 26)
	["Bird of Prey"] = true,
	Raubvogel = true,        -- deDE
	["Ave rapaz"] = true,    -- esES / esMX
	["Oiseau de proie"] = true, -- frFR
	["맹금"] = true,          -- koKR
	["Ave de Rapina"] = true, -- ptBR
	["Сова"] = true,         -- ruRU
	["猛禽"] = true,          -- zhCN / zhTW
}
local SKINNABLE_TYPE_IDS = { [1] = true, [2] = true } -- 1 = Beast, 2 = Dragonkin
local SPECIAL_CREATURE_TYPES = {
	-- Humanoid (CreatureType 7): most aren't skinnable, except yetis and wendigos
	Humanoid = "humanoid",     -- enUS / deDE / itIT
	Humanoide = "humanoid",    -- esES / esMX / ptBR
	["Humanoïde"] = "humanoid", -- frFR
	["인간형"] = "humanoid",   -- koKR
	["Гуманоид"] = "humanoid", -- ruRU
	["人型生物"] = "humanoid", -- zhCN / zhTW
	-- Demon (CreatureType 3): most aren't skinnable, except Plaguehound runts and plaguehounds
	Demon = "demon",           -- enUS / itIT
	["Dämon"] = "demon",       -- deDE
	Demonio = "demon",         -- esES / esMX
	["Démon"] = "demon",       -- frFR
	["악마"] = "demon",         -- koKR
	["Demônio"] = "demon",     -- ptBR
	["Демон"] = "demon",       -- ruRU
	["恶魔"] = "demon",         -- zhCN
	["惡魔"] = "demon",         -- zhTW
}
local SPECIAL_TYPE_IDS = { [7] = "humanoid", [3] = "demon" }
local SKINNABLE_SPECIAL_NPCS = {
	-- Yetis and wendigos (Humanoid)
	[1134] = true,   -- Young Wendigo
	[1135] = true,   -- Wendigo
	[1271] = true,   -- Old Icebeard
	[1388] = true,   -- Vagash
	[2248] = true,   -- Cave Yeti
	[2249] = true,   -- Ferocious Yeti
	[2250] = true,   -- Mountain Yeti
	[2251] = true,   -- Giant Yeti
	[5292] = true,   -- Feral Scar Yeti
	[5293] = true,   -- Hulking Feral Scar
	[5295] = true,   -- Enraged Feral Scar
	[5296] = true,   -- Rage Scar Yeti
	[5297] = true,   -- Elder Rage Scar
	[5299] = true,   -- Ferocious Rage Scar
	[7457] = true,   -- Rogue Ice Thistle
	[7458] = true,   -- Ice Thistle Yeti
	[7459] = true,   -- Ice Thistle Matriarch
	[7460] = true,   -- Ice Thistle Patriarch
	[7848] = true,   -- Lurking Feral Scar
	[13959] = true,  -- Alterac Yeti
	[271486] = true, -- Wendigo Shaman (Forever)
	[271530] = true, -- Elder Wendigo (Forever)
	[274258] = true, -- Deepscar Brute (Forever)
	[274259] = true, -- Deepscar Yeti (Forever)
	-- Plaguehounds (Demon in Classic/TBC/Forever)
	[8596] = true,   -- Plaguehound Runt
	[8597] = true,   -- Plaguehound
	[8598] = true,   -- Frenzied Plaguehound
	[8599] = true,   -- Plaguehound Mastiff
}
local SPECIAL_NAME_PATTERNS = {
	humanoid = {
		"yeti", "yéti", "jeti", "wendigo",
		"йети", "вендиго",
		"예티", "웬디고",
		"雪人", "雪怪", "雪霸",
	},
	demon = {
		"plaguehound", "seuchenhund", "chien de la peste", "perro de la plaga",
		"чумной гончей", "чумная гончая",
		"역병사냥개",
		"瘟疫猎犬", "瘟疫獵犬",
	},
}
local FALLBACK_UNITS = { "npc", "mouseover", "softinteract", "softenemy", "target" }
local recentSkinnable = {}     -- [guid] = true for skinnable corpses seen recently
local recentNonSkinnable = {}  -- [guid] = true for confirmed non-skinnable units
local recentSkinnableNpcs = {} -- [npcID] = true for creature templates seen as skinnable

local function npcIDFromGUID(guid)
	if type(guid) ~= "string" or isSecret(guid) then return nil end
	local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
	if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
	return id and tonumber(id) or nil
end

local function isSkinnableSpecial(unit, guid, specialKey)
	local npcID = npcIDFromGUID(guid)
	if npcID and SKINNABLE_SPECIAL_NPCS[npcID] then return true end
	local patterns = SPECIAL_NAME_PATTERNS[specialKey]
	if patterns and UnitName then
		local name = UnitName(unit)
		if type(name) == "string" and not isSecret(name) then
			local lower = name:lower()
			for _, needle in ipairs(patterns) do
				if lower:find(needle, 1, true) then return true end
			end
		end
	end
	return false
end

local function unitSkinnableState(unit, guid)
	if not UnitCreatureType then return nil end
	local kind, typeID = UnitCreatureType(unit)
	if isSecret(kind) or isSecret(typeID) then return nil end
	local specialKey = (kind and SPECIAL_CREATURE_TYPES[kind]) or (typeID and SPECIAL_TYPE_IDS[typeID])
	if specialKey then
		return isSkinnableSpecial(unit, guid, specialKey)
	end
	local skinnable = (kind and SKINNABLE_TYPES[kind]) or (typeID and SKINNABLE_TYPE_IDS[typeID])
	if not skinnable then
		return (kind ~= nil or typeID ~= nil) and false or nil
	end
	local family = UnitCreatureFamily and UnitCreatureFamily(unit)
	if family and not isSecret(family) and NON_SKINNABLE_FAMILIES[family] then
		return false
	end
	return true
end

local function recordIfSkinnable(unit)
	if not (UnitGUID and UnitCreatureType) then return end
	local guid = UnitGUID(unit)
	if type(guid) ~= "string" or isSecret(guid) then return end
	local state = unitSkinnableState(unit, guid)
	if state == nil then return end
	local npcID = npcIDFromGUID(guid)
	if state then
		recentSkinnable[guid] = true
		recentNonSkinnable[guid] = nil
		if npcID then recentSkinnableNpcs[npcID] = true end
	else
		recentNonSkinnable[guid] = true
	end
end

local function recordVisibleUnits()
	for _, unit in ipairs(FALLBACK_UNITS) do recordIfSkinnable(unit) end
	recordIfSkinnable("focus")
	if C_NamePlate and C_NamePlate.GetNamePlates then
		for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
			if plate and not (plate.IsForbidden and plate:IsForbidden()) then
				local token = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
				if token then recordIfSkinnable(token) end
			end
		end
	end
	for i = 1, 4 do recordIfSkinnable("party" .. i .. "target") end
end

ns.On("PLAYER_TARGET_CHANGED", function() recordIfSkinnable("target") end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() recordIfSkinnable("mouseover") end)
ns.On("PLAYER_SOFT_INTERACT_CHANGED", function() recordIfSkinnable("softinteract") end)
ns.On("PLAYER_SOFT_ENEMY_CHANGED", function() recordIfSkinnable("softenemy") end)
ns.On("NAME_PLATE_UNIT_ADDED", function(unit) if unit then recordIfSkinnable(unit) end end)
ns.On("PLAYER_ENTERING_WORLD", function()
	recentSkinnable = {}
	recentNonSkinnable = {}
	recentSkinnableNpcs = {}
end)

local function inspectSkinnableSources(...)
	local hasPlain, hasSecret = false, false
	for i = 1, select("#", ...), 2 do
		local guid = select(i, ...)
		if isSecret(guid) then
			hasSecret = true
		elseif type(guid) == "string" then
			hasPlain = true
			if recentSkinnable[guid] then return true, true end
			if not recentNonSkinnable[guid] then
				local npcID = npcIDFromGUID(guid)
				if npcID and (recentSkinnableNpcs[npcID] or SKINNABLE_SPECIAL_NPCS[npcID]) then return true, true end
			end
		end
	end
	return false, hasPlain and not hasSecret
end

local function hasSecretLootUnitGUID()
	if not UnitGUID then return false end
	for _, unit in ipairs(FALLBACK_UNITS) do
		if (not UnitExists or UnitExists(unit)) and isSecret(UnitGUID(unit)) then
			return true
		end
	end
	return false
end

local function isSkinnableSlot(slot)
	if not (ns.HasProfession and ns.HasProfession(SKINNING)) then return false end
	if GetLootSourceInfo then
		local matched, mapped = inspectSkinnableSources(GetLootSourceInfo(slot))
		if matched then return true end
		if mapped and not hasSecretLootUnitGUID() then return false end
	end
	for _, unit in ipairs(FALLBACK_UNITS) do
		local dead = UnitIsDead and UnitIsDead(unit)
		local guid = UnitGUID and UnitGUID(unit)
		if dead ~= nil and not isSecret(dead) and dead and unitSkinnableState(unit, guid) == true then
			return true
		end
	end
	return false
end

local function isGathering()
	if IsFishingLoot and IsFishingLoot() then return true end
	if GetTime() - lastGatherCast <= GATHER_CAST_WINDOW then return true end
	if GetLootSourceInfo then
		for slot = 1, GetNumLootItems() do
			-- Loot from an item you opened (a lockbox, clam, something disenchanted). World chests stay filtered.
			if hasItemSource(GetLootSourceInfo(slot)) then return true end
		end
	end
	return false
end

local function slotContentState(slot)
	local _, _, _, currencyID, _, locked, _, _, _, isCoin = GetLootSlotInfo(slot)
	local slotType = GetLootSlotType(slot)
	local hasContent = isCoin or currencyID ~= nil or (slotType ~= nil and slotType ~= Enum.LootSlotType.None)
	return hasContent, locked == true
end

local function hasNewSlots(current, numItems)
	local seen = current.seenSlots
	if not seen then return numItems > 0 end
	for slot = 1, numItems do
		if not seen[slot] and slotContentState(slot) then return true end
	end
	return false
end

local scheduleRetry

local function retryPending(current)
	current.retryScheduled = nil
	if session ~= current or current.keepOpen or next(current.pending) == nil then return end
	current.retries = (current.retries or 0) + 1
	local remaining = false
	for _, slot in ipairs(current.takeOrder or {}) do
		if current.pending[slot] then
			local hasContent, locked = slotContentState(slot)
			if not hasContent then
				current.pending[slot] = nil
			else
				remaining = true
				if not locked then LootSlot(slot) end
			end
		end
	end
	if remaining then
		scheduleRetry(current)
	else
		closeIfDone()
	end
end

scheduleRetry = function(current)
	if current.retryScheduled or (current.retries or 0) >= MAX_RETRIES
		or current.keepOpen or next(current.pending) == nil then
		return
	end
	current.retryScheduled = true
	C_Timer.After(RETRY_WAIT, function() retryPending(current) end)
end

local function processLoot(current, allowDefer)
	if session ~= current then return end
	current.deferring = nil
	local numItems = GetNumLootItems()
	-- Retail can fire LOOT_READY before slots populate; let a later LOOT_READY or LOOT_OPENED run.
	if numItems <= 0 then return end
	local gathering = ns.db.gathering
	if gathering and ns.HasProfession and ns.HasProfession(SKINNING) then
		recordVisibleUnits()
	end
	local takeAll = not ns.char.enabled or (gathering and isGathering())
	current.seenSlots = current.seenSlots or {}
	local promoteAll = takeAll and not current.takeAll

	-- If any "value"-ruled item isn't cached yet, request its info and retry once briefly
	-- instead of immediately falling back to db.noPrice.
	if allowDefer and not takeAll then
		local waiting = false
		for slot = 1, numItems do
			if not current.seenSlots[slot] then
				local item = ns.SlotItem(slot)
				if item.kind == "item" and not item.locked and not item.known and item.itemID
					and not (gathering and isSkinnableSlot(slot)) then
					local row = ns.QualityRow(item.quality)
					if row and row.action == "value" then
						C_Item.RequestLoadItemDataByID(item.itemID)
						waiting = true
					end
				end
			end
		end
		if waiting then
			current.deferring = true
			C_Timer.After(UNCACHE_WAIT, function() processLoot(current, false) end)
			return
		end
	end

	local take, left = {}, {}
	local questTaken, attTaken = {}, {}
	for slot = 1, numItems do
		if not current.seenSlots[slot] or promoteAll then
			current.seenSlots[slot] = true
			local item = ns.SlotItem(slot)
			if item.kind ~= "none" and not item.locked and not current.pending[slot] then
				local wanted, reason, value, priceName
				local questNeeded = false
				if takeAll or (gathering and isSkinnableSlot(slot)) then
					wanted = true
				else
					wanted, reason, value, priceName = ns.Decide(item, questTaken, attTaken)
					questNeeded = wanted and type(reason) == "string" and reason:sub(1, 11) == "needed for "
				end
				local droppedValue
				if value then
					local asStack = item.stackable and ns.db.stackValue ~= "each"
					if asStack and (item.maxStack or 1) > 0 then
						droppedValue = (value / item.maxStack) * (item.count or 1)
					else
						droppedValue = value * (item.count or 1)
					end
				end
				local entry = {
					slot = slot, item = item, value = value, droppedValue = droppedValue,
					priceName = priceName, questNeeded = questNeeded,
				}
				table.insert(wanted and take or left, entry)
			end
		end
	end

	if ns.db.valuableFirst then
		for _, entry in ipairs(take) do entry.prio, entry.sortVal = sortOrder(entry) end
		table.sort(take, function(a, b)
			if a.prio ~= b.prio then return a.prio > b.prio end
			if a.sortVal ~= b.sortVal then return a.sortVal > b.sortVal end
			return a.slot < b.slot
		end)
	end

	current.evaluated = true
	current.takeAll = takeAll
	local newSlots, order = {}, current.takeOrder or {}
	for _, entry in ipairs(take) do
		current.pending[entry.slot] = true
		order[#order + 1] = entry.slot
		newSlots[#newSlots + 1] = entry.slot
	end
	current.takeOrder = order
	for _, slot in ipairs(newSlots) do LootSlot(slot) end
	reportLeft(left)

	if #newSlots > 0 then scheduleRetry(current) end

	-- Nothing wanted: close once the window has opened, so the corpse keeps the rest.
	if #take == 0 and #left > 0 then C_Timer.After(0, closeIfDone) end
end

local function handleLootEvent(autoLoot)
	-- The game is picking up everything itself: its Auto Loot is on, or its Auto Loot key is held.
	if autoLoot then return false end
	if not session then session = { pending = {}, seenSlots = {} } end
	if session.deferring then return true end
	local numItems = GetNumLootItems()
	if not session.evaluated or (not session.takeAll and ns.db.gathering and isGathering())
		or hasNewSlots(session, numItems) then
		processLoot(session, not session.evaluated)
	end
	return true
end

ns.On("LOOT_READY", handleLootEvent)

ns.On("LOOT_SLOT_CHANGED", function(slot)
	if not session or session.deferring or session.keepOpen then return end
	if slot and not session.seenSlots[slot] and slotContentState(slot) then
		processLoot(session, not session.evaluated)
	elseif next(session.pending) ~= nil then
		scheduleRetry(session)
	end
end)

ns.On("LOOT_SLOT_CLEARED", function(slot)
	if not session or not session.pending[slot] then return end
	session.pending[slot] = nil
	closeIfDone()
end)

ns.On("LOOT_OPENED", function(autoLoot)
	if not handleLootEvent(autoLoot) then return end
	closeIfDone()
end)

-- Full bags, or as many of an item as you can carry: what's wanted stays in the loot window.
ns.On("UI_ERROR_MESSAGE", function(_, message)
	if not session or session.keepOpen or next(session.pending) == nil then return end
	if message == ERR_INV_FULL or message == ERR_ITEM_MAX_COUNT then
		session.keepOpen = true
		ns.Print("couldn't pick up everything you wanted (" .. message .. "), so the loot window stays open.")
	end
end)

ns.On("LOOT_CLOSED", function()
	session = nil
end)

---------------------------------------------------------------------------
-- The game's Auto Loot setting
---------------------------------------------------------------------------

function ns.GameAutoLootOn()
	return GetCVarBool("autoLootDefault")
end

function ns.TurnOffGameAutoLoot()
	SetCVar("autoLootDefault", "0")
	ns.Fire("SettingChanged", "gameAutoLoot")
	ns.Print("the game's Auto Loot is off; PickUp Filter picks up your loot now. Hold Shift while looting to take everything.")
end

StaticPopupDialogs.PICKUPFILTER_AUTOLOOT = {
	text = "PickUp Filter picks up your loot itself and leaves the junk behind. The game's own Auto Loot takes everything first, so it has to be off.\n\nTurn off the game's Auto Loot?",
	button1 = "Turn it off",
	button2 = "Not now",
	OnAccept = function() ns.TurnOffGameAutoLoot() end,
	OnCancel = function()
		ns.Print("the game's Auto Loot is still on, so nothing is filtered. You can turn it off in /puf.")
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

ns.On("PLAYER_LOGIN", function()
	if ns.char.enabled and ns.GameAutoLootOn() and not ns.global.autoLootAsked then
		ns.global.autoLootAsked = true
		StaticPopup_Show("PICKUPFILTER_AUTOLOOT")
	end
end)

ns.On("CVAR_UPDATE", function(name)
	if name == "autoLootDefault" or name == "AUTO_LOOT_DEFAULT_TEXT" then
		ns.Fire("SettingChanged", "gameAutoLoot")
	end
end)
