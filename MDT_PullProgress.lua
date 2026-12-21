local ADDON_NAME = ...
local MDT = MDT
local BATTLE_RES_SPELL_ID = 20484

local defaults = {
    enabled = true,
    locked = false,
    x = 300,
    y = 320,
    size = 64,
    texts = {
        top    = { enabled = true,  x = 0,  y = 4 },
        bottom = { enabled = true,  x = 0,  y = -4 },
        left   = { enabled = true,  x = -6, y = 0 },
        right  = { enabled = true,  x = 6,  y = 0 },
    },
    br = {
        enabled = true,
        locked = false,
        x = 420,
        y = 320,
        size = 48,
        cdY = -4,
        countX = -2,
        countY = 2,
    },
}

local db

-- 主进度框体
local frame = CreateFrame("Frame", "MDT_PullProgressFrame", UIParent)
frame:SetSize(64, 64)
frame:SetPoint("CENTER", UIParent, "CENTER", 300, 320)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetClampedToScreen(true)

local icon = frame:CreateTexture(nil, "ARTWORK")
icon:SetAllPoints(frame)
icon:SetTexture(525134)

local function CreateOuterText(parent, point, relativePoint, xOff, yOff, r, g, b, fontSize)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, fontSize or 18, "OUTLINE")
    fs:SetPoint(point, parent, relativePoint, xOff, yOff)
    fs:SetTextColor(r, g, b, 1)
    return fs
end

local topText    = CreateOuterText(frame, "BOTTOM", "TOP",    0,  4, 1.00, 0.97, 0.53, 18)
local bottomText = CreateOuterText(frame, "TOP",    "BOTTOM", 0, -4, 1.00, 0.05, 0.12, 18)
local rightText  = CreateOuterText(frame, "LEFT",   "RIGHT",  6,  0, 0.00, 1.00, 0.85, 18)
local leftText   = CreateOuterText(frame, "RIGHT",  "LEFT",  -6,  0, 0.15, 0.35, 1.00, 18)

-- 独立战复图标框体（对齐截图：图标 + 右下角层数 + 下方计时）
local brFrame = CreateFrame("Frame", "MDT_BattleResFrame", UIParent, "BackdropTemplate")
brFrame:SetSize(48, 48)
brFrame:SetPoint("CENTER", UIParent, "CENTER", 420, 320)
brFrame:SetMovable(true)
brFrame:EnableMouse(true)
brFrame:RegisterForDrag("LeftButton")
brFrame:SetClampedToScreen(true)
brFrame:SetBackdrop({
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
})
brFrame:SetBackdropBorderColor(0, 0, 0, 0.95)

local brIcon = brFrame:CreateTexture(nil, "ARTWORK")
brIcon:SetPoint("TOPLEFT", 1, -1)
brIcon:SetPoint("BOTTOMRIGHT", -1, 1)
brIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

local function GetBattleResTexture()
    if C_Spell and C_Spell.GetSpellTexture then
        local tex = C_Spell.GetSpellTexture(BATTLE_RES_SPELL_ID)
        if tex then return tex end
    end
    return 136080
end
brIcon:SetTexture(GetBattleResTexture())

local brCountText = CreateOuterText(brFrame, "BOTTOMRIGHT", "BOTTOMRIGHT", -2, 2, 1.0, 1.0, 1.0, 16)
local brCdText    = CreateOuterText(brFrame, "TOP",         "BOTTOM",      0, -4, 1.0, 1.0, 1.0, 20)

local function ApplyLayout()
    if not db then return end

    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", db.x, db.y)
    frame:SetSize(db.size, db.size)

    topText:ClearAllPoints()
    topText:SetPoint("BOTTOM", frame, "TOP", db.texts.top.x, db.texts.top.y)
    topText:SetShown(db.texts.top.enabled)

    bottomText:ClearAllPoints()
    bottomText:SetPoint("TOP", frame, "BOTTOM", db.texts.bottom.x, db.texts.bottom.y)
    bottomText:SetShown(db.texts.bottom.enabled)

    leftText:ClearAllPoints()
    leftText:SetPoint("RIGHT", frame, "LEFT", db.texts.left.x, db.texts.left.y)
    leftText:SetShown(db.texts.left.enabled)

    rightText:ClearAllPoints()
    rightText:SetPoint("LEFT", frame, "RIGHT", db.texts.right.x, db.texts.right.y)
    rightText:SetShown(db.texts.right.enabled)

    local br = db.br
    brFrame:ClearAllPoints()
    brFrame:SetPoint("CENTER", UIParent, "CENTER", br.x, br.y)
    brFrame:SetSize(br.size, br.size)

    brCountText:ClearAllPoints()
    brCountText:SetPoint("BOTTOMRIGHT", brFrame, "BOTTOMRIGHT", br.countX, br.countY)

    brCdText:ClearAllPoints()
    brCdText:SetPoint("TOP", brFrame, "BOTTOM", 0, br.cdY)
