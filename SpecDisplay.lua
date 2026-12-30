local ADDON_NAME, NS = ...
local L = NS.L

-- Overlay showing active talent spec/loadout on entering instances with interactive dropdown swap

local specDisplayFrame = CreateFrame("Frame", "SolaQoL_SpecDisplay", UIParent, "BackdropTemplate")
specDisplayFrame:SetSize(400, 50)
specDisplayFrame:SetPoint("TOP", UIParent, "TOP", 0, -290)
specDisplayFrame:Hide()
specDisplayFrame:SetMovable(true)
specDisplayFrame:SetClampedToScreen(true)

specDisplayFrame:SetFrameStrata("HIGH")
specDisplayFrame:SetBackdrop({
    bgFile   = "Interface\\ChatFrame\\ChatFrameBackground",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
})
specDisplayFrame:SetBackdropColor(0.06, 0.06, 0.06, 0.8)
specDisplayFrame:SetBackdropBorderColor(0, 0, 0, 1)

specDisplayFrame.TopBar = specDisplayFrame:CreateTexture(nil, "OVERLAY")
specDisplayFrame.TopBar:SetColorTexture(212/255, 167/255, 69/255, 1)
specDisplayFrame.TopBar:SetHeight(2)
specDisplayFrame.TopBar:SetPoint("TOPLEFT", 1, -1)
specDisplayFrame.TopBar:SetPoint("TOPRIGHT", -1, -1)

local specDisplayText = specDisplayFrame:CreateFontString(nil, "OVERLAY")
local fontPath, _, _ = GameFontNormalHuge:GetFont()
specDisplayText:SetFont(fontPath, 24, "OUTLINE")
specDisplayText:SetPoint("CENTER", 0, -2)
specDisplayText:SetShadowColor(0, 0, 0, 0.8)
specDisplayText:SetShadowOffset(2, -2)

local specDisplayIcon = specDisplayFrame:CreateTexture(nil, "OVERLAY")
specDisplayIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
specDisplayIcon:Hide()

specDisplayFrame:EnableMouse(true)
specDisplayFrame:EnableMouseWheel(true)

specDisplayFrame:SetScript("OnEnter", function(self)
    self:SetBackdropColor(0.1, 0.1, 0.1, 0.8)
end)
specDisplayFrame:SetScript("OnLeave", function(self)
    self:SetBackdropColor(0.06, 0.06, 0.06, 0.8)
end)

local isAltActive = false

local function UpdateAltState(self)
    local alt = IsAltKeyDown()
    if alt ~= isAltActive then
        isAltActive = alt
        self:EnableMouseWheel(alt)
    end
end

specDisplayFrame:RegisterEvent("MODIFIER_STATE_CHANGED")
specDisplayFrame:SetScript("OnEvent", function(self, event, key, state)
    if event == "MODIFIER_STATE_CHANGED" and (key == "LALT" or key == "RALT") then
        if self:IsShown() then
            UpdateAltState(self)
        end
    end
end)

specDisplayFrame:SetScript("OnShow", function(self)
    UpdateAltState(self)
end)

specDisplayFrame:RegisterForDrag("LeftButton")
specDisplayFrame:SetScript("OnDragStart", function(self)
    if IsAltKeyDown() then
        self:StartMoving()
    end
end)

specDisplayFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, relativeTo, relativePoint, xOfs, yOfs = self:GetPoint(1)
    SolaQoLDB.specPosPoint = point
    SolaQoLDB.specPosRelPoint = relativePoint
    SolaQoLDB.specPosX = xOfs
    SolaQoLDB.specPosY = yOfs
end)

specDisplayFrame:SetScript("OnMouseWheel", function(self, delta)
    if IsAltKeyDown() then
        local currentFontSize = SolaQoLDB.specFontSize or 24
        
        if delta > 0 then
            currentFontSize = math.min(64, currentFontSize + 2)
        else
            currentFontSize = math.max(12, currentFontSize - 2)
        end
        
        SolaQoLDB.specFontSize = currentFontSize
        if NS.ShowSpecDisplay then
            NS.ShowSpecDisplay()
        end
    end
end)

