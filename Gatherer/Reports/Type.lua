--[[

	Report for Gatherer

]]

local filterName = "By Type"

local function filterFunction(parameter, continent, zone, nodeid, index, x,y, count, harvest, inspect, source, gtype)
	return Gatherer.Util.FindNodes(parameter)[nodeid] or false
end

Gatherer.Report.AddButton(filterName, filterFunction)
