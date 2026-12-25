local ADDON_NAME = ...
local MDT = MDT
local BATTLE_RES_SPELL_ID = 20484
local PULL_STALE_SECONDS = 25
local COMBAT_CLEAR_DELAY = 1.5
local UPDATE_INTERVAL = 0.25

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
local layoutDirty = true

-- 波次缓存：[guid] = { npcID = number, forces = number, dead = boolean, lastSeen = number }
local pullEnemies = {}
local npcForcesCache = {}
local lastCriteriaForces = nil
local combatEndTimer = 0
local pendingCombatClear = false
local settingsCategory

local optionRefreshCallbacks = {}
local function NotifyOptionsRefresh()
    for _, fn in ipairs(optionRefreshCallbacks) do
        pcall(fn)
    end
end

local function MarkLayoutDirty()
    layoutDirty = true
end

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

-- 独立战复图标框体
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

local function ApplyLayout(force)
    if not db then return end
    if not force and not layoutDirty then return end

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

    layoutDirty = false
end

local function SaveFrameCenterOffset(targetFrame, targetDb)
    if not targetDb then return end
    local fx, fy = targetFrame:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if fx and fy and ux and uy then
        targetDb.x = math.floor((fx - ux) + 0.5)
        targetDb.y = math.floor((fy - uy) + 0.5)
    end
    MarkLayoutDirty()
    ApplyLayout(true)
    NotifyOptionsRefresh()
end

frame:SetScript("OnDragStart", function(self)
    if db and not db.locked then self:StartMoving() end
end)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SaveFrameCenterOffset(self, db)
end)

brFrame:SetScript("OnDragStart", function(self)
    if db and db.br and not db.br.locked then self:StartMoving() end
end)
brFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if db then SaveFrameCenterOffset(self, db.br) end
end)

local function SafeGUID(unit)
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or type(guid) ~= "string" then return nil end
    local okSplit, unitType, _, _, _, _, npcIDStr = pcall(strsplit, "-", guid)
    if not okSplit or not unitType then return nil end
    if unitType ~= "Creature" and unitType ~= "Vehicle" then return nil end
    return guid, tonumber(npcIDStr)
end

local function GetEnemyForcesSafe(npcID)
    if not npcID or npcID <= 0 then return 0 end
    if npcForcesCache[npcID] ~= nil then
        return npcForcesCache[npcID]
    end

    local forces = 0
    if MDT then
        if type(MDT.GetEnemyForces) == "function" then
            local ok, res = pcall(MDT.GetEnemyForces, MDT, npcID)
            if ok and type(res) == "number" and res > 0 then
                forces = res
            end
        end
        if forces == 0 and MDT.dungeonEnemies and MDT.zoneIdToDungeonIdx and C_ChallengeMode and C_ChallengeMode.GetActiveChallengeMapID then
            local mapID = C_ChallengeMode.GetActiveChallengeMapID()
            local dungeonIdx = mapID and MDT.zoneIdToDungeonIdx[mapID]
            local enemies = dungeonIdx and MDT.dungeonEnemies[dungeonIdx]
            if type(enemies) == "table" then
                for _, enemy in pairs(enemies) do
                    if enemy and enemy.id == npcID and type(enemy.count) == "number" and enemy.count > 0 then
                        forces = enemy.count
                        break
                    end
                end
            end
        end
    end

    npcForcesCache[npcID] = forces
    return forces
end

local function ParseQuantity(criteria, totalForces)
    if type(criteria.quantity) == "number" and criteria.quantity >= 0 and criteria.quantity <= totalForces then
        return criteria.quantity
    end
    local str = criteria.quantityString
    if type(str) ~= "string" then return 0 end
    local numStr = str:match("([%d%.]+)")
    local val = tonumber(numStr) or 0
    if str:find("%%") and totalForces > 0 then
        return (val / 100) * totalForces
    end
    return val
end

local function GetCurrentProgress()
    if not C_Scenario or not C_Scenario.GetStepInfo or not C_ScenarioInfo or not C_ScenarioInfo.GetCriteriaInfo then
        return nil
    end
    local steps = select(3, C_Scenario.GetStepInfo())
    if not steps or steps <= 0 then return nil end

    local criteria = C_ScenarioInfo.GetCriteriaInfo(steps)
    if not criteria or not criteria.totalQuantity or criteria.totalQuantity <= 0 then return nil end

    local totalForces = criteria.totalQuantity
    local currentForces = math.max(0, ParseQuantity(criteria, totalForces))
    local percent = math.max(0, (currentForces / totalForces) * 100)
    return percent, currentForces, totalForces