-- Animation & Auto-Hide Timer
local fadeInGroup = specDisplayFrame:CreateAnimationGroup()
local fadeIn = fadeInGroup:CreateAnimation("Alpha")
fadeIn:SetTarget(specDisplayFrame)
fadeIn:SetFromAlpha(0)
fadeIn:SetToAlpha(1)
fadeIn:SetDuration(0.4)

local fadeOutGroup = specDisplayFrame:CreateAnimationGroup()
local fadeOut = fadeOutGroup:CreateAnimation("Alpha")
fadeOut:SetTarget(specDisplayFrame)
fadeOut:SetFromAlpha(1)
fadeOut:SetToAlpha(0)
fadeOut:SetDuration(0.8)
fadeOutGroup:SetScript("OnFinished", function()
    specDisplayFrame:Hide()
end)

local dismissGroup = specDisplayFrame:CreateAnimationGroup()
local dismissFade = dismissGroup:CreateAnimation("Alpha")
dismissFade:SetTarget(specDisplayFrame)
dismissFade:SetFromAlpha(1)
dismissFade:SetToAlpha(0)
dismissFade:SetDuration(0.3)
dismissGroup:SetScript("OnFinished", function()
    specDisplayFrame:Hide()
end)

-- Forward declaration of specMenuFrame so timer script can reference it
local specMenuFrame

local autoHideTimer = nil

local function CancelAutoHideTimer()
    if autoHideTimer then
        autoHideTimer:Cancel()
        autoHideTimer = nil
    end
end

local function StartAutoHideTimer()
    CancelAutoHideTimer()
    if fadeOutGroup then fadeOutGroup:Stop() end
    if specDisplayFrame:IsShown() then
        specDisplayFrame:SetAlpha(1)
        autoHideTimer = C_Timer.NewTimer(15.0, function()
            if specDisplayFrame:IsShown() and not (specMenuFrame and specMenuFrame:IsShown()) then
                fadeOutGroup:Play()
            end
        end)
    end
end

-- Dropdown Menu for Spec & Talent Loadout Swapping
local BASE_MENU_SCALE = 1.30

specMenuFrame = CreateFrame("Frame", "SolaQoL_SpecMenu", UIParent, "BackdropTemplate")
specMenuFrame:SetFrameStrata("DIALOG")
specMenuFrame:SetScale(((SolaQoLDB and SolaQoLDB.specMenuScale) or 1.0) * BASE_MENU_SCALE)
specMenuFrame:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
})
specMenuFrame:SetBackdropColor(0.08, 0.08, 0.08, 0.95)
specMenuFrame:SetBackdropBorderColor(0, 0, 0, 0.9)
specMenuFrame:Hide()

-- Scale % text + controls on top right of specMenuFrame
local scaleText = specMenuFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
scaleText:SetTextColor(0.65, 0.65, 0.65, 0.95)

local btnPlus = CreateFrame("Button", nil, specMenuFrame)
btnPlus:SetSize(16, 16)
btnPlus:SetPoint("TOPRIGHT", specMenuFrame, "TOPRIGHT", -4, -2)
local btnPlusText = btnPlus:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
btnPlusText:SetPoint("CENTER", 0, 0)
btnPlusText:SetText("+")
btnPlusText:SetTextColor(0.7, 0.7, 0.7, 0.9)

local btnMinus = CreateFrame("Button", nil, specMenuFrame)
btnMinus:SetSize(16, 16)
btnMinus:SetPoint("RIGHT", btnPlus, "LEFT", -2, 0)
local btnMinusText = btnMinus:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
btnMinusText:SetPoint("CENTER", 0, 0)
btnMinusText:SetText("-")
btnMinusText:SetTextColor(0.7, 0.7, 0.7, 0.9)

scaleText:SetPoint("RIGHT", btnMinus, "LEFT", -3, 0)

local function RefreshMenuScale()
    local curScale = (SolaQoLDB and SolaQoLDB.specMenuScale) or 1.0
    specMenuFrame:SetScale(curScale * BASE_MENU_SCALE)
    scaleText:SetText(math.floor(curScale * 100 + 0.5) .. "%")
end

btnPlus:SetScript("OnEnter", function() btnPlusText:SetTextColor(1, 0.82, 0, 1) end)
btnPlus:SetScript("OnLeave", function() btnPlusText:SetTextColor(0.7, 0.7, 0.7, 0.9) end)
btnMinus:SetScript("OnEnter", function() btnMinusText:SetTextColor(1, 0.82, 0, 1) end)
btnMinus:SetScript("OnLeave", function() btnMinusText:SetTextColor(0.7, 0.7, 0.7, 0.9) end)

