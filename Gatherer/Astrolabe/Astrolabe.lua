--[[
Name: Astrolabe
Revision: $Rev: 107 $
$Date: 2009-08-05 00:34:29 -0700 (Wed, 05 Aug 2009) $
Author(s): Esamynn (esamynn at wowinterface.com)
Inspired By: Gatherer by Norganna
             MapLibrary by Kristofer Karlsson (krka at kth.se)
Documentation: http://wiki.esamynn.org/Astrolabe
SVN: http://svn.esamynn.org/astrolabe/
Description:
	This is a library for the World of Warcraft UI system to place
	icons accurately on both the Minimap and on Worldmaps.
	This library also manages and updates the position of Minimap icons
	automatically.

Copyright (C) 2006-2008 James Carrothers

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

Note:
	This library's source code is specifically designed to work with
	World of Warcraft's interpreted AddOn system.  You have an implicit
	licence to use this library with these facilities since that is its
	designated purpose as per:
	http://www.fsf.org/licensing/licenses/gpl-faq.html#InterpreterIncompat
]]

-- WARNING!!!
-- DO NOT MAKE CHANGES TO THIS LIBRARY WITHOUT FIRST CHANGING THE LIBRARY_VERSION_MAJOR
-- STRING (to something unique) OR ELSE YOU MAY BREAK OTHER ADDONS THAT USE THIS LIBRARY!!!
local LIBRARY_VERSION_MAJOR = "Gatherer-Astrolabe-0.4"
local LIBRARY_VERSION_MINOR = 109
local gathering = LIBRARY_VERSION_MAJOR == "Gatherer-Astrolabe-0.4"

if not DongleStub then error(LIBRARY_VERSION_MAJOR .. " requires DongleStub.") end
if not DongleStub:IsNewerVersion(LIBRARY_VERSION_MAJOR, LIBRARY_VERSION_MINOR) then return end

local Astrolabe = {};

local WorldMapSize, MinimapSize, ValidMinimapShapes;

function Astrolabe:GetVersion()
	return LIBRARY_VERSION_MAJOR, LIBRARY_VERSION_MINOR;
end


--------------------------------------------------------------------------------------------------------------
-- Config Constants
--------------------------------------------------------------------------------------------------------------

Astrolabe.MinimapUpdateMultiplier = 1;


--------------------------------------------------------------------------------------------------------------
-- Working Tables
--------------------------------------------------------------------------------------------------------------

Astrolabe.LastPlayerPosition = { 0, 0, 0, 0 };
Astrolabe.MinimapIcons = {};
Astrolabe.IconsOnEdge = {};
Astrolabe.IconsOnEdge_GroupChangeCallbacks = {};

Astrolabe.MinimapIconCount = 0
Astrolabe.ForceNextUpdate = false;
Astrolabe.IconsOnEdgeChanged = false;

-- This variable indicates whether we know of a visible World Map or not.
-- The state of this variable is controlled by the AstrolabeMapMonitor library.
Astrolabe.WorldMapVisible = false;



--------------------------------------------------------------------------------------------------------------
-- Local Pointers for often used API functions
--------------------------------------------------------------------------------------------------------------

local twoPi = math.pi * 2;
local atan2 = math.atan2;
local sin = math.sin;
local cos = math.cos;
local abs = math.abs;
local sqrt = math.sqrt;
local min = math.min
local max = math.max
local floor = math.floor


--------------------------------------------------------------------------------------------------------------
-- Internal Utility Functions
--------------------------------------------------------------------------------------------------------------

local function assert(level,condition,message)
	if not condition then
		error(message,level)
	end
end

local function argcheck(value, num, ...)
	assert(1, type(num) == "number", "Bad argument #2 to 'argcheck' (number expected, got " .. type(num) .. ")")

	for i=1,select("#", ...) do
		if type(value) == select(i, ...) then return end
	end

	local types = strjoin(", ", ...)
	local name = string.match(debugstack(2,2,0), ": in function [`<](.-)['>]")
	error(string.format("Bad argument #%d to 'Astrolabe.%s' (%s expected, got %s)", num, name, types, type(value)), 3)
end

local mapFiles = {
	[13] = "Kalimdor", [14] = "Azeroth", [466] = "Expansion01", [485] = "Northrend", [903] = "Felyard",
	[181] = "Aszhara", [362] = "ThunderBluff", [381] = "Darnassis", [4] = "Durotar",
	[281] = "Winterspring", [81] = "StonetalonMountains", [201] = "UngoroCrater", [241] = "Moonglade",
	[9] = "Mulgore", [321] = "Ogrimmar", [182] = "Felwood", [476] = "BloodmystIsle",
	[464] = "AzuremystIsle", [937] = "wailingcavernsentrance", [101] = "Desolace", [141] = "Dustwallow",
	[261] = "Silithus", [11] = "Barrens", [161] = "Tanaris", [41] = "Teldrassil", [42] = "Darkshore",
	[61] = "ThousandNeedles", [121] = "Feralas", [869] = "ClassicMountHyjal", [471] = "TheExodar", [43] = "Ashenvale",
	[15] = "Alterac", [17] = "Badlands", [40] = "Wetlands", [38] = "SwampOfSorrows", [26] = "Hinterlands",
	[23] = "EasternPlaguelands", [19] = "BlastedLands", [955] = "GilneasCity", [27] = "DunMorogh",
	[22] = "WesternPlaguelands", [39] = "Westfall", [36] = "Redridge", [462] = "EversongWoods",
	[35] = "LochModan", [480] = "SilvermoonCity", [936] = "scarletmonasteryentrance", [16] = "Arathi",
	[953] = "Norderon", [499] = "Sunwell", [32] = "DeadwindPass", [382] = "Undercity", [24] = "Hilsbrad",
	[463] = "Ghostlands", [29] = "BurningSteppes", [21] = "Silverpine", [341] = "Ironforge",
	[34] = "Duskwood", [37] = "Stranglethorn", [20] = "Tirisfal", [28] = "SearingGorge",
	[933] = "blackrockmountain1", [934] = "blackrockmountain2", [935] = "blackrockmountain3",
	[301] = "Stormwind", [30] = "Elwynn", [465] = "Hellfire", [467] = "Zangarmarsh",
	[473] = "ShadowmoonValley", [475] = "BladesEdgeMountains", [477] = "Nagrand", [478] = "TerokkarForest",
	[479] = "Netherstorm", [481] = "ShattrathCity", [486] = "BoreanTundra", [488] = "Dragonblight",
	[490] = "GrizzlyHills", [491] = "HowlingFjord", [492] = "IcecrownGlacier", [493] = "SholazarBasin",
	[495] = "TheStormPeaks", [496] = "ZulDrak", [501] = "LakeWintergrasp", [504] = "Dalaran",
	[510] = "CrystalsongForest", [541] = "HrothgarsLanding",
	[951] = "FelyardDlanHodira", [952] = "FelyardPokoiGrolana", [920] = "FelyardLesVelikanov",
	[947] = "FelyardOgnenniHolm", [948] = "FelyardOskvernenniKrai", [950] = "FelyardAlh",
	[958] = "FelyardLunar", [949] = "FelyardTronheim", [922] = "FelyardHaustlund",
	[923] = "FelyardChashaProklyatih", [921] = "FelyardYarnvid", [897] = "LostIsland",
	[899] = "RisingDepths", [907] = "MangroveIsland", [971] = "TelAbim", [945] = "TolGarod",
	[963] = "Andrakkis", [908] = "GilneasSilverpineForest", [980] = "GilneasMain",
	[906] = "VIP", [918] = "PRIME",
}

