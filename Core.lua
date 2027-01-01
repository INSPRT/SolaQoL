-- Namespace setup, defaults, database hooks, and common helper functions
local ADDON_NAME, NS = ...
local L = SolaQoL_L
NS.L = L

local issecretvalue = issecretvalue                    -- may be nil
local canaccessvalue = canaccessvalue                  -- may be nil
local pcall, type, pairs, ipairs = pcall, type, pairs, ipairs
local string_find, string_gsub, string_gmatch = string.find, string.gsub, string.gmatch
local string_format, table_insert = string.format, table.insert
local GetTime, IsInGroup, IsInRaid = GetTime, IsInGroup, IsInRaid
local UnitGUID, UnitExists = UnitGUID, UnitExists

-- ========== WoW 12.1.7 (Midnight) API Compatibility & Secret Helpers ==========
-- Addon-namespace-scoped wrappers (NS.*) that prefer modern C_* namespaces
-- and NEVER overwrite _G globals, preventing UI taint across addons.

function NS.IsSecret(val)
    if issecretvalue and issecretvalue(val) then return true end
    if val == nil then return false end
    if canaccessvalue and not canaccessvalue(val) then return true end
    return false
end

NS.GetAddOnMetadata         = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
NS.GetItemInfo              = (C_Item and C_Item.GetItemInfo) or GetItemInfo
NS.GetItemCount             = (C_Item and C_Item.GetItemCount) or GetItemCount
NS.GetDetailedItemLevelInfo = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
NS.GetInventoryItemLink     = (C_Item and C_Item.GetInventoryItemLink) or GetInventoryItemLink
NS.GetAverageItemLevel      = (C_Item and C_Item.GetAverageItemLevel) or GetAverageItemLevel
NS.GetItemCooldown          = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown

NS.GetSpecialization        = (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) or GetSpecialization
NS.GetNumSpecializations    = (C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializations) or GetNumSpecializations
NS.GetSpecializationInfo    = (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo) or GetSpecializationInfo
NS.GetSpecializationInfoByID = (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfoByID) or GetSpecializationInfoByID
NS.GetInspectSpecialization = (C_SpecializationInfo and C_SpecializationInfo.GetInspectSpecialization) or GetInspectSpecialization

function NS.GetSpellInfo(spellID)
    if not spellID or NS.IsSecret(spellID) then return nil end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellID)
        if info then
            return info.name, nil, info.iconID
        end
        return nil
    end
    if GetSpellInfo then
        return GetSpellInfo(spellID)
    end
    return nil
end

function NS.GetSpellCooldown(spellID)
    if not spellID or NS.IsSecret(spellID) then return nil end
    if C_Spell and C_Spell.GetSpellCooldown then
        local cd = C_Spell.GetSpellCooldown(spellID)
        if cd then
            return cd.startTime, cd.duration, cd.isEnabled
        end
        return nil
    end
    if GetSpellCooldown then
        return GetSpellCooldown(spellID)
    end
    return nil
end

function NS.IsSpellKnown(spellID)
    if not spellID or NS.IsSecret(spellID) then return false end
    if C_SpellBook then
        if C_SpellBook.IsSpellKnownOrInSpellBook then
            local ok, res = pcall(C_SpellBook.IsSpellKnownOrInSpellBook, spellID)
            if ok and not NS.IsSecret(res) then return res == true end
        end
        if C_SpellBook.IsSpellKnown then
            local ok, res = pcall(C_SpellBook.IsSpellKnown, spellID)
            if ok and not NS.IsSecret(res) then return res == true end
        end
        if C_SpellBook.IsSpellInSpellBook then
            local ok, res = pcall(C_SpellBook.IsSpellInSpellBook, spellID)
            if ok and not NS.IsSecret(res) then return res == true end
        end
    end
    if IsPlayerSpell then
        local ok, res = pcall(IsPlayerSpell, spellID)
        if ok and not NS.IsSecret(res) and res then return true end
    end
    if IsSpellKnown then
        local ok, res = pcall(IsSpellKnown, spellID)
        if ok and not NS.IsSecret(res) and res then return true end
    end
    return false
end

function NS.SendChatMessage(msg, chatType, language, target)
    if NS.IsSecret(msg) or not msg or msg == "" or not chatType then return false end
    if target ~= nil and NS.IsSecret(target) then return false end
    local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not fn then return false end
    local ok = pcall(fn, msg, chatType, language, target)
    return ok
end

