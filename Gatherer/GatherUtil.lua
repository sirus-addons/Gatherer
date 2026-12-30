--[[
	Gatherer Addon for World of Warcraft(tm).
	Version: 3.1.14 (<%codename%>)
	Revision: $Id: GatherUtil.lua 783 2008-12-05 08:13:41Z Esamynn $

	License:
	This program is free software; you can redistribute it and/or
	modify it under the terms of the GNU General Public License
	as published by the Free Software Foundation; either version 2
	of the License, or (at your option) any later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program(see GPL.txt); if not, write to the Free Software
	Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.

	Note:
		This AddOn's source code is specifically designed to work with
		World of Warcraft's interpreted AddOn system.
		You have an implicit licence to use this AddOn with these facilities
		since that is it's designated purpose as per:
		http://www.fsf.org/licensing/licenses/gpl-faq.html#InterpreterIncompat

	Utility functions
]]

local Astrolabe = DongleStub(Gatherer.AstrolabeVersion)

function Gatherer.Util.BreakLink(link)

	if (type(link) ~= 'string') then return end
	local i,j, item, name = string.find(link, "|H(.-)|h[[](.-)[]]|h")
	if not item then return end
	local itype, id, enchant, slot1,slot2,slot3,slot4, random, uniq = strsplit(":", item)
	
	if (random == nil) then
		random, uniq = slot1, slot2
		slot1, slot2, slot3, slot4 = 0, 0, 0, 0
	end
	return
		tonumber(id) or 0,
		tonumber(enchant) or 0,
		tonumber(random) or 0,
		tonumber(slot1) or 0,
		tonumber(slot2) or 0,
		tonumber(slot3) or 0,
		tonumber(slot4) or 0,
		tonumber(uniq) or 0,
		name, itype
end

function Gatherer.Util.ChatPrint(str)
	if ( DEFAULT_CHAT_FRAME ) then
		DEFAULT_CHAT_FRAME:AddMessage(str, 1.0, 0.5, 0.25)
	end
end

local skillTypes = {}
for gatherType, key in pairs({ HERB = "TRADE_HERBALISM", MINE = "TRADE_MINING" }) do
	local skillName = Gatherer.Locale.TrClient(key)
	if ( skillName ) then
		skillTypes[skillName] = gatherType
	end
end

local skillLines = { [182] = "HERB", [186] = "MINE" }

function Gatherer.Util.GetSkills()
	local ranks = {}
	for _, profession in pairs({ GetProfessions() }) do
		local name, _, rank, _, _, _, skillLine, bonus = GetProfessionInfo(profession)
		local gatherType = skillLines[skillLine] or skillTypes[name]
		if gatherType and rank then
			ranks[gatherType] = rank + (bonus or 0)
		end
	end
	Gatherer.Var.Skills.HERB = ranks.HERB
	Gatherer.Var.Skills.MINE = ranks.MINE
	Gatherer.MiniNotes.ForceUpdate()
	Gatherer.MapNotes.Invalidate()
	Gatherer.MapNotes.MapDraw()
end

local pendingSkillCheck

function Gatherer.Util.QueueSkillCheck()
	if ( pendingSkillCheck ) then
		pendingSkillCheck:Cancel()
	end
	pendingSkillCheck = C_Timer.NewTimer(1, Gatherer.Util.GetSkills)
end

local trackingModes = {}
local function TextureName(texture)
	return type(texture) == "string" and strlower(texture:match("[^/\\]+$") or "") or texture
end

function Gatherer.Util.UpdateTrackingState()
	wipe(trackingModes)
	for i = 1, GetNumTrackingTypes() do
		local _, texture, active = GetTrackingInfo(i)
		if active and active ~= 0 and texture then
			for icon, mode in pairs(Gatherer.Constants.TrackingTextures) do
				if TextureName(texture) == TextureName(icon) then
					trackingModes[mode] = true
				end
			end
		end
	end
end

function Gatherer.Util.IsNodeTracked( nodeId )
	local trackType = Gatherer.Nodes.Objects[nodeId]
	
	local category = Gatherer.Categories.ObjectCategories[nodeId]
	trackType = Gatherer.Constants.TrackingOverrides[category] or trackType
	
	return trackingModes[trackType] or false
end


local function NormalizeName(text)
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^[^\r\n]*")
	return (utf8.lower(strtrim(text)):gsub("ё", "е"))
end

local nodeIDs = {}
local nodeNames = {}
for name, objid in pairs(Gatherer.Nodes.Names) do
	nodeNames[objid] = name
	nodeIDs[NormalizeName(name)] = objid
end

if GetLocale() == "ruRU" then
	for name, objid in pairs({
		["Ароматитовая жила"] = 1610,
		["Драконьи зубы"] = 2044,
		["Печаль-трава"] = 176587,
		["Окованный железом большой сундук"] = 74447,
		["Окованный мифрилом большой сундук"] = 131978,
		["Ящик с припасами Орды"] = 142191,
		["Сундучок Алого ордена"] = 179498,
		["Частичка Вечного льда"] = 193997,
	}) do
		nodeIDs[NormalizeName(name)] = objid
	end
end

function Gatherer.Util.GetNodeID(text)
	if type(text) ~= "string" then return end
	local id = Gatherer.Nodes.Names[text] or nodeIDs[NormalizeName(text)]
	return Gatherer.Nodes.ReMappings[id] or id
end