local continentIDs = {13, 14, 466, 485, 903, 965, 966, 967, 968, 969, 970, 919, 961, 978, [23] = 998}
local sharedMaps = {[974] = 907, [972] = 971, [914] = 971, [979] = 953, [994] = 945}
local singleZoneMaps = {[965] = 897, [966] = 899, [967] = 907, [968] = 971, [969] = 945, [970] = 963, [998] = 996}
local numberedTokens = {[869] = true, [933] = true, [934] = true, [935] = true, [936] = true, [937] = true, [953] = true, [955] = true, [980] = true}
local byID, byKey, byZone = {}, {}, {}
local function registerMap(info, c, z)
	if not info or not info.mapID or not info.name or info.name == "" then return end
	local id = info.mapID
	if byID[id] then return byID[id] end
	local file = mapFiles[id] or ("map" .. id)
	local record = {id = id, file = file, name = info.name, parent = info.parentMapID, kind = info.mapType, c = c, z = z}
	byID[id], byKey[file], byKey["map" .. id] = record, record, record
	byZone[c] = byZone[c] or {}
	byZone[c][z] = record
	byKey["MAP_" .. id] = record
	if not gathering or c > 0 then
		local names = Astrolabe.ZoneNames[c] or {}
		local files = Astrolabe.ContinentList[c] or {}
		Astrolabe.ZoneNames[c], Astrolabe.ContinentList[c] = names, files
		names[z] = info.name
		if z > 0 then names[info.name] = z end
		if gathering then
			if z > 0 then files[z] = (numberedTokens[id] or not mapFiles[id]) and ("MAP_" .. id) or file end
		else
			files[z] = file
		end
	end
	return record
end