end

local function IsEnemyInCombat(unit)
    local okCombat, inCombat = pcall(UnitAffectingCombat, unit)
    if okCombat and inCombat then return true end
    local okThreat, threat = pcall(UnitThreatSituation, "player", unit)
    if okThreat and threat ~= nil then return true end
    return false
end

local function ScanUnitToPull(unit, forceDead)
    local guid, npcID = SafeGUID(unit)
    if not guid or not npcID then return end
    local okAttack, canAttack = pcall(UnitCanAttack, "player", unit)
    if not okAttack or not canAttack then return end

    local forces = GetEnemyForcesSafe(npcID)
    if forces <= 0 then return end

    local now = GetTime()
    local entry = pullEnemies[guid]
    if not entry then
        if not IsEnemyInCombat(unit) and not forceDead then return end
        entry = { npcID = npcID, forces = forces, dead = false, lastSeen = now }
        pullEnemies[guid] = entry
    end

    entry.lastSeen = now
    if forceDead then
        entry.dead = true
    else
        local okDead, isDead = pcall(UnitIsDead, unit)
        if okDead and isDead then
            entry.dead = true
        elseif IsEnemyInCombat(unit) then
            entry.dead = false
        end
    end
end

local function PruneStaleEnemies()
    local now = GetTime()
    for guid, entry in pairs(pullEnemies) do
        if entry.dead and (now - (entry.lastSeen or now)) > 6 then
            pullEnemies[guid] = nil
        elseif (now - (entry.lastSeen or now)) > PULL_STALE_SECONDS then
            pullEnemies[guid] = nil
        end
    end
end

local function ScanNameplatesForPull()
    for i = 1, 40 do
        local unit = "nameplate" .. i
        local okExists, exists = pcall(UnitExists, unit)
        if okExists and exists then
            ScanUnitToPull(unit, false)
        end
    end
    for _, unit in ipairs({ "target", "focus" }) do
        local okExists, exists = pcall(UnitExists, unit)
        if okExists and exists then
            ScanUnitToPull(unit, false)
        end
    end
end

local function CalculateCombatPull(totalForces)
    if not totalForces or totalForces <= 0 then
        return 0, 0, 0
    end

    ScanNameplatesForPull()
    PruneStaleEnemies()

    local aliveForces = 0
    local pullTotalForces = 0
    local activeEnemies = 0

    for _, entry in pairs(pullEnemies) do
        pullTotalForces = pullTotalForces + entry.forces
        if not entry.dead then
            aliveForces = aliveForces + entry.forces
            activeEnemies = activeEnemies + 1
        end
    end

    local combatPercent = (aliveForces / totalForces) * 100
    local pullTotalPercent = (pullTotalForces / totalForces) * 100
    return combatPercent, activeEnemies, pullTotalPercent
end

local function ClearPullCache()
    wipe(pullEnemies)
    pendingCombatClear = false
    combatEndTimer = 0
end

local function GetBattleResInfo()
    if frame.testMode then
        return 1, 2, 585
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

    local charges, _, remain = GetBattleResInfo()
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

    ApplyLayout(false)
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

    if lastCriteriaForces ~= nil and currentForces > lastCriteriaForces then
        for guid, entry in pairs(pullEnemies) do
            if entry.dead then
                pullEnemies[guid] = nil
            end
        end
    end
    lastCriteriaForces = currentForces

    local combatPercent, activeEnemies, pullTotalPercent = 0, 0, 0
    if currentForces < totalForces and (InCombatLockdown() or pendingCombatClear) then
        combatPercent, activeEnemies, pullTotalPercent = CalculateCombatPull(totalForces)
    end

    local estimatedTotal = math.max(currentPercent + combatPercent, currentPercent + pullTotalPercent)

    topText:SetText(string.format("%.2f%%", currentPercent))
    bottomText:SetText(string.format("%.2f%%", combatPercent))
    rightText:SetText(string.format("%.2f%%", estimatedTotal))
    leftText:SetText(tostring(activeEnemies))
end