end

frame:SetScript("OnDragStart", function(self)
    if db and not db.locked then self:StartMoving() end
end)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if db then
        local _, _, _, x, y = self:GetPoint()
        db.x = math.floor((x or 0) + 0.5)
        db.y = math.floor((y or 0) + 0.5)
    end
end)

brFrame:SetScript("OnDragStart", function(self)
    if db and db.br and not db.br.locked then self:StartMoving() end
end)
brFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if db and db.br then
        local _, _, _, x, y = self:GetPoint()
        db.br.x = math.floor((x or 0) + 0.5)
        db.br.y = math.floor((y or 0) + 0.5)
    end
end)

local function GetCurrentProgress()
    local steps = select(3, C_Scenario.GetStepInfo())
    if not steps or steps <= 0 then return nil end

    local criteria = C_ScenarioInfo.GetCriteriaInfo(steps)
    if not criteria or not criteria.totalQuantity or criteria.totalQuantity <= 0 then return nil end

    local totalForces = criteria.totalQuantity
    local currentStr = criteria.quantityString or "0"
    local currentForces = tonumber((currentStr:gsub("%%", ""))) or 0
    local percent = (currentForces / totalForces) * 100
    if percent < 0 then percent = 0 end
    return percent, currentForces, totalForces
end

local function SafeGetNpcID(unit)
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or type(guid) ~= "string" then return nil end
    return tonumber((select(6, strsplit("-", guid))))
end

local function CalculateCombatPull(totalForces)
    if not MDT or not totalForces or totalForces <= 0 then return 0, 0 end

    local combatForces, activeEnemies = 0, 0
    local seen = {}
    for i = 1, 40 do
        local unit = "nameplate" .. i
        if UnitExists(unit) and not UnitIsDead(unit) and UnitCanAttack("player", unit) and UnitAffectingCombat(unit) then
            local ok, guid = pcall(UnitGUID, unit)
            if ok and type(guid) == "string" and not seen[guid] then
                seen[guid] = true
                local npcID = SafeGetNpcID(unit)
                if npcID then
                    local forces = MDT:GetEnemyForces(npcID)
                    if forces and forces > 0 then
                        combatForces = combatForces + forces
                        activeEnemies = activeEnemies + 1
                    end
                end
            end
        end
    end
    return (combatForces / totalForces) * 100, activeEnemies
end

local function GetBattleResInfo()
    if frame.testMode then
        return 1, 2, 585 -- 9:45 预览
    end
    if not C_Spell or not C_Spell.GetSpellCharges then return nil end
    local info = C_Spell.GetSpellCharges(BATTLE_RES_SPELL_ID)
    if not info then return nil end

    local charges = info.currentCharges or 0
    local maxCharges = info.maxCharges or 0
    local remain = 0
    if charges < maxCharges and info.cooldownStartTime and info.cooldownDuration and info.cooldownDuration > 0 then
        remain = math.max(0, (info.cooldownStartTime + info.cooldownDuration) - GetTime())
    end
    return charges, maxCharges, remain
end

local function UpdateBattleResDisplay()
    if not db or not db.enabled or not db.br or not db.br.enabled then
        brFrame:Hide()
        return
    end

    local inChallenge = C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive()
    if not inChallenge and not frame.testMode then
        brFrame:Hide()
        return
    end

    local charges, maxCharges, remain = GetBattleResInfo()
    if not charges then
        brFrame:Hide()
        return
    end

    brFrame:Show()
    brCountText:SetText(tostring(charges))

    if charges == 0 then
        brIcon:SetDesaturated(true)
        brCountText:SetTextColor(1.0, 0.30, 0.30, 1)
    else
        brIcon:SetDesaturated(false)
        brCountText:SetTextColor(1.0, 1.0, 1.0, 1)
    end

    if remain and remain > 0 then
        brCdText:Show()
        brCdText:SetText(string.format("%d:%02d", math.floor(remain / 60), math.floor(remain % 60)))
    else
        brCdText:Hide()
    end