function Gatherer.Util.GetNodeName(objectID)
	return Gatherer.Categories.CategoryNames[objectID] or nodeNames[objectID] or ("Unknown: "..objectID)
end

local lastQuery, matches
function Gatherer.Util.FindNodes(query)
	if query ~= lastQuery then
		lastQuery, matches = query, {}
		local search = NormalizeName(query)
		for name, id in pairs(nodeIDs) do
			if name:find(search, 1, true) then
				matches[Gatherer.Nodes.ReMappings[id] or id] = true
			end
		end
		for id, name in pairs(Gatherer.Categories.CategoryNames) do
			if Gatherer.Nodes.Objects[id] and NormalizeName(name):find(search, 1, true) then
				matches[id] = true
			end
		end
	end
	return matches
end

local parseStrings = {}
local parseStringInfo = {}
local returnCache = {}

local function processMatches( format, ... )
	local parseInfo = parseStringInfo[format]
	for i = 1, select("#", ...) do
		if ( parseInfo[i] ) then
			returnCache[i] = select(parseInfo[i], ...)
		else
			returnCache[i] = ""
		end
	end
	return unpack(returnCache, 1, select("#", ...))
end

local function replaceAllBut( char )
	if ( char ~= "$" and char ~= "%" ) then
		return "%"..char
	end
end

function Gatherer.Util.ParseFormattedMessage(format, message)
	if not format or type(message) ~= "string" then return end
	format = format:gsub("|3%-%d+%((%%s)%)", "%1")
	local parser = parseStrings[format]
	if not ( parser ) then
		parser = string.gsub(format, "([%p])", replaceAllBut)
		local parseInfo = {}
		local curPos = 0
		local count = 0
		local function analyzeMatch( index, check, type )
			if ( #index > 1 ) then return end
			index = tonumber(index)
			if ( index ) then
				curPos = index
				if ( check ~= "$" ) then
					return
				end
			else
				curPos = curPos + 1
			end
			local replacement
			if ( type == "s" ) then
				replacement = "(.-)"
			elseif ( type == "d" ) then
				replacement = "(-?%d+)"
			else
				return
			end
			count = count + 1
			parseInfo[curPos] = count
			return replacement
		end
		parser = string.gsub(parser, "%%(%d?)(%$?)([sd])", analyzeMatch)
		parseStringInfo[format] = parseInfo
		parser = string.gsub(parser, "%$", "%%$")
		parser = "^"..parser.."$"
		parseStrings[format] = parser
	end
	return processMatches(format, string.match(message, parser))
end

local nodeTextures = {}
local trimmedTextures = {}

function Gatherer.Util.GetNodeTexture( nodeID )
	local texture = nodeTextures[nodeID]
	if not ( texture ) then
		if ( Gatherer.Icons[nodeID] ) then
			texture = "Interface\\AddOns\\Gatherer\\Icons\\"..Gatherer.Icons[nodeID]
		else
			local prime = Gatherer.DropRates.GetPrimaryItem(nodeID)
			texture = prime and select(10, GetItemInfo(prime))
			if not ( texture ) then
				return "Interface\\AddOns\\Gatherer\\Shaded\\Red", false
			end
			trimmedTextures[nodeID] = true
		end
		nodeTextures[nodeID] = texture
	end
	return texture, trimmedTextures[nodeID] or false
end

Gatherer.Util.ZoneNames = Astrolabe.ZoneNames

function Gatherer.Util.GetPositionInCurrentZone()
	return Astrolabe:GetCurrentPlayerPosition()
end

function Gatherer.Util.GetWorldMapZone()
	return Astrolabe:MapToZone(WorldMapFrame:GetMapID())
end

function Gatherer.Util.ZoneDistance( continent, zone, x1, y1, x2, y2 )
	local dist = Astrolabe:ComputeDistance(continent, zone, x1, y1, continent, zone, x2, y2)
	if not ( dist and dist > 0 ) then
		local dx, dy = x2 - x1, y2 - y1
		dist = math.sqrt(dx*dx + dy*dy) * 3500
	end
	return dist
end


function Gatherer.Util.SecondsToTime(seconds, noSeconds)
	local time = ""
	local count = 0
	local GetText = Gatherer.Locale.GetText
	seconds = floor(seconds)
	if ( seconds >= 604800 ) then
		local tempTime = floor(seconds / 604800)
		time = tempTime.." "..GetText("WEEKS_ABBR", tempTime).." "
		seconds = (seconds % 604800)
		count = count + 1
	end
	if ( seconds >= 86400  ) then
		local tempTime = floor(seconds / 86400)
		time = time..tempTime.." "..GetText("DAYS_ABBR", tempTime).." "
		seconds = (seconds % 86400)
		count = count + 1
	end
	if ( count < 2 and seconds >= 3600  ) then
		local tempTime = floor(seconds / 3600)
		time = time..tempTime.." "..GetText("HOURS_ABBR", tempTime).." "
		seconds = (seconds % 3600)
		count = count + 1
	end
	if ( count < 2 and seconds >= 60  ) then
		local tempTime = floor(seconds / 60)
		time = time..tempTime.." "..GetText("MINUTES_ABBR",tempTime).." "
		seconds = (seconds % 60)
		count = count + 1
	end
	if ( count < 2 and seconds > 0 and not noSeconds ) then
		time = time..seconds.." "..GetText("SECONDS_ABBR", seconds).." "
	end
	return time
end
