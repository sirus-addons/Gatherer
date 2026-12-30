--[[
	Gatherer Addon for World of Warcraft(tm).
	Version: 3.1.14 (<%codename%>)
	Revision: $Id: GatherComm.lua 754 2008-10-14 04:43:39Z Esamynn $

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

	
]]

local _tr = Gatherer.Locale.Tr

local sendOfferer
local offerCount, incoming

function Gatherer.Comm.PlayerKey(name)
	if not name then return end
	local short, realm = strsplit("-", name, 2)
	if realm and utf8.lower((realm:gsub("%s", ""))) == utf8.lower((GetRealmName():gsub("%s", ""))) then
		name = short
	end
	return utf8.lower(name)
end

local function isSelf(who)
	return not who or Gatherer.Comm.PlayerKey(who) == Gatherer.Comm.PlayerKey(UnitName("player"))
end

local function receiving(who)
	if incoming and (GetTime() > incoming.expires or not Gatherer.Report.IsOpen()) then
		incoming = nil
	end
	return incoming and incoming.key == Gatherer.Comm.PlayerKey(who)
end

function Gatherer.Comm.CancelTransfer()
	incoming = nil
	if sendOfferer then
		StaticPopup_Hide("GATHERER_COMM_REQUESTSEND")
		sendOfferer, offerCount = nil, nil
	end
end

local lastHarvest = {}
function Gatherer.Comm.Send( objectId, gatherC, gatherZ, gatherIndex, gatherCoins, gatherLoot )
	if ( type(objectId) == "number" ) then
		gatherZ = Gatherer.ZoneTokens.GetZoneToken(gatherC, gatherZ)
		local gatherX, gatherY = Gatherer.Storage.GetNodeInfo(gatherC, gatherZ, objectId, gatherIndex)
		
		if (not gatherX and not gatherY) then return end
		
		local lootText = gatherCoins or 0
		if ( gatherLoot ) then
			for pos, loot in ipairs(gatherLoot) do
				local id = loot.id
				if ( (not id) and loot.link ) then
					id = Gatherer.Util.BreakLink(loot.link)
				end
				if ( id ) then
					local count = loot.count
					if ( count ) then
						lootText = lootText .. ":" .. id .. "x" .. count
					end
				end
			end
		end
		
		if not (lastHarvest.c == gatherC and lastHarvest.z == gatherZ and lastHarvest.o == objectId and lastHarvest.i == gatherIndex and GetTime() - lastHarvest.time < 2) then
			local guildAlert, raidAlert, raidType
			local sendMessage = strjoin(";", objectId, gatherC, gatherZ, gatherX, gatherY, lootText)
			if Gatherer.Config.GetSetting("guild.enable") then
				if ( IsInGuild() ) then
					SendAddonMessage("GathX", sendMessage, "GUILD")
					if (Gatherer.Config.GetSetting("guild.print.send")) then guildAlert = true end
				end
			end
			if (Gatherer.Config.GetSetting("raid.enable")) then
				if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
					raidType = IsInRaid() and "raid" or "party"
					SendAddonMessage("GathX", sendMessage, "INSTANCE_CHAT")
				elseif IsInRaid() then
					raidType = "raid"
					SendAddonMessage("GathX", sendMessage, "RAID")
				elseif IsInGroup() then
					raidType = "party"
					SendAddonMessage("GathX", sendMessage, "PARTY")
				end
				if (raidType and Gatherer.Config.GetSetting("raid.print.send")) then raidAlert = true end
			end
			
			if Gatherer.Config.GetSetting("personal.print") then
				local objName = Gatherer.Util.GetNodeName(objectId);
				Gatherer.Util.ChatPrint(_tr("Added gather of %1", objName))
			end
			if (guildAlert or raidAlert) then
				local objName = Gatherer.Util.GetNodeName(objectId);
				local whom
				if guildAlert and raidAlert then
					whom = "guild and "..raidType
				elseif guildAlert then
					whom = "guild"
				else
					whom = raidType
				end
				Gatherer.Util.ChatPrint(_tr("Sent gather of %1 to %2", objName, _tr(whom)))
			end
		end
		lastHarvest.time = GetTime()
		lastHarvest.c = gatherC
		lastHarvest.z = gatherZ
		lastHarvest.o = objectId
		lastHarvest.i = gatherIndex
	end
end

local lastMessage, lastSource, lastTime
local channels = { GUILD = "guild", RAID = "raid", PARTY = "raid", INSTANCE_CHAT = "raid", WHISPER = "whisper" }
function Gatherer.Comm.Receive(message, how, who)
	local setting = Gatherer.Config.GetSetting
	local msgtype = channels[how]
	if not msgtype or type(message) ~= "string" or isSelf(who) or Gatherer.Config.SharingBlacklist_IsPlayerIgnored(who) then return end
	if how == "WHISPER" then
		if not receiving(who) or incoming.left <= 0 then return end
		incoming.left = incoming.left - 1
		incoming.expires = GetTime() + 60
	elseif not (setting(msgtype..".enable") and setting(msgtype..".receive")) then
		return
	elseif lastSource == who and lastMessage == message and GetTime() - lastTime < 2 then
		return
	end

	local objectID, continent, zone, token, x, y
	local payload = message:match("^[23]:(.*)")
	if payload then
		local indoors
		objectID, token, indoors, x, y = strsplit(";", payload)
		if indoors ~= "false" then return end
		continent, zone = Gatherer.ZoneTokens.ResolveZone(token)
	else
		objectID, continent, token, x, y = strsplit(";", message)
		continent = tonumber(continent)
		zone = Gatherer.ZoneTokens.GetZoneIndex(continent, token)
	end
	objectID = tonumber(objectID) or objectID
	objectID = Gatherer.Nodes.ReMappings[objectID] or objectID
	local gatherType = Gatherer.Nodes.Objects[objectID]
	if not (zone and gatherType) then return end
	if not Gatherer.Api.AddGather(objectID, gatherType, "", who, nil, nil, false, continent, zone, tonumber(x), tonumber(y)) then return end
	if how == "WHISPER" then
		Gatherer.Report.SendFeedback(who, "RECV", objectID)
	else
		lastMessage, lastSource, lastTime = message, who, GetTime()
		if setting(msgtype..".print.recv") then
			local name = Gatherer.Util.GetNodeName(objectID)
			local dest = how == "INSTANCE_CHAT" and msgtype or how:lower()
			Gatherer.Util.ChatPrint(_tr("Received gather of %1 in %2 from %3 (%4)", name, Gatherer.Util.ZoneNames[continent][zone], who, _tr(dest)))
		end
	end