function NS.FadeIn(frame, timeToFade, startAlpha, endAlpha)
    if not frame then return end
    startAlpha = startAlpha or 0
    endAlpha = endAlpha or 1
    frame:SetAlpha(startAlpha)
    frame:Show()
    if timeToFade and timeToFade > 0 then
        local ag = frame._solaFadeInAG
        if not ag then
            ag = frame:CreateAnimationGroup()
            local anim = ag:CreateAnimation("Alpha")
            frame._solaFadeInAG = ag
            frame._solaFadeInAnim = anim
        end
        ag:Stop()
        local anim = frame._solaFadeInAnim
        anim:SetFromAlpha(startAlpha)
        anim:SetToAlpha(endAlpha)
        anim:SetDuration(timeToFade)
        anim:SetOrder(1)
        ag:SetScript("OnFinished", function() frame:SetAlpha(endAlpha) end)
        ag:Play()
    else
        frame:SetAlpha(endAlpha)
    end
end

function NS.FadeOut(frame, timeToFade, startAlpha, endAlpha)
    if not frame then return end
    startAlpha = startAlpha or 1
    endAlpha = endAlpha or 0
    frame:SetAlpha(startAlpha)
    if timeToFade and timeToFade > 0 then
        local ag = frame._solaFadeOutAG
        if not ag then
            ag = frame:CreateAnimationGroup()
            local anim = ag:CreateAnimation("Alpha")
            frame._solaFadeOutAG = ag
            frame._solaFadeOutAnim = anim
        end
        ag:Stop()
        local anim = frame._solaFadeOutAnim
        anim:SetFromAlpha(startAlpha)
        anim:SetToAlpha(endAlpha)
        anim:SetDuration(timeToFade)
        anim:SetOrder(1)
        ag:SetScript("OnFinished", function()
            frame:SetAlpha(endAlpha)
            if endAlpha <= 0 then frame:Hide() end
        end)
        ag:Play()
    else
        frame:SetAlpha(endAlpha)
        if endAlpha <= 0 then frame:Hide() end
    end
end
-- ========== End Compatibility Layer ==========

NS.DB_DEFAULTS = {
    enableHello            = true,
    enableGG               = true,
    msgHello               = L.MSG_HELLO_DEFAULT,
    msgGG                  = L.MSG_GG_DEFAULT,
    enableRaidSound        = true,
    showIlevelToSelf       = true,
    onlyGreetOnceAsMember  = true,
    enableTooltipIlvl      = true,
    enableAutoPortal       = true,
    showSpecOnEnter        = true,
    customSoundNewMember   = "FreeNotification2",
    customSoundFullParty   = "FreeNotification5",
    customSoundNewApplicant = "FreeNotification7",
    muteNewMember          = false,
    muteFullParty          = false,
    muteNewApplicant       = false,
    enableTradeReport      = true,
    tradeWhisper           = false,
    tradeParty             = false,
    portalOverlayPoint     = "TOP",
    portalOverlayX         = 0,
    portalOverlayY         = -160,
    portalOverlayFontSize  = 40,
    enableLust             = true,
    lustBarWidth           = 800,
    lustBarHeight          = 28,
    configScale            = 1.0,
    minimapButton          = true,
    minimapAngle           = 45,
    enableKeywordAlert     = true,
    keywordAlertList        = "",
    keywordAlertSound       = "FreeNotification10",
    keywordAutoAddPlayer    = true,
    enableAutoRelease      = false,
    disableAutoReleaseHUD  = false,
    lastReadChangelog      = "",
    disabledHearthstones   = {},
    enableRandomHearthstone= true,
    enableHearthstoneOnClear= true,
    enableApplicantAlertAll = false,
    disableApplicantAlertInRaid = false,
    greetDelayMin              = 30,
    greetDelayMax              = 70,
    ggDelayMin                 = 50,
    ggDelayMax                 = 100,
    specMenuScale              = 1.0,
}

