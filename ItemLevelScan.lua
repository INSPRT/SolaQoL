local ADDON_NAME, NS = ...

local L = NS.L
local HasText = NS.HasText


NS.TooltipILvlCache = {}
NS.TooltipInspectTarget = nil
local TooltipInspectTime = 0

local function SafeMatchGUID(u, g)
    if NS.IsSecret(g) or not g then return false end
    if not UnitExists(u) then return false end
    local ug = UnitGUID(u)
    if NS.IsSecret(ug) or not ug then return false end
    return ug == g
end

local UNIT_CANDIDATES = { "mouseover", "target", "player", "focus", "party1", "party2", "party3", "party4" }

function NS.FindUnitByGUID(g)
    if not g then return nil end
    for i = 1, #UNIT_CANDIDATES do
        if SafeMatchGUID(UNIT_CANDIDATES[i], g) then return UNIT_CANDIDATES[i] end
    end
    if IsInRaid() then
        for i = 1, 40 do
            local unit = "raid"..i
            if SafeMatchGUID(unit, g) then return unit end
        end
    end
    return nil
end


local SCAN_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 }
local TWO_HAND_WEAPONS = { ["INVTYPE_2HWEAPON"] = true, ["INVTYPE_RANGED"] = true, ["INVTYPE_RANGEDRIGHT"] = true }
local SPECIAL_ILVL_OVERRIDES = {
    ["Reshii Wraps"] = 170,
    ["Durable Information Securing Container"] = 141,
}

function NS.ComputeUnitItemLevel(u)
    if not UnitExists(u) then return nil end
    local okP, isPlayer = pcall(UnitIsPlayer, u)
    if not okP or NS.IsSecret(isPlayer) or not isPlayer then return nil end

    local okSelf, isSelf = pcall(UnitIsUnit, u, "player")
    if okSelf and not NS.IsSecret(isSelf) and isSelf then
        local _, equipped = NS.GetAverageItemLevel()
        if not NS.IsSecret(equipped) and equipped and equipped > 0 then return equipped end
    end

    if C_PaperDollInfo and C_PaperDollInfo.GetInspectItemLevel and CanInspect(u) then
        local inspectIlvl = C_PaperDollInfo.GetInspectItemLevel(u)
        if not NS.IsSecret(inspectIlvl) and inspectIlvl and inspectIlvl > 0 then return inspectIlvl end
    end

    local sumIlvl = 0
    local loadedItems = 0
    local missingSlots = 0

    for i = 1, #SCAN_SLOTS do
        local sIdx = SCAN_SLOTS[i]
        local link = NS.GetInventoryItemLink(u, sIdx)

        if not NS.IsSecret(link) and link then
            local dIlvl = NS.GetDetailedItemLevelInfo(link)
            local iName = NS.GetItemInfo(link)

            if not NS.IsSecret(iName) and iName and SPECIAL_ILVL_OVERRIDES[iName] then
                dIlvl = SPECIAL_ILVL_OVERRIDES[iName]
            end

            if not NS.IsSecret(dIlvl) and type(dIlvl) == "number" then
                sumIlvl = sumIlvl + dIlvl
                loadedItems = loadedItems + 1
            else
                missingSlots = missingSlots + 1
            end
        end
    end

    if missingSlots > 2 then return nil end

    if loadedItems > 0 then
        local divisor = 16
        local mHand = NS.GetInventoryItemLink(u, 16)
        local oHand = NS.GetInventoryItemLink(u, 17)

        if not NS.IsSecret(mHand) and mHand and (NS.IsSecret(oHand) or not oHand) then
            local _, _, _, _, _, _, _, _, eqLoc = NS.GetItemInfo(mHand)
            if not NS.IsSecret(eqLoc) and eqLoc and TWO_HAND_WEAPONS[eqLoc] then divisor = 15 end
        end
        return sumIlvl / divisor
    end
    return 0
end

function NS.RequestTooltipInspect(unit, guid)
    if not CanInspect(unit) then return end
    local now = GetTime()
    if (now - TooltipInspectTime) < 1.5 then return end
    if InspectFrame and InspectFrame:IsShown() then return end

    NS.TooltipInspectTarget = guid
    TooltipInspectTime = now
    NotifyInspect(unit)
end


