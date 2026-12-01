--[[
	Gatherer Addon for World of Warcraft(tm).
	Version: 3.1.14 (<%codename%>)
	Revision: $Id: GatherMiniIcon.lua 788 2009-01-21 23:27:44Z Esamynn $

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

	Minimap icon
]]

local LDBIcon = LibStub("LibDBIcon-1.0")

local function click(obj, button)
	if (button == "LeftButton") then
		local dtype = "minimap.enable"
		if (IsModifierKeyDown()) then
			dtype = "plugin.gatherer_hud.enable"
		end
		local cur = Gatherer.Config.GetSetting(dtype)
		Gatherer.Config.SetSetting(dtype, not cur)
	elseif (button == "RightButton") then
		if (IsModifierKeyDown()) then
			Gatherer.Config.ToggleOptions()
		else
			Gatherer.Report.Toggle()
		end
	end
end

local dataObject = LibStub("LibDataBroker-1.1"):NewDataObject("Gatherer", {
	type = "launcher",
	icon = "Interface\\AddOns\\Gatherer\\Skin\\GatherOrb",
	iconCoords = {0.075, 0.925, 0.075, 0.925},
	OnClick = click,
})

local miniIcon = {}
Gatherer.MiniIcon = miniIcon

function miniIcon.Reposition()
	local db = Gatherer.Config.GetMiniIconDB()
	if (LDBIcon:IsRegistered("Gatherer")) then
		LDBIcon:Refresh("Gatherer", db)
	else
		LDBIcon:Register("Gatherer", dataObject, db)
	end
end

function miniIcon.Update()
	local enabled = Gatherer.Config.GetSetting("minimap.enable")
	LDBIcon:GetMinimapButton("Gatherer").icon:SetDesaturated(not enabled)
end