end

local function UpdateDisplay()
    if not db or not db.enabled then
        frame:Hide()
        brFrame:Hide()
        return
    end

    ApplyLayout()
    UpdateBattleResDisplay()

    local inChallenge = C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive()
    if not inChallenge and not frame.testMode then
        frame:Hide()
        return
    end

    frame:Show()

    if frame.testMode then
        topText:SetText("1.75%")
        bottomText:SetText("8.22%")
        rightText:SetText("9.97%")
        leftText:SetText("6")
        return
    end

    local currentPercent, currentForces, totalForces = GetCurrentProgress()
    if not currentPercent then return end

    local combatPercent, activeEnemies = 0, 0
    if currentForces < totalForces and InCombatLockdown() then
        combatPercent, activeEnemies = CalculateCombatPull(totalForces)
    end

    topText:SetText(string.format("%.2f%%", currentPercent))
    bottomText:SetText(string.format("%.2f%%", combatPercent))
    rightText:SetText(string.format("%.2f%%", currentPercent + combatPercent))
    leftText:SetText(tostring(activeEnemies))
end

local settingsCategory
local function CreateOptionsPanel()
    local scrollFrame = CreateFrame("ScrollFrame", "MDT_PullProgressScrollFrame", UIParent, "UIPanelScrollFrameTemplate")
    scrollFrame.name = "MDT Pull Progress"

    local panel = CreateFrame("Frame", "MDT_PullProgressOptionsPanel", scrollFrame)
    panel:SetSize(600, 760)
    scrollFrame:SetScrollChild(panel)

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("MDT Pull Progress (M+进度增强)")

    local function MakeCheck(label, x, y, getter, setter)
        local cb = CreateFrame("CheckButton", nil, panel, "InterfaceOptionsCheckButtonTemplate")
        cb:SetPoint("TOPLEFT", x, y)
        cb.Text:SetText(label)
        cb:SetScript("OnShow", function(self) self:SetChecked(getter()) end)
        cb:SetScript("OnClick", function(self)
            setter(self:GetChecked())
            UpdateDisplay()
        end)
        return cb
    end

    local function MakeSlider(label, x, y, minVal, maxVal, step, getter, setter)
        local s = CreateFrame("Slider", nil, panel, "OptionsSliderTemplate")
        s:SetPoint("TOPLEFT", x, y)
        s:SetWidth(190)
        s:SetMinMaxValues(minVal, maxVal)
        s:SetValueStep(step)
        s:SetObeyStepOnDrag(true)
        s.Low:SetText(tostring(minVal))
        s.High:SetText(tostring(maxVal))

        local function RefreshText(val)
            s.Text:SetText(string.format("%s: %d", label, val))
        end

        s:SetScript("OnShow", function(self)
            local v = getter()
            self:SetValue(v)
            RefreshText(v)
        end)
        s:SetScript("OnValueChanged", function(self, value)
            value = math.floor(value + 0.5)
            setter(value)
            RefreshText(value)
            UpdateDisplay()
        end)
        return s
    end

    -- 主进度设置
    MakeCheck("启用插件监控", 16, -50, function() return db.enabled end, function(v) db.enabled = v end)
    MakeCheck("锁定进度框体", 170, -50, function() return db.locked end, function(v) db.locked = v end)
    MakeCheck("测试预览模式", 320, -50, function() return frame.testMode end, function(v) frame.testMode = v end)

    MakeSlider("进度 X 坐标", 16, -105, -900, 900, 1, function() return db.x end, function(v) db.x = v end)
    MakeSlider("进度 Y 坐标", 230, -105, -600, 600, 1, function() return db.y end, function(v) db.y = v end)
    MakeSlider("进度图标大小", 444, -105, 32, 128, 2, function() return db.size end, function(v) db.size = v end)

    local dirs = {
        { key = "top",    label = "上(当前进度)", y = -165 },
        { key = "bottom", label = "下(战斗预估)", y = -225 },
        { key = "left",   label = "左(活跃敌人)", y = -285 },
        { key = "right",  label = "右(预估总进度)", y = -345 },
    }
    for _, d in ipairs(dirs) do
        MakeCheck(d.label, 16, d.y, function() return db.texts[d.key].enabled end, function(v) db.texts[d.key].enabled = v end)
        MakeSlider(d.label .. " X", 180, d.y + 8, -80, 80, 1, function() return db.texts[d.key].x end, function(v) db.texts[d.key].x = v end)
        MakeSlider(d.label .. " Y", 400, d.y + 8, -80, 80, 1, function() return db.texts[d.key].y end, function(v) db.texts[d.key].y = v end)
    end

    -- 独立战复图标设置
    local brTitle = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    brTitle:SetPoint("TOPLEFT", 16, -420)
    brTitle:SetText("独立战复图标设置")

    MakeCheck("启用战复图标", 16, -455, function() return db.br.enabled end, function(v) db.br.enabled = v end)
    MakeCheck("锁定战复图标", 170, -455, function() return db.br.locked end, function(v) db.br.locked = v end)

    MakeSlider("战复 X 坐标", 16, -510, -900, 900, 1, function() return db.br.x end, function(v) db.br.x = v end)
    MakeSlider("战复 Y 坐标", 230, -510, -600, 600, 1, function() return db.br.y end, function(v) db.br.y = v end)
    MakeSlider("战复图标大小", 444, -510, 24, 128, 2, function() return db.br.size end, function(v) db.br.size = v end)

    MakeSlider("计时 Y 偏移", 16, -575, -80, 40, 1, function() return db.br.cdY end, function(v) db.br.cdY = v end)
    MakeSlider("层数 X 偏移", 230, -575, -40, 40, 1, function() return db.br.countX end, function(v) db.br.countX = v end)
    MakeSlider("层数 Y 偏移", 444, -575, -40, 40, 1, function() return db.br.countY end, function(v) db.br.countY = v end)

    scrollFrame.OnCommit = function() ApplyLayout(); UpdateDisplay() end
    scrollFrame.OnDefault = function()
        db = CopyTable(defaults)
        MDT_PullProgressDB = db
        ApplyLayout()
        UpdateDisplay()
    end

    if Settings and Settings.RegisterCanvasLayoutCategory then
        settingsCategory = Settings.RegisterCanvasLayoutCategory(scrollFrame, scrollFrame.name)
        Settings.RegisterAddOnCategory(settingsCategory)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(scrollFrame)
    end