if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
        if not SolaQoLDB.enableTooltipIlvl then return end
        if not data then return end

        local guid = data.guid
        if NS.IsSecret(guid) or not guid then return end

        local unit = NS.FindUnitByGUID(guid)
        if not unit then return end
        local okP, isPlayer = pcall(UnitIsPlayer, unit)
        if not okP or NS.IsSecret(isPlayer) or not isPlayer then return end
        local cachedVal = NS.TooltipILvlCache[guid]

        local cleanedMythicPrefix = L.MYTHIC_SCORE_PREFIX:gsub("[:%s]+$", "")

        local ttName = tooltip and tooltip.GetName and tooltip:GetName()
        if ttName then
            for i = tooltip:NumLines(), 1, -1 do
                local line = _G[ttName .. "TextLeft" .. i]
                if line then
                    local okT, t = pcall(line.GetText, line)
                    if okT and not NS.IsSecret(t) and type(t) == "string" and (t:find(L.ILVL_COLON) or t:find(L.ILVL_LOADING) or t:find(cleanedMythicPrefix)) then
                        line:SetText(nil)
                        local rLine = _G[ttName .. "TextRight" .. i]
                        if rLine then rLine:SetText(nil) end
                    end
                end
            end
        end

        if cachedVal then
            tooltip:AddDoubleLine(L.ILVL_COLON, math.floor(cachedVal), 1, 0.82, 0, 1, 0.82, 0)
        else
            tooltip:AddDoubleLine(L.ILVL_COLON, L.ILVL_LOADING, 1, 0.82, 0, 0.6, 0.6, 0.6)
            NS.RequestTooltipInspect(unit, guid)
        end

        if C_PlayerInfo and C_PlayerInfo.GetPlayerMythicPlusRatingSummary then
            local info = C_PlayerInfo.GetPlayerMythicPlusRatingSummary(unit)
            local score = info and info.currentSeasonScore
            if not NS.IsSecret(score) and type(score) == "number" and score > 0 then
                local sColor = C_ChallengeMode and C_ChallengeMode.GetDungeonScoreRarityColor and C_ChallengeMode.GetDungeonScoreRarityColor(score)
                local r, g, b = 1, 1, 1
                if sColor then r, g, b = sColor.r, sColor.g, sColor.b end
                local scorePrefix = L.MYTHIC_SCORE_PREFIX:gsub("[:%s]+$", "") .. ":"
                tooltip:AddDoubleLine(scorePrefix, math.floor(score), 1, 1, 1, r, g, b)
            end
        end
    end)
end


NS.ScanData = {}
NS.targetCount = 0
NS.scanLoop = nil
NS.inspectingGUID = nil

function NS.SaveLFGInfo()
    if not C_LFGList.HasActiveEntryInfo() then return end
    local apps = C_LFGList.GetApplicants()
    if apps then
        for _, id in ipairs(apps) do
            local info = C_LFGList.GetApplicantInfo(id)
            if info and info.numMembers then
                for i = 1, info.numMembers do
                    local name, class, localizedClass, level, itemLevel, honorLevel, tank, healer, damage, assignedRole, relationship, dungeonScore, pvpItemLevel, factionGroup, raceID, specID = C_LFGList.GetApplicantMemberInfo(id, i)
                    if not NS.IsSecret(name) and name and not NS.IsSecret(itemLevel) and type(itemLevel) == "number" and itemLevel > 0 then
                        local specName = ""
                        if not NS.IsSecret(specID) and type(specID) == "number" and specID > 0 and NS.GetSpecializationInfoByID then
                            specName = select(2, NS.GetSpecializationInfoByID(specID)) or ""
                        end
                        NS.LFGMemory[name] = { ilvl = itemLevel, spec = specName }
                    end
                end
            end
        end
    end
end

function NS.GetRoleIcon(unit)
    local r = UnitGroupRolesAssigned(unit)
    if r == "TANK" then return "|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:14:14:0:0:64:64:0:19:22:41|t"
    elseif r == "HEALER" then return "|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:14:14:0:0:64:64:20:39:1:20|t"
    elseif r == "DAMAGER" then return "|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:14:14:0:0:64:64:20:39:22:41|t"
    end
    return ""
end

function NS.IsAllScanned()
    for _, v in pairs(NS.ScanData) do
        if not v.isDone then return false end
    end
    return true
end

function NS.PrintResult()
    local title = NS.GetGroupTitle()
    if HasText(title) then
        print("|cff00ccff" .. L.PARTY_JOIN_HEADER .. " - " .. title .. "|r")
    else
        print("|cff00ccff" .. L.PARTY_ILVL_HEADER .. "|r")
    end

    local line = string.rep("-", 32)
    DEFAULT_CHAT_FRAME:AddMessage(line, 1, 0.64, 0)
    for _, v in pairs(NS.ScanData) do
        if v.isDone or v.ilvl > 0 then
            local specStr = v.spec and ("("..v.spec..")") or ""
            local classColor = (v.class and select(4, GetClassColor(v.class))) or "ffffffff"
            DEFAULT_CHAT_FRAME:AddMessage(format("  %s %.1f |c%s%s|r |cffcccccc%s|r", NS.GetRoleIcon(v.unit), v.ilvl, classColor, v.name, specStr), 1, 0.82, 0)
        end
    end
    DEFAULT_CHAT_FRAME:AddMessage(line, 1, 0.64, 0)
end