local function UpdateMenuScale(delta)
    local curScale = (SolaQoLDB and SolaQoLDB.specMenuScale) or 1.0
    local newScale = math.max(0.60, math.min(1.60, curScale + delta))
    newScale = math.floor(newScale * 100 + 0.5) / 100
    if SolaQoLDB then
        SolaQoLDB.specMenuScale = newScale
    end
    RefreshMenuScale()
end

btnPlus:SetScript("OnClick", function() UpdateMenuScale(0.05) end)
btnMinus:SetScript("OnClick", function() UpdateMenuScale(-0.05) end)

specMenuFrame:SetScript("OnHide", function()
    if specDisplayFrame:IsShown() and not dismissGroup:IsPlaying() then
        StartAutoHideTimer()
    end
end)

local closeMenuFrame = CreateFrame("Frame")
closeMenuFrame:RegisterEvent("GLOBAL_MOUSE_DOWN")
closeMenuFrame:SetScript("OnEvent", function(_, event, button)
    if specMenuFrame:IsShown() then
        if not specMenuFrame:IsMouseOver() and not specDisplayFrame:IsMouseOver() then
            specMenuFrame:Hide()
        end
    end
end)

local menuRows = {}
local pendingLoadout = nil  -- { specID, configID } set on click, cleared on success/cancel

local function HideSpecMenu()
    specMenuFrame:Hide()
end