end

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("CHALLENGE_MODE_START")
frame:RegisterEvent("CHALLENGE_MODE_COMPLETED")
frame:RegisterEvent("SCENARIO_CRITERIA_UPDATE")
frame:RegisterEvent("SCENARIO_POI_UPDATE")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
frame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
frame:RegisterEvent("SPELL_UPDATE_CHARGES")
frame:RegisterEvent("SPELL_UPDATE_COOLDOWN")

local elapsed = 0
frame:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed >= 0.25 then
        elapsed = 0
        if frame:IsShown() or brFrame:IsShown() or frame.testMode then
            UpdateBattleResDisplay()
            if InCombatLockdown() or frame.testMode then
                UpdateDisplay()
            end
        end
    end
end)

local function DeepMergeDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            DeepMergeDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        MDT_PullProgressDB = MDT_PullProgressDB or {}
        DeepMergeDefaults(MDT_PullProgressDB, defaults)
        db = MDT_PullProgressDB
        CreateOptionsPanel()
        ApplyLayout()
        UpdateDisplay()
    elseif event == "SPELL_UPDATE_CHARGES" or event == "SPELL_UPDATE_COOLDOWN" then
        UpdateBattleResDisplay()
    else
        UpdateDisplay()
    end
end)

SLASH_MDTPULLPROGRESS1 = "/mdtpp"
SlashCmdList["MDTPULLPROGRESS"] = function(msg)
    msg = (msg or ""):lower():trim()
    if msg == "test" then
        frame.testMode = not frame.testMode
        UpdateDisplay()
    elseif msg == "lock" then
        db.locked = not db.locked
    elseif msg == "br" then
        db.br.enabled = not db.br.enabled
        UpdateBattleResDisplay()
    elseif msg == "brlock" then
        db.br.locked = not db.br.locked
    elseif msg == "config" or msg == "opt" then
        if Settings and Settings.OpenToCategory and settingsCategory then
            Settings.OpenToCategory(settingsCategory:GetID())
        end
    else
        print("|cff00ffd8MDT Pull Progress:|r /mdtpp test | lock | br | brlock | config")
    end
end