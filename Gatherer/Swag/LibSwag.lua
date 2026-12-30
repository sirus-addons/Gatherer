--[[

	LibSwag - A library to help you keep track of all your swag.

	Revision: $Id: LibSwag.lua 730 2008-05-19 23:09:27Z Esamynn $

	License:
		This library is free software; you can redistribute it and/or
		modify it under the terms of the GNU Lesser General Public
		License as published by the Free Software Foundation; either
		version 2.1 of the License, or (at your option) any later version.

		This library is distributed in the hope that it will be useful,
		but WITHOUT ANY WARRANTY; without even the implied warranty of
		MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
		Lesser General Public License for more details.

		You should have received a copy of the GNU Lesser General Public
		License along with this library; if not, write to the Free Software
		Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301  USA

-----------------------------------------------------------------------------------

USAGE:

  * Add LibSwagData to your addons .toc file as a SavedVariable
  * Call LibSwag.Init() when your addon is fully loaded (ie your SV's are loaded)
  * Call LibSwag.RegisterHook( <<yourLootFunction>>, <<yourCastFunction>> ) to recieve swag data.

yourCastFunction will be called at the start of any cast-based gather (other than fishing)
yourLootFunction will be called when the lootbox pops up at the end of gathers.
They will both be called with the following parameters:
  yourFunction(lootType, lootTable, coinAmount, extraData)
    * lootType is a string and will be one of:
    	KILL, FISH, SKIN, MINE, HERB or OPEN
    * lootTable is an array of tables with the following format:
    	{ { link = "...", name = "...", count = ... }, ... }
		(this value will always be nil for yourCastFunction)
    * coinAmount is the amount of coinage in the loot (in copper)
		(this value will always be nil for yourCastFunction)
    * extraData is a table whose contents is dependant on the lootType:
    	For SKIN, MINE, HERB and OPEN: { tip = "...", time = "..." }
  		For KILL: { unit = "...", level = ... }
  		Everything else: nil

]]

local myVersion = 0201

-- Check versioning to see if we need to upgrade the existing library
local create = false
local update = false
if (not LibSwag) then
	create = true
elseif (LibSwag.version < myVersion) then
	update = true
end

-- If there's something for us to do, then build the library functions
if (create or update) then
	local myLib = {}
	myLib.version = myVersion;

	-- Event handler functions
	function myLib.OnEvent(event, ...)
		if (event == "LOOT_OPENED") then
			LibSwag.Loot()
		elseif ((event == "UNIT_SPELLCAST_SUCCEEDED") or
				(event == "UNIT_SPELLCAST_FAILED") or
			(event == "UNIT_SPELLCAST_FAILED_QUIET") or
				(event == "UNIT_SPELLCAST_INTERRUPTED") or
				(event == "UNIT_SPELLCAST_SENT")) then
			LibSwag.Spell(event, ...)
		elseif (event == "UPDATE_MOUSEOVER_UNIT") or (event == "CURSOR_UPDATE") then
			LibSwag.SetTooltip()
		end
	end

	-- Spell names and types
	do
		local GetSpellInfo = function( ... ) return GetSpellInfo(...) or "" end -- prevent nil key errors (just being paranoid)
		myLib.lootSpells = {
			[GetSpellInfo(2366)] =   "HERB", -- Herb Gathering(Apprentice)
			[GetSpellInfo(2575)] =   "MINE", -- Mining(Apprentice)
			[GetSpellInfo(1804)] =   "OPEN", -- Pick Lock()
			[GetSpellInfo(3365)] =   "OPEN", -- Opening()
			[GetSpellInfo(3366)] =   "OPEN", -- Opening()
			[GetSpellInfo(6247)] =   "OPEN", -- Opening()
			[GetSpellInfo(6249)] =   "OPEN", -- Opening()
			[GetSpellInfo(6477)] =   "OPEN", -- Opening()
			[GetSpellInfo(6478)] =   "OPEN", -- Opening()
			[GetSpellInfo(6509)] =   "OPEN", -- Opening()
			[GetSpellInfo(6658)] =   "OPEN", -- Opening()
			[GetSpellInfo(6802)] =   "OPEN", -- Opening()
			[GetSpellInfo(8917)] =   "OPEN", -- Opening()
			[GetSpellInfo(21248)] =  "OPEN", -- Opening()
			[GetSpellInfo(21288)] =  "OPEN", -- Opening()
			[GetSpellInfo(21651)] =  "OPEN", -- Opening()
			[GetSpellInfo(24390)] =  "OPEN", -- Opening()
			[GetSpellInfo(24391)] =  "OPEN", -- Opening()
			[GetSpellInfo(26868)] =  "OPEN", -- Opening()
			[GetSpellInfo(39220)] =  "OPEN", -- Opening()
			[GetSpellInfo(39264)] =  "OPEN", -- Opening()
			[GetSpellInfo(45137)] =  "OPEN", -- Opening()
			[GetSpellInfo(22810)] =  "OPEN", -- Opening - No Text()
		}
		myLib.lootSpells[""] = nil -- clear out any useless entries
	end

	-- Tracks spell events to determine loot sequences
	function myLib.Spell(event, caster, spell, rank, target, castID)
		if caster ~= "player" or not myLib.lootSpells[spell] then return end
		if event == "UNIT_SPELLCAST_SENT" then
			if type(target) ~= "string" or target == "" then target = nil end
			LibSwag.SetTooltip()
			LibSwag.tracker = {
				spell = spell, castID = castID, start = GetTime(),
				tooltip = target and { tip = target, time = GetTime() } or LibSwag.GetLastTip(),
			}
			return
		end
		local cast = LibSwag.tracker
		if not cast or cast.spell ~= spell or cast.ended then return end
		if cast.castID and target and cast.castID ~= target then return end
		if event == "UNIT_SPELLCAST_SUCCEEDED" then
			cast.ended = GetTime()
		else
			LibSwag.tracker = nil
			for _, callback in pairs(LibSwag.callbacks) do
				if callback.castHook then
					callback.castHook(myLib.lootSpells[spell], nil, nil, cast.tooltip)
				end
			end
		end
	end

	-- Records the loot that just happened and calls the hooked callbacks
	local function coinValue(text, template)
		local forms = template:match("|4([^;]+);")
		local pattern = template:gsub("%%d", "(%%d+)")
		if forms then
			for word in forms:gmatch("[^:]+") do
				local value = text:match((pattern:gsub("|4[^;]+;", word)))
				if value then return tonumber(value) end
			end
			return 0
		end
		return tonumber(text:match(pattern)) or 0
	end

	function myLib.RecordLoot(ltype, method)
		local loot = {}
		local coin = 0
		local count = GetNumLootItems()
		for i = 1, count do
			local lIcon, lName, lQuantity, lQuality = GetLootSlotInfo(i)
			local lLink = GetLootSlotLink(i)
			local slotType = GetLootSlotType(i)
			if slotType == LOOT_SLOT_MONEY and lName then
				coin = coin + coinValue(lName, COPPER_AMOUNT) + 100 * coinValue(lName, SILVER_AMOUNT) + 10000 * coinValue(lName, GOLD_AMOUNT)
			elseif slotType == LOOT_SLOT_ITEM and lLink then
				table.insert(loot, { link = lLink, name = lName, count = lQuantity })
			end
		end

		for i, callback in pairs(LibSwag.callbacks) do
			if (callback.lootHook) then
				callback.lootHook(ltype, loot, coin, method)
			end
		end
	end

	-- Allows dependant addons to hook into the loot sequence
	function myLib.RegisterHook(name, lootHook, castHook)
		table.insert(LibSwag.callbacks, { name = name, lootHook = lootHook, castHook = castHook })
	end

	-- Processes the lootbox for data
	function myLib.Loot()
		local spell
		if (LibSwag.tracker and LibSwag.tracker.spell and
			LibSwag.tracker.ended and GetTime() - LibSwag.tracker.ended < 1) then
			local lastSpell = LibSwag.tracker.spell
			spell = LibSwag.lootSpells[lastSpell]
		end
		if spell then
			local tip = LibSwag.tracker.tooltip
			LibSwag.tracker = nil
			return myLib.RecordLoot(spell, tip)
		end

	end

	-- Registers the library to recieve an event (if it does not already do so)
	function myLib.RegEvent(ev)
		if not LibSwagFrame["REG_"..ev] then
			LibSwagFrame:RegisterEvent(ev)
			LibSwagFrame["REG_"..ev] = true
		end
	end

	-- Function to store the last set tooltip text
	function myLib.SetTooltip(line, newtext, r,g,b,a)
		if ((line or 1) > 1) then return end
		local now = GetTime()

	    -- Get the original text from the tooltip
		if not line and not GameTooltip:IsShown() then return end
		local text = newtext or GameTooltipTextLeft1:GetText()
		if type(text) ~= "string" or text == "" then return end

		local mouseover = UnitName("mouseover")
		if ((not mouseover or mouseover:find(UNKNOWN)) and GetMouseFocus() == WorldFrame) then
			LibSwag.lastTipText = text
			LibSwag.lastTipTime = now
			--log("SetTooltip", N_INFO, "Tooltup Text + Time", "Found usable tooltip text =", text, " and time =", LibSwag.lastTipTime)
		else
			--log("SetTooltip", N_INFO, "Not interested", "Current mouseover is not a doodad. UnitName =", UnitName("mouseover"), " and focus =", (GetMouseFocus() and GetMouseFocus():GetName() or "nil"))
		end
	end
	-- Getter for the above function
	function myLib.GetLastTip()
		-- Loot boxes should pop up pretty quickly.. if the tooltip was last
		-- set more than 10 seconds ago, then discard it.
		local delta = 0
		if (LibSwag.lastTipTime) then delta = GetTime() - LibSwag.lastTipTime end
		if (not LibSwag.lastTipTime or delta > 1) then
			--log("GetLastTip", N_INFO, "Remove Last Tooltip", "Removing ancient tooltip data: text = ", LibSwag.lastTipText, "age =", delta)
			LibSwag.lastTipTime = nil
			LibSwag.lastTipText = nil
			return nil
		end
		--log("GetLastTip", N_INFO, "Get Last Tooltip", "Return last text =", LibSwag.lastTipText, "and time =", LibSwag.lastTipTime)
		return {
			tip = LibSwag.lastTipText,
			time = LibSwag.lastTipTime
		}
	end

    -- Replace the existing function definitions with this versions' functions somehow
	if (create) then
		LibSwag = myLib
	elseif (update) then
		for item, value in pairs(myLib) do
			LibSwag[item] = value
		end
	end

	-- Create a version independant frame if it doesn't exist
	if (not LibSwagFrame) then
		-- Setup a event handler stub (which won't change between versions)
		LibSwagFrame = CreateFrame("Frame", "LibSwagFrame")
		function LibSwagFrame.OnEvent(frame, event, ...) LibSwag.OnEvent(event, ...) end

		LibSwagFrame.ttLine = 0
		function LibSwagFrame.GameTooltipSetTextLeft1(this, ...)
			LibSwag.SetTooltip(1, ...)
		end
		hooksecurefunc(GameTooltipTextLeft1, "SetText", LibSwagFrame.GameTooltipSetTextLeft1)
		function LibSwagFrame.GameTooltipSetText(this, ...)
			local line = LibSwagFrame.ttLine + 1
			LibSwagFrame.ttLine = line
			LibSwag.SetTooltip(line, ...)
		end
		hooksecurefunc(GameTooltip, "SetText", LibSwagFrame.GameTooltipSetText)
		function LibSwagFrame.GameTooltipClearLines(this)
			LibSwagFrame.ttLine = 0
		end
		hooksecurefunc(GameTooltip, "ClearLines", LibSwagFrame.GameTooltipClearLines)

		-- Display the frame and set the event callback function
		LibSwagFrame:Show()
		LibSwagFrame:SetScript("OnEvent",  LibSwagFrame.OnEvent)
	end

	-- Initialize the callback table if it doesn't exist
	if (not LibSwag.callbacks) then
		LibSwag.callbacks = {}
	end

	-- Get the library to register for the relevant events
	LibSwag.RegEvent("LOOT_OPENED")
	LibSwag.RegEvent("UNIT_SPELLCAST_SENT")
	LibSwag.RegEvent("UNIT_SPELLCAST_SUCCEEDED")
	LibSwag.RegEvent("UNIT_SPELLCAST_INTERRUPTED")
	LibSwag.RegEvent("UNIT_SPELLCAST_FAILED")
	LibSwag.RegEvent("UNIT_SPELLCAST_FAILED_QUIET")
	LibSwag.RegEvent("UPDATE_MOUSEOVER_UNIT")
	LibSwag.RegEvent("CURSOR_UPDATE")
end