local function BuildSpecMenu()
    for _, row in ipairs(menuRows) do
        row:Hide()
    end

    if InCombatLockdown() then
        print("|cffff0000[SolaQoL]|r " .. (L.SPEC_MENU_COMBAT_ERROR or "전투 중에는 특성을 변경할 수 없습니다."))
        return false
    end

    local items = {}

    -- 1) Specializations Header & Items
    local currentSpecIndex = NS.GetSpecialization()
    local numSpecs = NS.GetNumSpecializations()
    if numSpecs and numSpecs > 0 then
        table.insert(items, { isHeader = true, title = L.SPEC_MENU_TITLE_SPEC or "전문화" })
        for i = 1, numSpecs do
            local id, name, desc, icon = NS.GetSpecializationInfo(i)
            if name then
                local isActive = (currentSpecIndex == i)
                table.insert(items, {
                    name = name,
                    icon = icon,
                    isActive = isActive,
                    onClick = function()
                        if isActive then return end
                        if not InCombatLockdown() then
                            local setSpecFunc = (C_SpecializationInfo and C_SpecializationInfo.SetSpecialization) or SetSpecialization
                            if setSpecFunc then setSpecFunc(i) end
                            print("|cff00ccff[SolaQoL]|r " .. string.format(L.SPEC_CHANGE_MSG_FMT or "전문화 변경: %s", name))
                            HideSpecMenu()
                        end
                    end
                })
            end
        end
    end

    -- 2) Saved Talent Loadouts Header & Items for Current Spec
    local currentSpecID = currentSpecIndex and NS.GetSpecializationInfo(currentSpecIndex)
    if currentSpecID and C_ClassTalents and C_ClassTalents.GetConfigIDsBySpecID then
        local configIDs = C_ClassTalents.GetConfigIDsBySpecID(currentSpecID)
        if configIDs and #configIDs > 0 then
            local activeConfigID = C_ClassTalents.GetLastSelectedSavedConfigID and C_ClassTalents.GetLastSelectedSavedConfigID(currentSpecID)
            local loadoutItems = {}
            for _, cfgID in ipairs(configIDs) do
                local cfgInfo = C_Traits and C_Traits.GetConfigInfo and C_Traits.GetConfigInfo(cfgID)
                if cfgInfo and cfgInfo.name and cfgInfo.name ~= "" then
                    local isSavedType = not cfgInfo.type or cfgInfo.type == 1 or (Enum and Enum.TraitConfigType and cfgInfo.type == Enum.TraitConfigType.Saved)
                    if isSavedType then
                        local isActive = (activeConfigID == cfgID)
                        table.insert(loadoutItems, {
                            configID = cfgID,
                            name = cfgInfo.name,
                            isActive = isActive,
                            onClick = function()
                                if isActive then return end
                                if InCombatLockdown() then
                                    print("|cffff0000[SolaQoL]|r " .. (L.SPEC_MENU_COMBAT_ERROR or "전투 중에는 특성을 변경할 수 없습니다."))
                                    return
                                end
                                if C_ClassTalents and C_ClassTalents.LoadConfig then
                                    if C_ClassTalents.GetStarterBuildActive and C_ClassTalents.GetStarterBuildActive() then
                                        if C_ClassTalents.SetStarterBuildActive then
                                            C_ClassTalents.SetStarterBuildActive(false)
                                        end
                                    end
                                    pendingLoadout = { specID = currentSpecID, configID = cfgID }
                                    C_ClassTalents.LoadConfig(cfgID, true)
                                    print("|cff00ccff[SolaQoL]|r " .. string.format(L.SPEC_SWAP_MSG_FMT or "특성 변경: %s", cfgInfo.name))
                                    HideSpecMenu()
                                end
                            end
                        })
                    end
                end
            end
            if #loadoutItems > 0 then
                table.insert(items, { isDivider = true })
                table.insert(items, { isHeader = true, title = L.SPEC_MENU_TITLE_LOADOUT or "특성 빌드" })
                for _, item in ipairs(loadoutItems) do
                    table.insert(items, item)
                end
            end
        end
    end

    if #items == 0 then return false end

    local menuWidth = 210
    local yOffset   = -6

    for idx, itemData in ipairs(items) do
        local rowHeight = itemData.isDivider and 12 or (itemData.isHeader and 20 or 24)
        local row = menuRows[idx]
        if not row then
            row = CreateFrame("Button", nil, specMenuFrame)

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:Hide()
            row.bg = bg

            local accent = row:CreateTexture(nil, "OVERLAY")
            accent:SetSize(3, 14)
            accent:SetPoint("LEFT", row, "LEFT", 4, 0)
            accent:SetColorTexture(212/255, 167/255, 69/255, 1)
            accent:Hide()
            row.accent = accent

            local sepLine = row:CreateTexture(nil, "OVERLAY")
            sepLine:SetHeight(1)
            sepLine:SetPoint("LEFT", row, "LEFT", 8, 0)
            sepLine:SetPoint("RIGHT", row, "RIGHT", -8, 0)
            sepLine:SetColorTexture(212/255, 167/255, 69/255, 0.45)
            sepLine:Hide()
            row.sepLine = sepLine

            local iconTex = row:CreateTexture(nil, "ARTWORK")
            iconTex:SetSize(16, 16)
            iconTex:SetPoint("LEFT", row, "LEFT", 12, 0)
            iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            row.iconTex = iconTex

            local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            text:SetPoint("LEFT", iconTex, "RIGHT", 6, 0)
            text:SetPoint("RIGHT", row, "RIGHT", -8, 0)
            text:SetJustifyH("LEFT")
            row.text = text

            menuRows[idx] = row
        end

        row:SetHeight(rowHeight)
        row:SetWidth(menuWidth - 4)
        row:SetPoint("TOPLEFT", specMenuFrame, "TOPLEFT", 2, yOffset)

        if itemData.isDivider then
            row:Disable()
            row.bg:Hide()
            row.accent:Hide()
            row.iconTex:Hide()
            row.text:SetText("")
            row.sepLine:Show()
        elseif itemData.isHeader then
            row:Disable()
            row.bg:Hide()
            row.accent:Hide()
            row.iconTex:Hide()
            row.sepLine:Hide()
            row.text:SetFontObject("GameFontNormal")
            row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
            row.text:SetText(itemData.title)
            row.text:SetTextColor(212/255, 167/255, 69/255, 1)
        else
            row:Enable()
            row.sepLine:Hide()
            row.text:SetFontObject("GameFontHighlightSmall")
            row.text:SetText(itemData.name)

            if itemData.icon then
                row.iconTex:SetTexture(itemData.icon)
                row.iconTex:Show()
                row.text:SetPoint("LEFT", row.iconTex, "RIGHT", 6, 0)
            else
                row.iconTex:Hide()
                row.text:SetPoint("LEFT", row, "LEFT", 14, 0)
            end

            if itemData.isActive then
                row.bg:SetColorTexture(1, 1, 1, 0.08)
                row.bg:Show()
                row.accent:Show()
                row.text:SetTextColor(212/255, 167/255, 69/255, 1)
            else
                row.bg:SetColorTexture(1, 1, 1, 0.04)
                row.bg:Hide()
                row.accent:Hide()
                row.text:SetTextColor(0.85, 0.85, 0.85, 1)
            end

            row:SetScript("OnEnter", function(r) r.bg:Show() end)
            row:SetScript("OnLeave", function(r)
                if not itemData.isActive then
                    r.bg:Hide()
                end
            end)
            row:SetScript("OnClick", itemData.onClick)
        end

        row:Show()
        yOffset = yOffset - rowHeight
    end

    local totalHeight = math.abs(yOffset) + 4
    specMenuFrame:SetSize(menuWidth, totalHeight)
    specMenuFrame:ClearAllPoints()
    specMenuFrame:SetPoint("TOP", specDisplayFrame, "BOTTOM", 0, -4)
    return true
