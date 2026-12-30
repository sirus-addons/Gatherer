--[[

	Report for Gatherer

]]

local filterName = "By Source"

local function findSource(source, ...)
	local value, found
	for i = 1, select("#", ...) do
		value = select(i, ...)
		found = value:find(source, 1, true)
		if (found == 1) then return value end
	end
	return false
end

local function filterFunction(parameter, continent, zone, nodeid, index, x,y, count, harvest, inspect, source, gtype)
	if (findSource(utf8.lower(parameter), strsplit(",", utf8.lower(source))) ~= false) then return true end
	return false
end

Gatherer.Report.AddButton(filterName, filterFunction)