function NS.FinishScan()
    if NS.scanLoop then NS.scanLoop:Cancel(); NS.scanLoop = nil end
    if SolaQoLDB.showIlevelToSelf then NS.PrintResult() end
end

function NS.TryInspect()
    if InspectFrame and InspectFrame:IsShown() then return end
    for guid, d in pairs(NS.ScanData) do
        if not d.isDone and UnitIsConnected(d.unit) and CanInspect(d.unit) then
            NS.inspectingGUID = guid
            NotifyInspect(d.unit)
            return
        end
    end
end

function NS.RefreshRoster(count)
    local cur = {}
    for i = 1, count do
        local u = "party"..i
        local g = UnitGUID(u)
        if not NS.IsSecret(g) and g then cur[g] = u end
    end

    local myGuid = UnitGUID("player")
    for g in pairs(NS.ScanData) do
        if not cur[g] and (NS.IsSecret(myGuid) or g ~= myGuid) then
            NS.ScanData[g] = nil
        end
    end

    for g, u in pairs(cur) do
        if NS.ScanData[g] then
            NS.ScanData[g].isDone = false
            NS.ScanData[g].unit = u
            NS.ScanData[g].class = select(2, UnitClass(u))
        else
            NS.ScanData[g] = { isDone = false, unit = u, class = select(2, UnitClass(u)), ilvl = 0 }
        end
        local uName, uRealm = UnitName(u)
        if NS.IsSecret(uName) then uName = nil end
        if NS.IsSecret(uRealm) then uRealm = nil end
        NS.ScanData[g].name = uName or ""
        NS.ScanData[g].realm = uRealm or GetRealmName()

        local fullName = NS.ScanData[g].name
        if fullName ~= "" and NS.ScanData[g].realm and NS.ScanData[g].realm ~= "" then
            fullName = fullName .. "-" .. NS.ScanData[g].realm
        end

        local cached = (fullName ~= "" and NS.LFGMemory[fullName]) or (NS.ScanData[g].name ~= "" and NS.LFGMemory[NS.ScanData[g].name]) or nil
        if cached then
            if type(cached) == "table" and cached.ilvl and cached.ilvl > 0 and NS.ScanData[g].ilvl <= 0 then
                NS.ScanData[g].ilvl = cached.ilvl
                if cached.spec and cached.spec ~= "" then
                    NS.ScanData[g].spec = cached.spec
                end
                NS.ScanData[g].isDone = true
            elseif type(cached) == "number" and cached > 0 and NS.ScanData[g].ilvl <= 0 then
                NS.ScanData[g].ilvl = cached
                NS.ScanData[g].isDone = true
            end
        end
    end
end


function NS.HandleInspectReady(guid)
    if NS.IsSecret(guid) or not guid then return end


    if guid == NS.inspectingGUID then
        local d = NS.ScanData[guid]
        if d then
            local inspectIlvl = C_PaperDollInfo and C_PaperDollInfo.GetInspectItemLevel and C_PaperDollInfo.GetInspectItemLevel(d.unit)
            d.ilvl = (not NS.IsSecret(inspectIlvl) and type(inspectIlvl) == "number" and inspectIlvl) or 0
            local specID = NS.GetInspectSpecialization and NS.GetInspectSpecialization(d.unit)
            if not NS.IsSecret(specID) and type(specID) == "number" and specID > 0 and NS.GetSpecializationInfoByID then
                d.spec = select(2, NS.GetSpecializationInfoByID(specID)) or ""
            end
            d.isDone = true
        end
    end


    if SolaQoLDB.enableTooltipIlvl and guid == NS.TooltipInspectTarget then
        local tUnit = NS.FindUnitByGUID(guid)
        if tUnit then
            local calcIlvl = NS.ComputeUnitItemLevel(tUnit)
            if calcIlvl then
                NS.TooltipILvlCache[guid] = calcIlvl
                NS.TooltipInspectTarget = nil

                if GameTooltip:IsShown() then
                    local hasReplaced = false
                    for i = GameTooltip:NumLines(), 1, -1 do
                        local line = _G["GameTooltipTextLeft"..i]
                        if line then
                            local ok, match = pcall(function()
                                local t = line:GetText()
                                return not NS.IsSecret(t) and type(t) == "string" and t:find(L.ILVL_COLON)
                            end)
                            if ok and match then
                                local rLine = _G["GameTooltipTextRight"..i]
                                if rLine then
                                    rLine:SetText(math.floor(calcIlvl))
                                    rLine:SetTextColor(1, 0.82, 0)
                                    rLine:Show()
                                else
                                    line:SetText(L.ILVL_PREFIX .. math.floor(calcIlvl))
                                end
                                line:SetTextColor(1, 0.82, 0)
                                hasReplaced = true
                                break
                            end
                        end
                    end
                    if hasReplaced then GameTooltip:Show() end
                end
            end
        end
    end
end