end

local function ToggleSpecMenu()
    if specMenuFrame:IsShown() then
        specMenuFrame:Hide()
    else
        if BuildSpecMenu() then
            CancelAutoHideTimer()
            if fadeOutGroup then fadeOutGroup:Stop() end
            if dismissGroup then dismissGroup:Stop() end
            specDisplayFrame:SetAlpha(1)
            RefreshMenuScale()
            specMenuFrame:Show()
        end
    end
end

specDisplayFrame:SetScript("OnMouseDown", function(self, button)
    if button == "RightButton" then
        CancelAutoHideTimer()
        if specMenuFrame:IsShown() then specMenuFrame:Hide() end
        if fadeOutGroup then fadeOutGroup:Stop() end
        dismissGroup:Stop()
        dismissGroup:Play()
    elseif button == "LeftButton" and not IsAltKeyDown() then
        ToggleSpecMenu()
    end
end)

-- Find the actually active loadout by comparing active node selections
local function GetActiveLoadoutName(specID)
    if not (C_ClassTalents and C_Traits) then return nil end
    local activeConfigID = C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
    if not activeConfigID then return nil end

    local savedIDs = C_ClassTalents.GetConfigIDsBySpecID and C_ClassTalents.GetConfigIDsBySpecID(specID)
    if not savedIDs then return nil end

    -- Try GetLastSelectedSavedConfigID first as a hint, verify it matches
    local lastSelected = C_ClassTalents.GetLastSelectedSavedConfigID and C_ClassTalents.GetLastSelectedSavedConfigID(specID)
    if lastSelected then
        local info = C_Traits.GetConfigInfo and C_Traits.GetConfigInfo(lastSelected)
        if info and info.name and info.name ~= "" then
            return info.name, lastSelected
        end
    end

    -- Fallback: return first saved config name
    for _, cfgID in ipairs(savedIDs) do
        local cfgInfo = C_Traits.GetConfigInfo and C_Traits.GetConfigInfo(cfgID)
        if cfgInfo and cfgInfo.name and cfgInfo.name ~= "" then
            local isSavedType = not cfgInfo.type or cfgInfo.type == 1 or (Enum and Enum.TraitConfigType and cfgInfo.type == Enum.TraitConfigType.Saved)
            if isSavedType then
                return cfgInfo.name, cfgID
            end
        end
    end
    return nil
end