local function buildCatalog()
	Astrolabe.ContinentList, Astrolabe.ZoneNames = {}, {}
	local ids = {GetAreaMaps()}
	if type(ids[1]) == "table" then ids = ids[1] end
	local areas, continents = {}, {}
	for _, id in ipairs(ids) do
		local info = C_Map.GetMapInfo(id)
		if info and info.name then
			areas[id] = info
			if info.mapType == 2 then continents[info.name] = id end
		end
	end
	if gathering then
		for c, parent in pairs(continentIDs) do
			local info = areas[parent] or C_Map.GetMapInfo(parent)
			if registerMap(info, c, 0) then
				local function addZone(zone)
					if not zone then return end
					local id = zone.mapID
					if not id or byID[id] or sharedMaps[id] or (c == 2 and (id == 955 or id == 953)) then return end
					local _, _, _, x1, x2, y1, y2 = GetAreaMapInfo(id)
					local fallback = WorldMapSize[c] and WorldMapSize[c].zoneData
					if (x1 and x2 and y1 and y2 and x1 ~= x2 and y1 ~= y2) or (fallback and fallback[mapFiles[id]]) then
						registerMap(zone, c, #Astrolabe.ContinentList[c] + 1)
					end
				end
				for _, zone in ipairs(C_Map.GetMapChildrenInfo(parent, 3, true) or {}) do
					if zone.mapID ~= 980 then addZone(zone) end
				end
				if parent == 14 then
					local gilneas = areas[980] or C_Map.GetMapInfo(980)
					if gilneas and gilneas.parentMapID == parent and gilneas.mapType == 3 then addZone(gilneas) end
				end
			end
		end
	else
		for c, name in ipairs({GetMapContinents()}) do
			local id = continents[name] or (c <= 5 and continentIDs[c])
			if id then
				registerMap(areas[id] or C_Map.GetMapInfo(id), c, 0)
				local children = C_Map.GetMapChildrenInfo(id) or {}
				if id == 14 then
					local replacements = {[955] = 980, [953] = 979}
					local list = {}
					for i, child in ipairs(children) do
						local key = replacements[child.mapID]
						local variant = key and (areas[key] or C_Map.GetMapInfo(key))
						if variant and variant.parentMapID == id and variant.mapType == 3 then child = variant end
						list[i] = child
					end
					children = list
				end
				local zones = {GetMapZones(c)}
				for z, label in ipairs(zones) do
					local child = children[z]
					if not child or child.name ~= label or byID[child.mapID] then
						child = nil
						for _, candidate in ipairs(children) do
							if candidate.name == label and not byID[candidate.mapID] then child = candidate break end
						end
					end
					if child then registerMap(child, c, z) end
				end
				for i, child in ipairs(children) do
					if not byID[child.mapID] then registerMap(child, c, #zones + i) end
				end
			end
		end
		local islands = {{897}, {899}, {907}, {971}, {945}, {963}, {918, 906}, {908}}
		for index, maps in ipairs(islands) do
			local c = 5 + index
			for z, id in ipairs(maps) do
				if not byZone[c] or not byZone[c][z] then registerMap(areas[id], c, z) end
			end
		end
	end
	for id, info in pairs(areas) do
		if not byID[id] and info.mapType and info.mapType >= 2 then registerMap(info, 0, id) end
	end
	Astrolabe.Maps = byID
end

function Astrolabe:GetMap(c, z)
	return byZone[c] and byZone[c][z or 0]
end

function Astrolabe:GetMapByID(id)
	if type(id) ~= "number" or id <= 0 or id ~= floor(id) then return end
	if not byID[id] then
		local info = C_Map.GetMapInfo(id)
		if info and info.mapType and info.mapType >= 2 then registerMap(info, 0, id) end
	end
	return byID[id]
end

function Astrolabe:GetMapByFile(file)
	return byKey[file]
end

local function geometry(map)
	if not map then return end
	if map.bounds then return map.bounds end
	local terrain, _, _, left, right, top, bottom = GetAreaMapInfo(map.id)
	if terrain and terrain >= 0 and left and right and top and bottom and left ~= right and top ~= bottom then
		map.bounds = {terrain = terrain, width = abs(left - right), height = abs(top - bottom), x = -max(left, right), y = -max(top, bottom)}
	else
		local continent = WorldMapSize[map.c]
		local fallback = continent and continent.zoneData and continent.zoneData[map.file]
		if fallback and fallback.width > 0 and fallback.height > 0 then
			map.bounds = {terrain = map.file, width = fallback.width, height = fallback.height, x = 0, y = 0}
		end
	end
	return map.bounds
end

local function sameBounds(a, b)
	if not a or not b then return false end
	return abs(a.x - b.x) < 0.01 and abs(a.y - b.y) < 0.01
		and abs(a.width - b.width) < 0.01 and abs(a.height - b.height) < 0.01
end

function Astrolabe:MapToZone(id)
	local map = self:GetMapByID(id)
	if not map then return end
	local alias = sharedMaps[id] or singleZoneMaps[id]
	if alias then
		local zone = self:GetMapByID(alias)
		local a, b = geometry(map), geometry(zone)
		if sameBounds(a, b) and (a.terrain == b.terrain or (gathering and id == 979)) then map = zone end
	end
	if not gathering or (map.c > 0 and map.z > 0) then return map.c, map.z end
end

function Astrolabe:GetMapSize(id)
	local size = geometry(self:GetMapByID(id))
	if size then return size.width, size.height end
end

function Astrolabe:ComputeDistance(c1, z1, x1, y1, c2, z2, x2, y2)
	if not x1 or not y1 or not x2 or not y2 then return end
	local a, b = geometry(self:GetMap(c1, z1)), geometry(self:GetMap(c2, z2))
	if not a or not b or a.terrain ~= b.terrain then return end
	local dx, dy
	if a == b then
		dx, dy = (x2 - x1) * a.width, (y2 - y1) * a.height
	else
		dx, dy = b.x - a.x + x2 * b.width - x1 * a.width, b.y - a.y + y2 * b.height - y1 * a.height
	end
	return sqrt(dx * dx + dy * dy), dx, dy
end

function Astrolabe:TranslateWorldMapPosition(c1, z1, x, y, c2, z2)
	local source, target = self:GetMap(c1, z1), self:GetMap(c2, z2)
	if not source or not target or not x or not y then return end
	if source == target then return x, y end
	local a, b = geometry(source), geometry(target)
	if not a or not b or a.terrain ~= b.terrain then return end
	return (a.x + x * a.width - b.x) / b.width, (a.y + y * a.height - b.y) / b.height
end

function Astrolabe:GetUnitPosition(unit)
	local id = C_Map.GetBestMapForUnit(unit)
	local map = self:GetMapByID(id)
	if not map then return end
	local pos = C_Map.GetPlayerMapPosition(id, unit)
	if not pos then return end
	local x, y
	if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
	if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
		if gathering then
			local c, z = self:MapToZone(id)
			if c and z and x > 0 and y > 0 then return c, z, x, y end
			return
		end
		return map.c, map.z, x, y
	end
end

function Astrolabe:GetCurrentPlayerPosition()
	return self:GetUnitPosition("player")
end

local tableCache = {};
tableCache["__mode"] = "v";
setmetatable(tableCache, tableCache);

local function GetWorkingTable( icon )
	if ( tableCache[icon] ) then
		return tableCache[icon];
	else
		local T = {};
		tableCache[icon] = T;
		return T;
	end
end


--------------------------------------------------------------------------------------------------------------
-- Minimap Icon Placement
--------------------------------------------------------------------------------------------------------------

--*****************************************************************************
-- local variables specifically for use in this section
--*****************************************************************************
local minimapRotationEnabled = false;
local minimapShape = false;

local minimapRotationOffset = 0


local function placeIconOnMinimap( minimap, minimapZoom, mapWidth, mapHeight, icon, dist, xDist, yDist )
	local mapDiameter;
	minimapZoom = min(5, max(0, minimapZoom))
	if ( Astrolabe.minimapOutside ) then
		mapDiameter = MinimapSize.outdoor[minimapZoom];
	else
		mapDiameter = MinimapSize.indoor[minimapZoom];
	end
	local mapRadius = mapDiameter / 2;
	local xScale = mapDiameter / mapWidth;
	local yScale = mapDiameter / mapHeight;
	local iconDiameter = max((icon:GetWidth() / 2 + 3) * xScale, (icon:GetHeight() / 2 + 3) * yScale)
	local iconOnEdge = nil;
	local isRound = true;

	if ( minimapRotationEnabled ) then
		local sinTheta = sin(minimapRotationOffset)
		local cosTheta = cos(minimapRotationOffset)
		--[[
		Math Note
		The math that is acutally going on in the next 3 lines is:
			local dx, dy = xDist, -yDist
			xDist = (dx * cosTheta) + (dy * sinTheta)
			yDist = -((-dx * sinTheta) + (dy * cosTheta))

		This is because the origin for map coordinates is the top left corner
		of the map, not the bottom left, and so we have to reverse the vertical
		distance when doing the our rotation, and then reverse the result vertical
		distance because this rotation formula gives us a result with the origin based
		in the bottom left corner (of the (+, +) quadrant).
		The actual code is a simplification of the above.
		]]
		local dx, dy = xDist, yDist
		xDist = (dx * cosTheta) - (dy * sinTheta)
		yDist = (dx * sinTheta) + (dy * cosTheta)
	end

	if ( minimapShape and not (xDist == 0 or yDist == 0) ) then
		isRound = (xDist < 0) and 1 or 3;
		if ( yDist < 0 ) then
			isRound = minimapShape[isRound];
		else
			isRound = minimapShape[isRound + 1];
		end
	end

	-- for non-circular portions of the Minimap edge
	if not ( isRound ) then
		dist = max(abs(xDist), abs(yDist))
	end

	if dist > 0 and dist + iconDiameter > mapRadius then
		-- position along the outside of the Minimap
		iconOnEdge = true;
		local factor = max(0, mapRadius - iconDiameter) / dist
		xDist = xDist * factor;
		yDist = yDist * factor;
	end

	if ( Astrolabe.IconsOnEdge[icon] ~= iconOnEdge ) then
		Astrolabe.IconsOnEdge[icon] = iconOnEdge;
		Astrolabe.IconsOnEdgeChanged = true;
	end

	local px, py = xDist / xScale, -yDist / yScale
	local anchor, parent, relative, oldX, oldY = icon:GetPoint(1)
	if anchor ~= "CENTER" or parent ~= minimap or relative ~= "CENTER" or not oldX or not oldY
		or abs(oldX - px) > 0.001 or abs(oldY - py) > 0.001 then
		icon:ClearAllPoints()
		icon:SetPoint("CENTER", minimap, "CENTER", px, py)
	end
end

local function updateIcon(self, icon, data, c, z, x, y)
	local dist, dx, dy = self:ComputeDistance(c, z, x, y, data.continent, data.zone, data.xPos, data.yPos)
	data.dist, data.xDist, data.yDist = dist, dx, dy
	if not dist or icon.disabled or (not gathering and IsInInstance()) then
		if self.IconsOnEdge[icon] then self.IconsOnEdgeChanged = true end
		self.IconsOnEdge[icon] = nil
		icon:Hide()
		return
	end
	local minimap = icon:GetParent()
	if not minimap or not minimap.GetZoom then minimap = Minimap end
	local width, height = minimap:GetWidth(), minimap:GetHeight()
	if width <= 0 or height <= 0 then icon:Hide() return end
	placeIconOnMinimap(minimap, minimap:GetZoom(), width, height, icon, dist, dx, dy)
	icon:Show()
end

local function prepareMinimap(self)
	minimapRotationEnabled = GetCVar("rotateMinimap") == "1"
	minimapRotationOffset = GetPlayerFacing() or 0
	minimapShape = GetMinimapShape and ValidMinimapShapes[GetMinimapShape()]
	if IsIndoors then
		self.minimapOutside = not IsIndoors()
	else
		self.minimapOutside = Minimap:GetZoom() == tonumber(GetCVar("minimapZoom"))
	end
end

function Astrolabe:PlaceIconOnMinimap(icon, continent, zone, xPos, yPos)
	if not icon then return -1 end
	if not self:GetMap(continent, zone) or type(xPos) ~= "number" or type(yPos) ~= "number" then
		self:RemoveIconFromMinimap(icon)
		return -1
	end
	if not self.MinimapIcons[icon] then self.MinimapIconCount = self.MinimapIconCount + 1 end
	local data = GetWorkingTable(icon)
	self.MinimapIcons[icon] = data
	data.continent, data.zone, data.xPos, data.yPos = continent, zone, xPos, yPos
	prepareMinimap(self)
	local now = GetTime()
	local last = self.LastPlayerPosition
	if not gathering or self.positionTime ~= now then
		last[1], last[2], last[3], last[4] = self:GetCurrentPlayerPosition()
		self.positionTime = now
	end
	updateIcon(self, icon, data, last[1], last[2], last[3], last[4])
	if gathering and not data.dist then
		self:RemoveIconFromMinimap(icon)
		return -1
	end
	self.processingFrame:Show()
	return data.dist and 0 or -1
end

function Astrolabe:RemoveIconFromMinimap(icon)
	if not self.MinimapIcons[icon] then return 1 end
	self.MinimapIcons[icon], self.IconsOnEdge[icon] = nil, nil
	icon:Hide()
	self.MinimapIconCount = self.MinimapIconCount - 1
	if self.MinimapIconCount <= 0 then
		self.MinimapIconCount = 0
		self.processingFrame:Hide()
	end
	return 0
end

function Astrolabe:RemoveAllMinimapIcons()
	for icon in pairs(self.MinimapIcons) do self:RemoveIconFromMinimap(icon) end
end

function Astrolabe:CalculateMinimapIconPositions()
	if self.MinimapIconCount == 0 then return 0 end
	local c, z, x, y = self:GetCurrentPlayerPosition()
	local last = self.LastPlayerPosition
	last[1], last[2], last[3], last[4] = c, z, x, y
	prepareMinimap(self)
	for icon, data in pairs(self.MinimapIcons) do
		updateIcon(self, icon, data, c, z, x, y)
	end
	return 0
end

Astrolabe.UpdateMinimapIconPositions = Astrolabe.CalculateMinimapIconPositions

function Astrolabe:GetDistanceToIcon( icon )
	local data = self.MinimapIcons[icon];
	if ( data ) then
		return data.dist, data.xDist, data.yDist;
	end
end

function Astrolabe:IsIconOnEdge( icon )
	return self.IconsOnEdge[icon];
end

function Astrolabe:GetDirectionToIcon( icon )
	local data = self.MinimapIcons[icon];
	if data and data.xDist and data.yDist then
		local dir = atan2(data.xDist, -(data.yDist))
		if ( dir > 0 ) then
			return twoPi - dir;
		else
			return -dir;
		end
	end
end

function Astrolabe:Register_OnEdgeChanged_Callback( func, ident )
	-- check argument types
	argcheck(func, 2, "function");

	self.IconsOnEdge_GroupChangeCallbacks[func] = ident;
end

--*****************************************************************************
-- INTERNAL USE ONLY PLEASE!!!
-- Calling this function at the wrong time can cause errors
--*****************************************************************************
function Astrolabe:PlaceIconOnWorldMap(frame, icon, c, z, x, y)
	local map = self:GetMap(c, z)
	local id = WorldMapFrame and WorldMapFrame:GetMapID()
	if not map or not id or not frame or not x or not y then icon:Hide() return end
	local current = self:GetMapByID(id)
	local source, display = geometry(map), geometry(current)
	local same = source and display and source.terrain == display.terrain and sameBounds(source, display)
	if map.id ~= id and not same then
		local parent = map
		for i = 1, 5 do
			if not parent or parent.parent == id then break end
			parent = byID[parent.parent]
		end
		local isParent = parent and parent.parent == id
		if not isParent and not (current and current.z == 0 and current.c == c) then icon:Hide() return end
		local left, right, top, bottom
		if isParent then left, right, top, bottom = C_Map.GetMapRectOnMap(map.id, id) end
		if left and right and top and bottom and left ~= right and top ~= bottom then
			x, y = left + x * (right - left), top + y * (bottom - top)
		else
			local target = byID[id]
			if not target then icon:Hide() return end
			x, y = self:TranslateWorldMapPosition(c, z, x, y, target.c, target.z)
		end
	end
	if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then icon:Hide() return end
	local width, height, scale = frame:GetWidth(), frame:GetHeight(), frame:GetEffectiveScale()
	if width <= 0 or height <= 0 or scale <= 0 then icon:Hide() return end
	if not gathering then
		local size = 12 * UIParent:GetEffectiveScale() / scale
		icon:SetSize(size, size)
	end
	icon:ClearAllPoints()
	icon:SetPoint("CENTER", frame, "TOPLEFT", width * x, -height * y)
	icon:Show()
	return x, y
end

function Astrolabe:OnEvent(frame, event)
	self.positionTime = nil
	if event == "PLAYER_LEAVING_WORLD" then
		frame:Hide()
		if gathering then self:RemoveAllMinimapIcons() end
	elseif self.MinimapIconCount > 0 then
		frame:Show()
		self:CalculateMinimapIconPositions()
	end
end

function Astrolabe:OnUpdate(frame, elapsed)
	frame.elapsed = (frame.elapsed or 0) + elapsed
	if frame.elapsed < (self.MinimapUpdateTime or 0.1) / max(self.MinimapUpdateMultiplier, 0.01) then return end
	frame.elapsed = 0
	self:CalculateMinimapIconPositions()
	if self.IconsOnEdgeChanged then
		self.IconsOnEdgeChanged = false
		for func in pairs(self.IconsOnEdge_GroupChangeCallbacks) do pcall(func) end
	end
end

function Astrolabe:AllWorldMapsHidden()
	self:CalculateMinimapIconPositions()
end

local function activate(instance, previous)
	local frame = previous and previous.processingFrame or CreateFrame("Frame", nil, UIParent)
	if previous then
		if previous.DumpNewIconsCache then previous:DumpNewIconsCache() end
		instance.MinimapIcons = previous.MinimapIcons
		instance.IconsOnEdge = previous.IconsOnEdge
		instance.MinimapIconCount = 0
		for _ in pairs(instance.MinimapIcons) do instance.MinimapIconCount = instance.MinimapIconCount + 1 end
		instance.MinimapUpdateTime = previous.MinimapUpdateTime
		instance.MinimapUpdateMultiplier = previous.MinimapUpdateMultiplier or 1
		instance.IconsOnEdge_GroupChangeCallbacks = previous.IconsOnEdge_GroupChangeCallbacks
	end
	instance.processingFrame = frame
	frame:Hide()
	frame:SetParent(gathering and Minimap or UIParent)
	frame:UnregisterAllEvents()
	frame:RegisterEvent("MINIMAP_UPDATE_ZOOM")
	frame:RegisterEvent("PLAYER_LEAVING_WORLD")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	frame:SetScript("OnEvent", function(f, event) Astrolabe:OnEvent(f, event) end)
	frame:SetScript("OnUpdate", function(f, elapsed) Astrolabe:OnUpdate(f, elapsed) end)
	frame:SetScript("OnShow", gathering and function() Astrolabe:CalculateMinimapIconPositions() end or nil)
	frame:SetScript("OnHide", nil)
end



--------------------------------------------------------------------------------------------------------------
-- Data
--------------------------------------------------------------------------------------------------------------

-- diameter of the Minimap in game yards at
-- the various possible zoom levels
MinimapSize = {
	indoor = {
		[0] = 300, -- scale
		[1] = 240, -- 1.25
		[2] = 180, -- 5/3
		[3] = 120, -- 2.5
		[4] = 80,  -- 3.75
		[5] = 50,  -- 6
	},
	outdoor = {
		[0] = 466 + 2/3, -- scale
		[1] = 400,       -- 7/6
		[2] = 333 + 1/3, -- 1.4
		[3] = 266 + 2/6, -- 1.75
		[4] = 200,       -- 7/3
		[5] = 133 + 1/3, -- 3.5
	},
}

ValidMinimapShapes = {
	-- { upper-left, lower-left, upper-right, lower-right }
	["SQUARE"]                = { false, false, false, false },
	["CORNER-TOPLEFT"]        = { true,  false, false, false },
	["CORNER-TOPRIGHT"]       = { false, false, true,  false },
	["CORNER-BOTTOMLEFT"]     = { false, true,  false, false },
	["CORNER-BOTTOMRIGHT"]    = { false, false, false, true },
	["SIDE-LEFT"]             = { true,  true,  false, false },
	["SIDE-RIGHT"]            = { false, false, true,  true },
	["SIDE-TOP"]              = { true,  false, true,  false },
	["SIDE-BOTTOM"]           = { false, true,  false, true },
	["TRICORNER-TOPLEFT"]     = { true,  true,  true,  false },
	["TRICORNER-TOPRIGHT"]    = { true,  false, true,  true },
	["TRICORNER-BOTTOMLEFT"]  = { true,  true,  false, true },
	["TRICORNER-BOTTOMRIGHT"] = { false, true,  true,  true },
}

-- distances across and offsets of the world maps
-- in game yards
WorldMapSize = {
	-- World Map of Azeroth
	[0] = {
		parentContinent = 0,
		height = 31809.64857610083,
		width = 47714.278579261,
	},
	-- Kalimdor
	{ -- [1]
		parentContinent = 0,
		height = 24533.025279205,
		width = 36800.210572494,
		xOffset = -8590.40725049343,
		yOffset = 5628.692856102324,
		zoneData = {
			Ashenvale = {
				height = 3843.722331667447,
				width = 5766.728885829694,
				xOffset = 15366.76675592628,
				yOffset = 8126.925930315996,
			},
			Aszhara = {
				height = 3381.22554790382,
				width = 5070.886912363937,
				xOffset = 20343.90431905976,
				yOffset = 7458.18074892042,
			},
			AzuremystIsle = {
				height = 2714.563862990522,
				width = 4070.87719998905,
				xOffset = 9966.708003150136,
				yOffset = 5460.278492344226,
			},
			Barrens = {
				height = 6756.201888541853,
				width = 10133.44231353798,
				xOffset = 14443.84040901447,
				yOffset = 11187.32063797497,
			},
			BloodmystIsle = {
				height = 2174.984213312164,
				width = 3262.535628257626,
				xOffset = 9541.702868577344,
				yOffset = 3424.87645454774,
			},
			ClassicMountHyjal = {
				height = 1666.6665,
				width = 2499.9998,
				xOffset = 18591.5996,
				yOffset = 6654.0674,
			},
			Darkshore = {
				height = 4366.635262519317,
				width = 6550.07142937905,
				xOffset = 14125.0864431955,
				yOffset = 4466.535577798089,
			},
			Darnassis = {
				height = 705.7244742259542,
				width = 1058.344272032854,
				xOffset = 14128.39058434346,
				yOffset = 2561.565704787642,
			},
			Desolace = {
				height = 2997.895112390325,
				width = 4495.882561567951,
				xOffset = 12833.40568925697,
				yOffset = 12347.7291386989,
			},
			Durotar = {
				height = 3524.975103516492,
				width = 5287.556393263762,
				xOffset = 19029.30641831177,
				yOffset = 10991.48866520544,
			},
			Dustwallow = {
				height = 3499.975024621409,
				width = 5250.057340719384,
				xOffset = 18041.79555525144,
				yOffset = 14833.12785083746,
			},
			Felwood = {
				height = 3833.30578953572,
				width = 5750.062500603067,
				xOffset = 15425.10050841866,
				yOffset = 5666.52696052216,
			},
			Feralas = {
				height = 4633.300220031075,
				width = 6950.07476479001,
				xOffset = 11625.05968863682,
				yOffset = 15166.45859885191,
			},
			Moonglade = {
				height = 1539.572004392277,
				width = 2308.359613919473,
				xOffset = 18448.04941280923,
				yOffset = 4308.203668830446,
			},
			Mulgore = {
				height = 3424.975591847491,
				width = 5137.555664509726,
				xOffset = 15018.84638430639,
				yOffset = 13072.72374939454,
			},
			Ogrimmar = {
				height = 935.4097495193695,
				width = 1402.619172463506,
				xOffset = 20747.42615230776,
				yOffset = 10525.94819392488,
			},
			Silithus = {
				height = 2322.900917404436,
				width = 3483.371660836989,
				xOffset = 14529.25779832084,
				yOffset = 18758.10034739171,
			},
			StonetalonMountains = {
				height = 3256.22685709556,
				width = 4883.386126224323,
				xOffset = 13820.91659894445,
				yOffset = 9883.163451643639,
			},
			Tanaris = {
				height = 4599.967247105565,
				width = 6900.075410478199,
				xOffset = 17285.53717337067,
				yOffset = 18674.76738951156,
			},
			Teldrassil = {
				height = 3393.725685278266,
				width = 5091.720159017256,
				xOffset = 13252.16118637725,
				yOffset = 968.6435100517717,
			},
			TheExodar = {
				height = 704.6827795715492,
				width = 1056.782908333002,
				xOffset = 10533.08067788734,
				yOffset = 6276.205943683332,
			},
			ThousandNeedles = {
				height = 2933.311990587089,
				width = 4400.046926738385,
				xOffset = 17500.12330544135,
				yOffset = 16766.44742072096,
			},
			ThunderBluff = {
				height = 695.8286363220358,
				width = 1043.761162566134,
				xOffset = 16550.11296988024,
				yOffset = 13649.80296445508,
			},
			UngoroCrater = {
				height = 2466.648940830691,
				width = 3700.039952384531,
				xOffset = 16533.4461782123,
				yOffset = 18766.43318304924,
			},
			wailingcavernsentrance = {
				height = 381.057,
				width = 567.7701,
				xOffset = 18971.9296,
				yOffset = 13293.2144,
			},
			Winterspring = {
				height = 4733.299352687333,
				width = 7100.076688034489,
				xOffset = 17383.45536235255,
				yOffset = 4266.537029274375,
			},
		},
	},
	-- Eastern Kingdoms
	{ -- [2]
		parentContinent = 0,
		height = 27149.795290881,
		width = 40741.175327834,
		xOffset = 18542.31220836664,
		yOffset = 3585.574573158966,
		zoneData = {
			Alterac = {
				height = 1866.674220583334,
				width = 2799.999464405289,
				xOffset = 17388.63468066122,
				yOffset = 9676.382149825957,
			},
			Arathi = {
				height = 2400.009317069356,
				width = 3599.999517304195,
				xOffset = 19038.63447926361,
				yOffset = 11309.72195295708,
			},
			Badlands = {
				height = 1658.340337615859,
				width = 2487.500569928747,
				xOffset = 20251.13345045087,
				yOffset = 17065.99453090572,
			},
			blackrockmountain1 = {
				height = 475,
				width = 712.5,
				xOffset = 18933.2207,
				yOffset = 18501.3438,
			},
			blackrockmountain2 = {
				height = 170,
				width = 255,
				xOffset = 19316.9707,
				yOffset = 18656.3438,
			},
			blackrockmountain3 = {
				height = 506.6826,
				width = 760.024,
				xOffset = 18799.4567,
				yOffset = 18263.0025,
			},
			BlastedLands = {
				height = 2233.342487048268,
				width = 3349.999380719363,
				xOffset = 19413.63423284709,
				yOffset = 21743.09620559562,
			},
			BurningSteppes = {
				height = 1952.091015081907,
				width = 2929.167049647848,
				xOffset = 18438.63415866318,
				yOffset = 18207.66550773985,
			},
			DeadwindPass = {
				height = 1666.673717206878,
				width = 2499.999255461505,
				xOffset = 19005.30099399293,
				yOffset = 21043.09319963172,
			},
			DunMorogh = {
				height = 3283.346244075043,
				width = 4925.000979131685,
				xOffset = 16369.88372014602,
				yOffset = 15053.48652833869,
			},
			Duskwood = {
				height = 1800.007435102674,
				width = 2699.999451812027,
				xOffset = 17338.63474984946,
				yOffset = 20893.09262994406,
			},
			EasternPlaguelands = {
				height = 2687.510259086504,
				width = 4031.248684963022,
				xOffset = 20459.46800337001,
				yOffset = 7472.207074316265,
			},
			Elwynn = {
				height = 2314.592478810788,
				width = 3470.832795915813,
				xOffset = 16636.55146195304,
				yOffset = 19116.00248086271,
			},
			EversongWoods = {
				height = 3283.346090242183,
				width = 4925.00271131707,
				xOffset = 20259.46550654072,
				yOffset = 2534.687768168357,
			},
			Ghostlands = {
				height = 2200.008615840919,
				width = 3300.001914001321,
				xOffset = 21055.29898547313,
				yOffset = 5309.698628620597,
			},
			GilneasCity = {
				height = 1173.26,
				width = 1759.8899,
				xOffset = 15878.7808,
				yOffset = 11922.9638,
			},
			Hilsbrad = {
				height = 2133.341648261057,
				width = 3199.998998314975,
				xOffset = 17105.30161317513,
				yOffset = 10776.38647689923,
			},
			Hinterlands = {
				height = 2566.6767425107,
				width = 3849.999302583992,
				xOffset = 19746.96759079755,
				yOffset = 9709.715638073398,
			},
			Ironforge = {
				height = 527.6066263822604,
				width = 790.625237342102,
				xOffset = 18885.55918004965,
				yOffset = 15745.64757909506,
			},
			LochModan = {
				height = 1839.589436540107,
				width = 2758.333078630792,
				xOffset = 20165.71744013867,
				yOffset = 15663.90644131906,
			},
			Norderon = {
				height = 3551.7778,
				width = 5333,
				xOffset = 16038.7707,
				yOffset = 4958.066,
			},
			Redridge = {
				height = 1447.921846941264,
				width = 2170.833008876805,
				xOffset = 19742.80073199006,
				yOffset = 19751.42200372843,
			},
			scarletmonasteryentrance = {
				height = 136.6602,
				width = 204.9902,
				xOffset = 18831.9756,
				yOffset = 8227.5137,
			},
			SearingGorge = {
				height = 1487.505327445583,
				width = 2231.249676776115,
				xOffset = 18494.88412729142,
				yOffset = 17276.41249042905,
			},
			SilvermoonCity = {
				height = 806.7736903384404,
				width = 1211.459296502504,
				xOffset = 22172.71642224908,
				yOffset = 3422.648306718702,
			},
			Silverpine = {
				height = 2800.0110500699,
				width = 4199.999060067367,
				xOffset = 14721.96859379216,
				yOffset = 9509.714862642681,
			},
			Stormwind = {
				height = 1158.337650999629,
				width = 1737.500553362899,
				xOffset = 16449.05109973784,
				yOffset = 19172.25293704512,
			},
			Stranglethorn = {
				height = 4254.183097414531,
				width = 6381.247773741421,
				xOffset = 15951.13530113703,
				yOffset = 22345.18245588815,
			},
			Sunwell = {
				height = 2218.75784157939,
				width = 3327.080984022923,
				xOffset = 21074.05125342849,
				yOffset = 7.594755912743345,
			},
			SwampOfSorrows = {
				height = 1529.173582734637,
				width = 2293.750686253685,
				xOffset = 20394.88344424886,
				yOffset = 20797.25895394673,
			},
			Tirisfal = {
				height = 3012.512329627232,
				width = 4518.747902731258,
				xOffset = 15138.6360714653,
				yOffset = 7338.872677268415,
			},
			Undercity = {
				height = 640.1066040851099,
				width = 959.3745478926886,
				xOffset = 17298.77542115219,
				yOffset = 9298.435370484816,
			},
			WesternPlaguelands = {
				height = 2866.677851772014,
				width = 4299.999720893135,
				xOffset = 17755.30124459509,
				yOffset = 7809.708293788776,
			},
			Westfall = {
				height = 2333.342511708478,
				width = 3499.999662793482,
				xOffset = 15155.30169114852,
				yOffset = 20576.42535247717,
			},
			Wetlands = {
				height = 2756.260945423485,
				width = 4135.416085415621,
				xOffset = 18561.55114967782,
				yOffset = 13324.31325114659,
			},
		},
	},
	-- Outland
	{ -- [3]
		parentContinent = 3,
		height = 11642.355227091,
		width = 17463.987300595,
		zoneData = {
			BladesEdgeMountains = {
				height = 3616.553525584605,
				width = 5424.971374542539,
				xOffset = 4150.184588602209,
				yOffset = 1412.982196881336,
			},
			Hellfire = {
				height = 3443.64230460125,
				width = 5164.556244744065,
				xOffset = 7456.417231266903,
				yOffset = 4339.973859432732,
			},
			Nagrand = {
				height = 3683.218433421437,
				width = 5524.971116484553,
				xOffset = 2700.192056890117,
				yOffset = 5779.512082963144,
			},
			Netherstorm = {
				height = 3716.550667470386,
				width = 5574.970542741407,
				xOffset = 7512.666973902843,
				yOffset = 365.0979868806522,
			},
			ShadowmoonValley = {
				height = 3666.551832578994,
				width = 5499.971055470069,
				xOffset = 8770.993482940312,
				yOffset = 7769.033432511459,
			},
			ShattrathCity = {
				height = 870.8062268244973,
				width = 1306.243111124071,
				xOffset = 6860.744657085816,
				yOffset = 7295.086006462451,
			},
			TerokkarForest = {
				height = 3599.887549731843,
				width = 5399.971897226099,
				xOffset = 5912.67529110344,
				yOffset = 6821.146327166267,
			},
			Zangarmarsh = {
				height = 3351.978661481413,
				width = 5027.057239215307,
				xOffset = 3521.020775148071,
				yOffset = 3885.821395736634,
			},
		},
	},
	-- Northrend
	{ -- [4]
		parentContinent = 0,
		height = 11834.3119870532,
		width = 17751.3962441049,
		xOffset = 16020.94044398222,
		yOffset = 454.2451915717977,
		zoneData = {
			BoreanTundra = {
				height = 3843.764953143499,
				width = 5764.582303295793,
				xOffset = 646.3192474426043,
				yOffset = 5695.48114050537,
			},
			CrystalsongForest = {
				height = 1814.590295101352,
				width = 2722.916513743646,
				xOffset = 7773.401390128443,
				yOffset = 4091.308181657137,
			},
			Dalaran = {
				height = 553.3418567935553,
				width = 830.0149393375432,
				xOffset = 8164.641313001377,
				yOffset = 4526.723129621716,
			},
			Dragonblight = {
				height = 3739.598062842169,
				width = 5608.332396545997,
				xOffset = 5590.068422600026,
				yOffset = 5018.394866268677,
			},
			GrizzlyHills = {
				height = 3500.013689934217,
				width = 5249.998732532693,
				xOffset = 10327.56786162186,
				yOffset = 5076.728707808831,
			},
			HrothgarsLanding = {
				height = 2452.093653509858,
				width = 3677.082560623348,
				xOffset = 6419.234857391856,
				yOffset = -187.8757232657943,
			},
			HowlingFjord = {
				height = 4031.265457002443,
				width = 6045.831836878359,
				xOffset = 10615.0679627145,
				yOffset = 7476.73831512609,
			},
			IcecrownGlacier = {
				height = 4181.266519840844,
				width = 6270.832975322177,
				xOffset = 3773.401695036191,
				yOffset = 1166.296622984233,
			},
			LakeWintergrasp = {
				height = 1983.341134082619,
				width = 2974.99948105957,
				xOffset = 4887.98528918423,
				yOffset = 4876.727878058311,
			},
			SholazarBasin = {
				height = 2904.178067737769,
				width = 4356.249510482578,
				xOffset = 2287.985538503677,
				yOffset = 3305.888591396293,
			},
			TheStormPeaks = {
				height = 4741.684740041381,
				width = 7112.498187401986,
				xOffset = 7375.484940713573,
				yOffset = 395.46058562991,
			},
			ZulDrak = {
				height = 3329.179762967791,
				width = 4993.749118857795,
				xOffset = 9817.151095677416,
				yOffset = 2924.637042390465,
			},
		},
	},
	-- Felyard
	[5] = {
		parentContinent = 5,
		height = 5333,
		width = 7999.5,
		xOffset = 0,
		yOffset = 0,
		zoneData = {
			FelyardAlh = {
				height = 2133.2,
				width = 3199.8001,
				xOffset = 0,
				yOffset = 0,
			},
			FelyardChashaProklyatih = {
				height = 1066.6,
				width = 1599.9,
				xOffset = 2666.5001,
				yOffset = 2133.2,
			},
			FelyardDlanHodira = {
				height = 2133.2,
				width = 3199.8,
				xOffset = 2666.5001,
				yOffset = 3733.1,
			},
			FelyardHaustlund = {
				height = 2133.2,
				width = 3199.8,
				xOffset = 3733.1001,
				yOffset = 2133.2,
			},
			FelyardLesVelikanov = {
				height = 1955.4333,
				width = 2933.15,
				xOffset = 1999.8751,
				yOffset = 2666.5,
			},
			FelyardLunar = {
				height = 1777.6666,
				width = 2666.5002,
				xOffset = 5866.3001,
				yOffset = 3110.9167,
			},
			FelyardOgnenniHolm = {
				height = 619.575,
				width = 1066.6,
				xOffset = 3999.7501,
				yOffset = 1733.225,
			},
			FelyardOskvernenniKrai = {
				height = 2666.5,
				width = 3999.75,
				xOffset = 2399.8501,
				yOffset = 0,
			},
			FelyardPokoiGrolana = {
				height = 1599.9,
				width = 2399.85,
				xOffset = 533.3001,
				yOffset = 3733.1,
			},
			FelyardTronheim = {
				height = 799.95,
				width = 1199.925,
				xOffset = 2933.1501,
				yOffset = 3066.475,
			},
			FelyardYarnvid = {
				height = 2844.2601,
				width = 4266.3999,
				xOffset = -533.2998,
				yOffset = 1244.3699,
			},
		},
	},
	-- Lost Island
	[6] = {
		parentContinent = 6,
		height = 2933.1501,
		width = 4399.725,
		xOffset = 0,
		yOffset = 0,
		zoneData = {
			LostIsland = {
				height = 2933.1501,
				width = 4399.725,
				xOffset = 0,
				yOffset = 0,
			},
		},
	},
	-- Rising Depths
	[7] = {
		parentContinent = 7,
		height = 2666.5,
		width = 3999.75,
		xOffset = 0,
		yOffset = 0,
		zoneData = {
			RisingDepths = {
				height = 2666.5,
				width = 3999.75,
				xOffset = 0,
				yOffset = 0,
			},
		},
	},
	-- Mangrove Island
	[8] = {
		parentContinent = 8,
		height = 2666.5,
		width = 3999.7501,
		xOffset = 0,
		yOffset = 0,
		zoneData = {
			MangroveIsland = {
				height = 2666.5,
				width = 3999.7501,
				xOffset = 0,
				yOffset = 0,
			},
		},
	},
	-- Tel'Abim
	[9] = {
		parentContinent = 9,
		height = 3733.1,
		width = 5599.65,
		xOffset = 0,
		yOffset = 0,
		zoneData = {
			TelAbim = {
				height = 3733.1,
				width = 5599.65,
				xOffset = 0,
				yOffset = 0,
			},
		},
	},
	-- Tol'Garod
	[10] = {
		parentContinent = 10,
		height = 1860.1893,
		width = 2325.8907,
		xOffset = 0,
		yOffset = 0,
		zoneData = {
			TolGarod = {
				height = 1860.1893,
				width = 2325.8907,
				xOffset = 0,
				yOffset = 0,
			},
		},
	},
	-- Andrakkis
	[11] = {
		parentContinent = 11,
		height = 2242.9971,
		width = 3306.46,
		xOffset = 0,
		yOffset = 0,
		zoneData = {
			Andrakkis = {
				height = 2242.9971,
				width = 3306.46,
				xOffset = 0,
				yOffset = 0,
			},
		},
	},
	-- VIP-PRIME
	[12] = {
		parentContinent = 12,
		height = 2133.2,
		width = 3199.8,
		xOffset = 0,
		yOffset = 0,
		zoneData = {
			PRIME = {
				height = 911.0541,
				width = 1364.8799,
				xOffset = 768.32,
				yOffset = 1155.4834,
			},
			VIP = {
				height = 491.2512,
				width = 733.6238,
				xOffset = 1478.0029,
				yOffset = 226.6526,
			},
		},
	},
	-- GilneasMain
	[13] = {
		parentContinent = 13,
		height = 3199.8,
		width = 4799.9001,
		xOffset = 0,
		yOffset = 0,
		zoneData = {
			GilneasSilverpineForest = {
				height = 1599.9,
				width = 2399.8499,
				xOffset = 1333.4502,
				yOffset = 0,
			},
		},
	},
}

buildCatalog()
Astrolabe = DongleStub:Register(Astrolabe, activate)
if Astrolabe.MinimapIconCount > 0 then Astrolabe.processingFrame:Show() end

local AstrolabeMapMonitor = DongleStub("AstrolabeMapMonitor");
AstrolabeMapMonitor:RegisterAstrolabeLibrary(Astrolabe, LIBRARY_VERSION_MAJOR);