end

StaticPopupDialogs["GATHERER_COMM_REQUESTSEND"] = {
	text = _tr("%s wants to send you %d Gatherer nodes. Accept?"),
	button1 = YES,
	button2 = NO,
	OnAccept = function()
			StaticPopupDialogs["GATHERER_COMM_REQUESTSEND"].accepted = 1
			Gatherer.Comm.SendFeedback("ACCEPT")
	end,
	OnCancel = function()
			StaticPopupDialogs["GATHERER_COMM_REQUESTSEND"].accepted = -2
			Gatherer.Comm.SendFeedback("REJECT")
	end,
	OnShow = function()
		StaticPopupDialogs["GATHERER_COMM_REQUESTSEND"].accepted = nil
	end,
	OnHide = function()
		if StaticPopupDialogs["GATHERER_COMM_REQUESTSEND"].accepted == nil then
			Gatherer.Comm.SendFeedback("TIMEOUT")
			StaticPopupDialogs["GATHERER_COMM_REQUESTSEND"].accepted = -1
		end
	end,
	timeout = 15,
	whileDead = 1,
	exclusive = 1,
	showAlert = 1,
	hideOnEscape = 1
};

function Gatherer.Comm.SendFeedback(reply)
	if not sendOfferer then return end
	SendAddonMessage("Gatherer", "SENDNODES:"..reply, "WHISPER", sendOfferer)
	Gatherer.Report.SendFeedback(sendOfferer, reply)
	if (reply == "ACCEPT") then
		incoming = { key = Gatherer.Comm.PlayerKey(sendOfferer), left = offerCount, expires = GetTime() + 60 }
		Gatherer.Report.SendFeedback(sendOfferer, "ACCEPTED")
	end
	if (reply ~= "PROMPT") then
		sendOfferer = nil
	end
end

function Gatherer.Comm.General( msg, how, who )
	if isSelf(who) or type(msg) ~= "string" then
		return
	end
	local cmd, a,b = strsplit(":", msg)
	if ( msg == "VER" ) then
		local channel = channels[how]
		if not channel or how == "WHISPER" or Gatherer.Config.SharingBlacklist_IsPlayerIgnored(who)
			or not Gatherer.Config.GetSetting(channel..".enable") or not Gatherer.Config.GetSetting(channel..".receive") then return end
		if how == "GUILD" and IsInGuild() or how == "RAID" and IsInRaid()
			or how == "PARTY" and IsInGroup() and not IsInRaid()
			or how == "INSTANCE_CHAT" and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
			SendAddonMessage("Gatherer", "VER:"..Gatherer.Var.Version, how)
		end
	elseif cmd == "SENDNODES" and how == "WHISPER" then
		if Gatherer.Config.SharingBlacklist_IsPlayerIgnored(who) then
			if a == "OFFER" then
				SendAddonMessage("Gatherer", "SENDNODES:REJECT", "WHISPER", who)
			end
			return
		end
		if (Gatherer.Report.IsOpen()) then
			if (a == "OFFER") then
				local count = tonumber(b) or 0
				if count > 0 and count == math.floor(count) and count <= 2147483647 then
					receiving(who)
					if sendOfferer or incoming then
						SendAddonMessage("Gatherer", "SENDNODES:BUSY", "WHISPER", who)
					else
						sendOfferer, offerCount = who, count
						SendAddonMessage("Gatherer", "SENDNODES:PROMPT", "WHISPER", who)
						StaticPopup_Show("GATHERER_COMM_REQUESTSEND", who, count)
					end
				end
			elseif (a == "DONE") then
				if receiving(who) then
					incoming = nil
					Gatherer.Report.SendFeedback(who, a)
					SendAddonMessage("Gatherer", "SENDNODES:COMPLETE", "WHISPER", who)
				end
			elseif (a == "PAUSE") then
				if receiving(who) then
					SendAddonMessage("Gatherer", "SENDNODES:CONTINUE", "WHISPER", who)
				end
			elseif (a == "CONTINUE") then
				Gatherer.Report.SendFeedback(who, a)
			elseif (a == "ABORTED") then
				if receiving(who) then incoming = nil end
				Gatherer.Report.SendFeedback(who, a)
			elseif (a == "COMPLETE") then
				Gatherer.Report.SendFeedback(who, a)
			end
		elseif (a == "OFFER") then
			SendAddonMessage("Gatherer", "SENDNODES:CLOSED", "WHISPER", who)
		end
		if (a == "PROMPT" or a == "ACCEPT" or a == "REJECT" or a == "BUSY" or a == "TIMEOUT" or a == "CLOSED") then
			Gatherer.Report.SendFeedback(who, a)
		end
	end
end
