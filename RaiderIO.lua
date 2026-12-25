local addonName, ns = ...

-- Ratings from the Raider.IO addon, if it is installed, through its public API
-- (RaiderIO.GetProfile and RaiderIO.ShowProfile).

local Lookup = {}
ns.RaiderIO = Lookup

local found = {} -- by name: the realm, or "none" or "several"

function Lookup.IsAvailable()
	return RaiderIO ~= nil and RaiderIO.GetProfile ~= nil and RaiderIO.ShowProfile ~= nil
end

-- Asks for the name on every realm of the region, because the API has no search
-- by name alone. Raider.IO notes every character it does not have in its saved
-- variables. These are guesses, so they go to a table that is thrown away.
local function Search(name)
	local match
	for _, realm in ipairs(ns.GetRealms() or {}) do
		if RaiderIO.GetProfile(name, realm) then
			if match then
				return "several"
			end
			match = realm
		end
	end
	return match or "none"
end

-- Whether FindRealm has the answer already. If not, it takes a moment.
function Lookup.IsKnown(name)
	return found[name] ~= nil
end

-- The realm of the only player in the region with this name on Raider.IO.
-- Otherwise nil, and "none" or "several".
function Lookup.FindRealm(name)
	local realm = found[name]
	if not realm then
		local missing = RaiderIO_MissingCharacters
		RaiderIO_MissingCharacters = {}
		local ok, result = pcall(Search, name)
		RaiderIO_MissingCharacters = missing
		realm = ok and result or "none"
		found[name] = realm
	end
	if realm == "none" or realm == "several" then
		return nil, realm
	end
	return realm
end

-- Adds the player's Raider.IO lines to the tooltip. Returns whether there were any.
function Lookup.AddToTooltip(tooltip, name, realm)
	return RaiderIO.ShowProfile(tooltip, name, realm) and true or false
end