local function CreateOptionsPanel()
    wipe(optionRefreshCallbacks)

    local scrollFrame = CreateFrame("ScrollFrame", "MDT_PullProgressScrollFrame", UIParent, "UIPanelScrollFrameTemplate")
    scrollFrame.name = "MDT Pull Progress"

    local panel = CreateFrame("Frame", "MDT_PullProgressOptionsPanel", scrollFrame)
    panel:SetSize(640, 760)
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
            MarkLayoutDirty()
            UpdateDisplay()
        end)
        table.insert(optionRefreshCallbacks, function()
            if panel:IsVisible() then cb:SetChecked(getter()) end
        end)
        return cb
    end

    local function MakeSliderWithInput(label, x, y, minVal, maxVal, step, getter, setter)
        local s = CreateFrame("Slider", nil, panel, "OptionsSliderTemplate")
        s:SetPoint("TOPLEFT", x, y)
        s:SetWidth(135)
        s:SetMinMaxValues(minVal, maxVal)
        s:SetValueStep(step)
        s:SetObeyStepOnDrag(true)
        s.Low:SetText(tostring(minVal))
        s.High:SetText(tostring(maxVal))

        local eb = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
        eb:SetSize(48, 20)
        eb:SetPoint("LEFT", s, "RIGHT", 8, 0)
        eb:SetAutoFocus(false)
        eb:SetJustifyH("CENTER")

        local updating = false

        local function RefreshUI(val)
            updating = true
            s.Text:SetText(string.format("%s: %d", label, val))
            s:SetValue(val)
            if not eb:HasFocus() then
                eb:SetText(tostring(val))
            end
            updating = false
        end

        table.insert(optionRefreshCallbacks, function()
            if panel:IsVisible() then
                RefreshUI(getter())
            end
        end)

        s:SetScript("OnShow", function() RefreshUI(getter()) end)

        s:SetScript("OnValueChanged", function(_, value)
            if updating then return end
            value = math.floor(value + 0.5)
            setter(value)
            RefreshUI(value)
            MarkLayoutDirty()
            UpdateDisplay()
        end)

        eb:SetScript("OnEnterPressed", function(self)
            local val = tonumber(self:GetText())
            if val then
                val = math.max(minVal, math.min(maxVal, math.floor(val + 0.5)))
                setter(val)
                self:ClearFocus()
                RefreshUI(val)
                MarkLayoutDirty()
                UpdateDisplay()
            else
                self:ClearFocus()
                RefreshUI(getter())
            end
        end)

        eb:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            RefreshUI(getter())
        end)

        return s, eb
    end

    MakeCheck("启用插件监控", 16, -50, function() return db.enabled end, function(v) db.enabled = v end)
    MakeCheck("锁定进度框体", 170, -50, function() return db.locked end, function(v) db.locked = v end)
    MakeCheck("测试预览模式", 320, -50, function() return frame.testMode end, function(v) frame.testMode = v end)

    MakeSliderWithInput("进度 X", 16, -105, -900, 900, 1, function() return db.x end, function(v) db.x = v end)
    MakeSliderWithInput("进度 Y", 220, -105, -600, 600, 1, function() return db.y end, function(v) db.y = v end)
    MakeSliderWithInput("图标大小", 424, -105, 32, 128, 2, function() return db.size end, function(v) db.size = v end)

    local dirs = {
        { key = "top",    label = "上(当前进度)", y = -165 },
        { key = "bottom", label = "下(战斗预估)", y = -225 },
        { key = "left",   label = "左(活跃敌人)", y = -285 },
        { key = "right",  label = "右(预估总进度)", y = -345 },
    }
    for _, d in ipairs(dirs) do
        MakeCheck(d.label, 16, d.y, function() return db.texts[d.key].enabled end, function(v) db.texts[d.key].enabled = v end)
        MakeSliderWithInput("X", 200, d.y + 8, -80, 80, 1, function() return db.texts[d.key].x end, function(v) db.texts[d.key].x = v end)
        MakeSliderWithInput("Y", 410, d.y + 8, -80, 80, 1, function() return db.texts[d.key].y end, function(v) db.texts[d.key].y = v end)
    end

    local brTitle = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    brTitle:SetPoint("TOPLEFT", 16, -420)
    brTitle:SetText("独立战复图标设置")

    MakeCheck("启用战复图标", 16, -455, function() return db.br.enabled end, function(v) db.br.enabled = v end)
    MakeCheck("锁定战复图标", 170, -455, function() return db.br.locked end, function(v) db.br.locked = v end)

    MakeSliderWithInput("战复 X", 16, -510, -900, 900, 1, function() return db.br.x end, function(v) db.br.x = v end)
    MakeSliderWithInput("战复 Y", 220, -510, -600, 600, 1, function() return db.br.y end, function(v) db.br.y = v end)
    MakeSliderWithInput("战复大小", 424, -510, 24, 128, 2, function() return db.br.size end, function(v) db.br.size = v end)

    MakeSliderWithInput("计时 Y", 16, -575, -80, 40, 1, function() return db.br.cdY end, function(v) db.br.cdY = v end)
    MakeSliderWithInput("层数 X", 220, -575, -40, 40, 1, function() return db.br.countX end, function(v) db.br.countX = v end)
    MakeSliderWithInput("层数 Y", 424, -575, -40, 40, 1, function() return db.br.countY end, function(v) db.br.countY = v end)

    scrollFrame.OnCommit = function() MarkLayoutDirty(); UpdateDisplay() end
    scrollFrame.OnDefault = function()
        wipe(db)
        CopyTableInto(db, defaults)
        MarkLayoutDirty()
        UpdateDisplay()
        NotifyOptionsRefresh()
    end

    if Settings and Settings.RegisterCanvasLayoutCategory then
        settingsCategory = Settings.RegisterCanvasLayoutCategory(scrollFrame, scrollFrame.name)
        Settings.RegisterAddOnCategory(settingsCategory)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(scrollFrame)
    end