-- Init DB with defaults and run schema migrations
function NS.InitDB()
    if not SolaQoLDB then SolaQoLDB = {} end
    for k, v in pairs(NS.DB_DEFAULTS) do
        if SolaQoLDB[k] == nil then
            SolaQoLDB[k] = v
        end
    end
    -- Migration: reset corrupted overlay font sizes from legacy versions
    local fs = SolaQoLDB.portalOverlayFontSize
    if fs and (fs <= 24 or fs == 200 or fs == 60) then
        SolaQoLDB.portalOverlayFontSize = 40
    end

    -- Apply saved position and font size to Portal overlay UI elements after SavedVariables load
    if NS.PortalBtn and not InCombatLockdown() then
        NS.PortalBtn:ClearAllPoints()
        NS.PortalBtn:SetPoint(SolaQoLDB.portalOverlayPoint or "TOP", UIParent, SolaQoLDB.portalOverlayPoint or "TOP", SolaQoLDB.portalOverlayX or 0, SolaQoLDB.portalOverlayY or -160)
    end
    if NS.PortalTestUI then
        NS.PortalTestUI:ClearAllPoints()
        NS.PortalTestUI:SetPoint(SolaQoLDB.portalOverlayPoint or "TOP", UIParent, SolaQoLDB.portalOverlayPoint or "TOP", SolaQoLDB.portalOverlayX or 0, SolaQoLDB.portalOverlayY or -160)
    end
    local curFS = SolaQoLDB.portalOverlayFontSize or 40
    if NS.PortalBtn and NS.PortalBtn.Label then
        local pf, _, pflags = NS.PortalBtn.Label:GetFont()
        if pf then NS.PortalBtn.Label:SetFont(pf, curFS, pflags) end
    end
    if NS.PortalTestUI and NS.PortalTestUI.Label then
        local tf, _, tflags = NS.PortalTestUI.Label:GetFont()
        if tf then NS.PortalTestUI.Label:SetFont(tf, curFS, tflags) end
    end

    if NS.UpdateMinimapButton then NS.UpdateMinimapButton() end
    if NS.UpdateBlizzardSoundMutes then NS.UpdateBlizzardSoundMutes() end
end

NS.CHAR_DB_DEFAULTS = {
    enableTradeLog = true,
    tradeLog       = {},
}

function NS.InitCharDB()
    if not SolaQoLCharDB then SolaQoLCharDB = {} end

    for k, v in pairs(NS.CHAR_DB_DEFAULTS) do
        if SolaQoLCharDB[k] == nil then
            if type(v) == "table" then
                SolaQoLCharDB[k] = {}
            else
                SolaQoLCharDB[k] = v
            end
        end
    end
end

-- Trade log helpers using djb2 hashing to detect manual file tampering
local LOG_SALT = "PG_SALT_2026_TRADE"
local LOG_MAX  = 100

local function HashString(s)
    local h = 5381
    for i = 1, #s do
        h = (h * 33 + string.byte(s, i)) % 2147483647
    end
    return tostring(h)
end

function NS.SignLog(text, ts)
    return HashString(text .. "|" .. ts .. "|" .. LOG_SALT)
end

function NS.VerifyLog(entry)
    if not entry or not entry.msg or not entry.ts or not entry.sig then
        return false
    end
    return entry.sig == NS.SignLog(entry.msg, entry.ts)
end

-- Log trade action and rotate logs to keep memory low
function NS.AddTradeLog(msg)
    if not SolaQoLCharDB then return end
    if not SolaQoLCharDB.enableTradeLog then return end
    if not SolaQoLCharDB.tradeLog then SolaQoLCharDB.tradeLog = {} end

    local ts = date("%y/%m/%d %H:%M")

    local entry = {
        ts  = ts,
        msg = msg,
        sig = NS.SignLog(msg, ts),
    }

    local log = SolaQoLCharDB.tradeLog
    table_insert(log, entry)
    -- Trim oldest entries when over limit
    while #log > LOG_MAX do
        table.remove(log, 1)
    end
end


-- Pre-instantiate DB table early to prevent UI positioning errors on load
SolaQoLDB = SolaQoLDB or {}

NS.State = {
    prevType      = "solo",
    prevMems      = {},
    prevCount     = 0,
    lastClear     = 0,
    lastChange    = 0,
    prevAppCount  = 0,
    isInit        = false,
    lastInstanceID = nil,
    shouldGreet   = false,
}

NS.ActiveTitleCache = ""
NS.AppliedTitles    = {}
NS.LFGMemory        = {}

function NS.Now()
    return GetTime() or 0
end

function NS.SafePlaySoundFile(path, channel, showFeedback)
    if not path or path == "" then return false end
    local actualPath = path
    
    local lowerPath = string.lower(path)
    if not string.find(lowerPath, "^interface\\") then
        local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
        if LSM then
            actualPath = LSM:Fetch("sound", path) or path
        end
    end
    
    local ok, willPlay, handle = pcall(PlaySoundFile, actualPath, channel or "Master")
    if not ok or not willPlay then
        if showFeedback then
            print("|cffff0000[SolaQoL]|r Sound file not found: |cffcccccc" .. tostring(path) .. "|r")
        end
        return false
    end
    return true, handle
end

