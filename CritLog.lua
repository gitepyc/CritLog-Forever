-- Addon namespace: the private table the client passes to every file of
-- this addon (`...`), not a global. CritLog Forever can therefore load next
-- to the original CritLog addon without the two overwriting each other.
local addonName, CritLog = ...

CritLog.addonName = addonName
-- Single source of truth: read from the TOC instead of duplicating the
-- version string here.
CritLog.version = C_AddOns.GetAddOnMetadata(addonName, "Version")