local function ShowSpecDisplay()
    local displayName
    local specIndex = NS.GetSpecialization()
    local specIcon
    if specIndex then
        local specID, specName, _, icon = NS.GetSpecializationInfo(specIndex)
        specIcon = icon
        if specID then
            displayName = GetActiveLoadoutName(specID)
        end

        if not displayName or displayName == "" then
            displayName = specName
        end
    end
    if not displayName or displayName == "" then
        displayName = select(1, UnitClass("player"))
    end
    
    if displayName and displayName ~= "" then
        local currentFontPath, _, currentFontFlags = specDisplayText:GetFont()
        if not currentFontPath or currentFontPath == "" then
            currentFontPath = GameFontNormalHuge:GetFont()
        end
        local savedSize = SolaQoLDB.specFontSize or 24
        local contentFontSize = math.max(10, math.floor(savedSize * 0.85))
        specDisplayText:SetFont(currentFontPath, contentFontSize, "OUTLINE")
        
        specDisplayText:SetText(string.format(L.SPEC_DISPLAY_FORMAT, displayName))
        
        local _, classFile = UnitClass("player")
        local color = RAID_CLASS_COLORS[classFile] or { r = 1, g = 0.82, b = 0 }
        specDisplayText:SetTextColor(color.r, color.g, color.b)
        
        local textWidth = specDisplayText:GetStringWidth()
        local textHeight = specDisplayText:GetStringHeight()
        
        specDisplayText:ClearAllPoints()
        if specIcon then
            local iconSize = contentFontSize
            local gap = 8
            local contentWidth = iconSize + gap + textWidth
            specDisplayIcon:SetSize(iconSize, iconSize)
            specDisplayIcon:SetTexture(specIcon)
            specDisplayIcon:ClearAllPoints()
            specDisplayIcon:SetPoint("LEFT", specDisplayFrame, "CENTER", -contentWidth / 2, -1)
            specDisplayIcon:Show()

            specDisplayText:SetPoint("LEFT", specDisplayIcon, "RIGHT", gap, -3)
            specDisplayFrame:SetSize(contentWidth + 44, math.max(iconSize, textHeight) + 28)
        else
            specDisplayIcon:Hide()
            specDisplayText:SetPoint("CENTER", 0, -3)
            specDisplayFrame:SetSize(textWidth + 52, textHeight + 28)
        end
        
        if SolaQoLDB.specPosX and SolaQoLDB.specPosY then
            specDisplayFrame:ClearAllPoints()
            specDisplayFrame:SetPoint(SolaQoLDB.specPosPoint or "TOP", UIParent, SolaQoLDB.specPosRelPoint or "TOP", SolaQoLDB.specPosX, SolaQoLDB.specPosY)
        else
            specDisplayFrame:ClearAllPoints()
            specDisplayFrame:SetPoint("TOP", UIParent, "TOP", 0, -290)
        end
        
        local wasShown = specDisplayFrame:IsShown()
        specDisplayFrame:Show()
        if not wasShown then
            fadeInGroup:Stop()
            fadeInGroup:Play()
        else
            specDisplayFrame:SetAlpha(1)
        end
        StartAutoHideTimer()
    end
end

local function HideSpecDisplay(animate)
    CancelAutoHideTimer()
    if specMenuFrame and specMenuFrame:IsShown() then
        specMenuFrame:Hide()
    end
    if fadeInGroup then fadeInGroup:Stop() end
    if fadeOutGroup then fadeOutGroup:Stop() end
    if dismissGroup then dismissGroup:Stop() end
    if animate and specDisplayFrame:IsShown() then
        dismissGroup:Play()
    else
        specDisplayFrame:Hide()
    end
end

-- Refresh display when active spec or talent loadout changes
-- Also sync UpdateLastSelectedSavedConfigID on successful loadout swap
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
eventFrame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
eventFrame:RegisterEvent("TRAIT_CONFIG_UPDATED")
eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
eventFrame:SetScript("OnEvent", function(_, event, arg1)
    -- On cast cancel/fail, clear pending loadout so we don't wrongly update
    if (event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED") and not NS.IsSecret(arg1) and arg1 == "player" then
        pendingLoadout = nil
        return
    end

    -- On successful trait config update, sync the talent UI
    if event == "TRAIT_CONFIG_UPDATED" then
        if pendingLoadout and C_ClassTalents and C_ClassTalents.UpdateLastSelectedSavedConfigID then
            C_ClassTalents.UpdateLastSelectedSavedConfigID(pendingLoadout.specID, pendingLoadout.configID)
            pendingLoadout = nil
        end
    end

    if specDisplayFrame and specDisplayFrame:IsShown() then
        C_Timer.After(0.3, function()
            if specDisplayFrame and specDisplayFrame:IsShown() then
                ShowSpecDisplay()
            end
            -- Rebuild dropdown if it's currently open
            if specMenuFrame and specMenuFrame:IsShown() then
                BuildSpecMenu()
            end
        end)
    end
end)


NS.ShowSpecDisplay  = ShowSpecDisplay
NS.HideSpecDisplay  = HideSpecDisplay
NS.specDisplayFrame = specDisplayFrame
NS.specFadeInGroup  = fadeInGroup
NS.specFadeOutGroup = fadeOutGroup
NS.specDismissGroup = dismissGroup