-- Blizzard default sound FileDataIDs mapped to SolaQoL sound settings
-- 567451  = SOUNDKIT.IG_PLAYER_INVITE (880) / IG_PLAYER_INVITE_ACCEPT (881)
-- 1067667 = SOUNDKIT.UI_GROUP_FINDER_RECEIVE_APPLICATION (47615)
local BLIZZ_SOUND_MUTES = {
    newMember    = 567451,
    newApplicant = 1067667,
}
local activeMutedFileIDs = {}
local previewReapplyTimer = nil

local function HasCustomSoundSetting(val)
    return type(val) == "string" and val ~= "" and val ~= "default" and val ~= "custom"
end

local function SetBlizzSoundMuted(fileID, shouldMute)
    if not fileID then return end
    if shouldMute then
        if not activeMutedFileIDs[fileID] and MuteSoundFile then
            MuteSoundFile(fileID)
            activeMutedFileIDs[fileID] = true
        end
    else
        if activeMutedFileIDs[fileID] and UnmuteSoundFile then
            UnmuteSoundFile(fileID)
            activeMutedFileIDs[fileID] = nil
        end
    end
end

function NS.UpdateBlizzardSoundMutes()
    if not SolaQoLDB then return end
    local muteNewMemberBlizz = HasCustomSoundSetting(SolaQoLDB.customSoundNewMember) and not SolaQoLDB.muteNewMember
    local muteNewAppBlizz    = HasCustomSoundSetting(SolaQoLDB.customSoundNewApplicant) and not SolaQoLDB.muteNewApplicant

    SetBlizzSoundMuted(BLIZZ_SOUND_MUTES.newMember, muteNewMemberBlizz)
    SetBlizzSoundMuted(BLIZZ_SOUND_MUTES.newApplicant, muteNewAppBlizz)
end

-- Preview helper: temporarily unmutes a muted default SoundKit so ConfigUI preview still plays
function NS.PlaySoundUnmuted(soundKitID, channel)
    if not soundKitID then return end
    local tempFileID = nil
    if SOUNDKIT and soundKitID == SOUNDKIT.IG_PLAYER_INVITE and activeMutedFileIDs[BLIZZ_SOUND_MUTES.newMember] then
        tempFileID = BLIZZ_SOUND_MUTES.newMember
    elseif SOUNDKIT and soundKitID == SOUNDKIT.UI_GROUP_FINDER_RECEIVE_APPLICATION and activeMutedFileIDs[BLIZZ_SOUND_MUTES.newApplicant] then
        tempFileID = BLIZZ_SOUND_MUTES.newApplicant
    end

    if tempFileID and UnmuteSoundFile then
        UnmuteSoundFile(tempFileID)
        activeMutedFileIDs[tempFileID] = nil
    end

    PlaySound(soundKitID, channel or "Master")

    if tempFileID then
        if previewReapplyTimer then previewReapplyTimer:Cancel() end
        previewReapplyTimer = C_Timer.NewTimer(1.5, function()
            previewReapplyTimer = nil
            NS.UpdateBlizzardSoundMutes()
        end)
    end
end

-- Check for readable, non-secret text presence
function NS.HasText(s)
    if NS.IsSecret(s) then return false end
    if not s then return false end
    return type(s) == "string" and s ~= ""
end

-- Strip raw localization placeholders (like UNKNOWN) injected by Blizzard
function NS.CleanGarbage(s)
    if NS.IsSecret(s) or not s or type(s) ~= "string" or s == "" then return "" end
    if string_find(s, L.GARBAGE_UNKNOWN1, 1, true) then return "" end
    if string_find(s, L.GARBAGE_UNKNOWN2, 1, true) then return "" end
    return s
end

function NS.GetGrpType()
    if IsInRaid() then return "raid" end
    if IsInGroup() then return "party" end
    return "solo"
end

function NS.GetCurrentMembers()
    local mems, count = {}, 0
    if not IsInGroup() then return mems, count end
    local isRaid = IsInRaid()
    local maxCount = isRaid and GetNumGroupMembers() or GetNumSubgroupMembers()
    local prefix   = isRaid and "raid" or "party"
    local myGuid = UnitGUID("player")
    if not NS.IsSecret(myGuid) and myGuid then mems[myGuid] = true; count = count + 1 end
    for i = 1, maxCount do
        local unit = prefix .. i
        if UnitExists(unit) then
            local guid = UnitGUID(unit)
            if not NS.IsSecret(guid) and guid then mems[guid] = true; count = count + 1 end
        end
    end
    return mems, count
end

function NS.FlashClientIcon()
    if FlashClientIcon then FlashClientIcon() end
end