end

function CopyTableInto(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            dst[k] = {}
            CopyTableInto(dst[k], v)
        else
            dst[k] = v
        end
    end
end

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
frame:RegisterEvent("UNIT_HEALTH")

local elapsed = 0
frame:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed >= UPDATE_INTERVAL then
        elapsed = 0
        if pendingCombatClear and not InCombatLockdown() then
            combatEndTimer = combatEndTimer + UPDATE_INTERVAL
            if combatEndTimer >= COMBAT_CLEAR_DELAY then
                ClearPullCache()
                UpdateDisplay()
            end
        end
        if frame:IsShown() or brFrame:IsShown() or frame.testMode then
            UpdateBattleResDisplay()
            if InCombatLockdown() or pendingCombatClear or frame.testMode then
                UpdateDisplay()
            end
        end
    end
end)

frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        MDT = MDT or _G.MythicDungeonTools
        MDT_PullProgressDB = MDT_PullProgressDB or {}
        DeepMergeDefaults(MDT_PullProgressDB, defaults)
        db = MDT_PullProgressDB
        CreateOptionsPanel()
        MarkLayoutDirty()
        UpdateDisplay()
    elseif event == "SPELL_UPDATE_CHARGES" or event == "SPELL_UPDATE_COOLDOWN" then
        UpdateBattleResDisplay()
    elseif event == "PLAYER_REGEN_DISABLED" then
        pendingCombatClear = false
        combatEndTimer = 0
        wipe(npcForcesCache)
        UpdateDisplay()
    elseif event == "PLAYER_REGEN_ENABLED" then
        pendingCombatClear = true
        combatEndTimer = 0
        UpdateDisplay()
    elseif event == "CHALLENGE_MODE_START" or event == "CHALLENGE_MODE_COMPLETED" or event == "PLAYER_ENTERING_WORLD" then
        ClearPullCache()
        wipe(npcForcesCache)
        lastCriteriaForces = nil
        UpdateDisplay()
    elseif event == "UNIT_HEALTH" then
        if InCombatLockdown() and type(arg1) == "string" and arg1:sub(1, 9) == "nameplate" then
            ScanUnitToPull(arg1, false)
            UpdateDisplay()
        end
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
        NotifyOptionsRefresh()
    elseif msg == "br" then
        db.br.enabled = not db.br.enabled
        NotifyOptionsRefresh()
        UpdateBattleResDisplay()
    elseif msg == "brlock" then
        db.br.locked = not db.br.locked
        NotifyOptionsRefresh()
    elseif msg == "reset" then
        wipe(db)
        CopyTableInto(db, defaults)
        MarkLayoutDirty()
        UpdateDisplay()
        NotifyOptionsRefresh()
        print("|cff00ffd8MDT Pull Progress:|r 配置已重置")
    elseif msg == "config" or msg == "opt" then
        if InCombatLockdown() then
            print("|cff00ffd8MDT Pull Progress:|r 战斗中无法打开设置面板")
            return
        end
        if Settings and Settings.OpenToCategory and settingsCategory then
            Settings.OpenToCategory(settingsCategory:GetID())
        end
    else
        print("|cff00ffd8MDT Pull Progress:|r /mdtpp test | lock | br | brlock | reset | config")
    end
end