local DelayChat_LastMsg = {}

function NS.DelayChat(msg, chatType, delayMin, delayMax, showFeedback)
    if not msg or msg == "" or not chatType then return end
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return end

    local items = {}
    for s in string_gmatch(msg, "([^,]+)") do
        s = string_gsub(s, "^%s*(.-)%s*$", "%1")
        if s ~= "" then table_insert(items, s) end
    end
    if #items == 0 then return end

    local selectedMsg
    if #items == 1 then
        selectedMsg = items[1]
    else
        local pool = {}
        local last = DelayChat_LastMsg[msg]
        for _, item in ipairs(items) do
            if item ~= last then table_insert(pool, item) end
        end
        if #pool == 0 then pool = items end
        selectedMsg = pool[fastrandom(1, #pool)]
        DelayChat_LastMsg[msg] = selectedMsg
    end

    local minSec = (delayMin or 30) / 10
    local maxSec = (delayMax or 70) / 10
    local randomDelay = minSec + fastrandom() * (maxSec - minSec)

    C_Timer.After(randomDelay, function()
        if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return end
        if chatType == "PARTY" and NS.GetGrpType() ~= "party" then return end
        NS.SendChatMessage(selectedMsg, chatType)
        if showFeedback then
            print("|cff00ccff[SolaQoL]|r " .. string_format(L.AUTO_GREET_FEEDBACK_FMT, string_format("%.1f", randomDelay)))
        end
    end)
end

-- Patch InspectPVPFrame to prevent nil errors when inspect target disappears
function NS.PatchInspectPVPFrame()
    if InspectPVPFrame_Update then
        local orig = InspectPVPFrame_Update
        InspectPVPFrame_Update = function(...)
            if not INSPECTED_UNIT then return end
            return orig(...)
        end
    end
end
NS.PatchInspectPVPFrame()

function NS.BuildLFGTitle(name, activityIDs, activityID)
    local cat = ""
    local hasCat = false
    local aID = nil

    if type(activityIDs) == "table" then
        local success, val = pcall(function() return activityIDs[1] end)
        if success and not NS.IsSecret(val) then aID = val end
    end
    if not aID and not NS.IsSecret(activityID) then aID = activityID end

    if not NS.IsSecret(aID) and type(aID) == "number" and aID > 0 and C_LFGList and C_LFGList.GetActivityInfoTable then
        local actInfo = C_LFGList.GetActivityInfoTable(aID)
        if actInfo then
            local c = NS.CleanGarbage(actInfo.fullName)
            if not NS.HasText(c) then c = NS.CleanGarbage(actInfo.shortName) end
            if NS.HasText(c) then
                cat = c
                hasCat = true
            end
        end
    end

    if NS.IsSecret(name) then
        if hasCat then
            return cat, true, aID, ""
        end
        return "", false, aID, ""
    end

    name = NS.CleanGarbage(name)
    if not NS.HasText(name) then
        if hasCat then
            return cat, true, aID, ""
        end
        return "", false, nil, ""
    end

    if hasCat then
        return cat .. " : " .. name, true, aID, name
    end
    return name, false, aID, name
end

function NS.UpdateActiveTitle(newTitle, force)
    if not NS.HasText(newTitle) then return end
    if force or not NS.HasText(NS.ActiveTitleCache) then
        NS.ActiveTitleCache = newTitle
    end
end

function NS.GetGroupTitle()
    if NS.HasText(NS.ActiveTitleCache) then return NS.ActiveTitleCache end
    if C_LFGList and C_LFGList.HasActiveEntryInfo and C_LFGList.HasActiveEntryInfo() then
        local entry = C_LFGList.GetActiveEntryInfo()
        if entry then
            local fullTitle = NS.BuildLFGTitle(entry.name, entry.activityIDs, entry.activityID)
            if NS.HasText(fullTitle) then
                NS.ActiveTitleCache = fullTitle
                return fullTitle
            end
        end
    end
    return ""
end

function NS.PrintToggleMsg(optionName, isEnabled)
    local stateStr   = isEnabled and L.TOGGLE_ON_MSG or L.TOGGLE_OFF_MSG
    local colorStr   = isEnabled and "|cff88ff88" or "|cffff8888"
    local coloredSt  = colorStr .. stateStr .. "|r"
    print("|cff00ccff[SolaQoL]|r " .. string_format(L.TOGGLE_MSG_FMT, optionName, coloredSt))
end

-- Add a quick alias for ReloadUI
SLASH_RELOADUI_KOR1 = "/기"
SlashCmdList["RELOADUI_KOR"] = ReloadUI
