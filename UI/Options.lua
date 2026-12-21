local ADDON_NAME, ns = ...
local L = ns.L

-- ==========================================
-- OPCIONES
-- ==========================================
-- Raiz "Acerca de" (UI/About.lua) y, colgando de ella, "General" con los
-- ajustes, "Cargas" (aviso de cambio y cargas reales), "Arco", "Aviso" (brillo al
-- acabarse el sello), "Borde" y "Posicion" para colocar y
-- dimensionar cada elemento al pixel (como DR Tracker
-- Forever): paneles propios con la plantilla de todos los addons de Pirson
-- (titulo, logo con version, secciones en morado y "Valores por defecto").

local HEADER = "|cffC47FF3"
local LOGO = "Interface\\AddOns\\SealTimersForever\\img\\logo_stf"
local X = 16                    -- borde de las tarjetas
local IN, CX = X + 14, X + 34   -- controles dentro de ellas; los dependientes, sangrados
local NARROW, FULL = 470, 620   -- a la izquierda del logo o la vista previa, o a todo el ancho
local PREVIEW_X, PREVIEW_W = 494, 142
-- Lo que devuelve "Valores por defecto": los ajustes del panel, no la posicion
-- (el tamano de la barra, el golpe y el Eco va en Posicion)
local PANEL_KEYS = { "locked", "scale", "twistEnabled", "swingBar", "twistSound", "hitIcon", "echoIcon" }
local STACKS_KEYS = { "advice", "adviceAt", "adviceMain", "adviceSwap" }
local ARC_KEYS = { "arc", "sealIcon", "arcSide", "arcGap", "arcZoom" }
-- Los de la pagina Aviso
local ALERT_KEYS = { "expireGlow", "expireStyle", "expireTime", "expireIntensity" }
-- Los de la pagina Borde
local BORDER_KEYS = { "border", "borderSize", "borderColor", "borderSeal" }

local function AddTooltip(widget, text)
    widget:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(text, nil, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Tarjeta: caja oscura de borde fino con su titulo. Son texturas del propio panel (no un
-- marco hijo, que taparia los textos): los controles van encima, con las medidas del panel.
local function Card(panel, y, height, text, width, x)
    x, width = x or X, width or NARROW
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetColorTexture(0, 0, 0, 0.35)
    bg:SetPoint("TOPLEFT", x, y)
    bg:SetSize(width, height)
    for _, edge in ipairs({ { "TOPLEFT", width, 1 }, { "BOTTOMLEFT", width, 1 },
        { "TOPLEFT", 1, height }, { "TOPRIGHT", 1, height } }) do
        local line = panel:CreateTexture(nil, "BORDER")
        line:SetColorTexture(1, 1, 1, 0.12)
        line:SetPoint(edge[1], bg, edge[1])
        line:SetSize(edge[2], edge[3])
    end
    local fs = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", x + 14, y - 10)
    fs:SetText(HEADER .. text .. "|r")
    return fs
end

-- Panel con titulo y logo con la version, oculto hasta que se abra
local function NewPanel()
    local panel = CreateFrame("Frame")
    panel:Hide() -- nace oculto: si no, el Show() al abrir la categoria no dispara OnShow

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", X, -16)
    title:SetText(L.OPTIONS_TITLE)

    local logo = panel:CreateTexture(nil, "ARTWORK")
    logo:SetSize(110, 110)
    logo:SetPoint("TOPRIGHT", -38, -5)
    logo:SetTexture(LOGO)

    local version = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    version:SetPoint("TOP", logo, "BOTTOM", 0, -2)
    version:SetText("v" .. (C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "?"))
    return panel
end

local function ResetButton(panel, y, onClick)
    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetSize(180, 26)
    reset:SetPoint("TOPLEFT", X, y)
    reset:SetText(L.DEFAULTS)
    reset:SetScript("OnClick", onClick)
end

local refreshers = {}

-- Al arrastrar algo con la pestana Posicion abierta, los deslizadores lo siguen
function ns.RefreshOptions()
    for panel, refresh in pairs(refreshers) do
        if panel:IsVisible() then refresh() end
    end
end

-- api: { db, defaults, ApplyLock, ApplyScale, ApplySwingBar, ApplyHitAnchor, ApplyArc, GetSeals, SealColor,
--        SetPreview, GetOffset, SetOffset, GetScale, SetScale, ResetPositions, CreatePreview, UpdateExpireGlow, ApplyBorders }
-- Devuelve la subcategoria General (destino de /stf).
function ns.CreateOptions(api)
    local db = api.db
    local widgets, children = {}, {}

    local function Checkbox(panel, key, label, tooltip, x, y, onChange)
        local cb = CreateFrame("CheckButton", "SealTimersForever_" .. key, panel, "InterfaceOptionsCheckButtonTemplate")
        cb:SetPoint("TOPLEFT", x, y)
        _G[cb:GetName() .. "Text"]:SetText(label)
        cb:SetScript("OnClick", function(self)
            db[key] = self:GetChecked() and true or false
            if onChange then onChange() end
        end)
        AddTooltip(cb, tooltip)
        cb.Refresh = function(self) self:SetChecked(db[key]) end
        widgets[#widgets + 1] = cb
        return cb
    end

    -- Nombre encima y, debajo, boton -, deslizador, boton + y casilla para escribir el valor.
    -- key: un ajuste de db, o { name, get, set } para lo que no se guarda tal cual.
    -- unit: lo que va tras la casilla; con "%" el valor (0-1) se ve y se escribe por cien.
    local function Slider(panel, key, label, tooltip, x, y, min, max, step, unit, onChange)
        local custom = type(key) == "table"
        local get = custom and key.get or function() return db[key] end
        local set = custom and key.set or function(value) db[key] = value end
        local factor = unit == "%" and 100 or 1
        local name = "SealTimersForever_" .. (custom and key.name or key)
        local slider = CreateFrame("Slider", name, panel, "MinimalSliderTemplate")
        slider:SetPoint("TOPLEFT", x + 28, y)
        slider:SetSize(260, 19)
        slider:SetMinMaxValues(min, max)
        slider:SetValueStep(step)
        slider:SetObeyStepOnDrag(true)
        local title = slider:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        title:SetPoint("BOTTOMLEFT", slider, "TOPLEFT", -26, 2)
        title:SetText(label)

        local input = CreateFrame("EditBox", name .. "Input", slider, "InputBoxTemplate")
        input:SetSize(48, 20)
        input:SetPoint("LEFT", slider, "RIGHT", 42, 0)
        input:SetAutoFocus(false)
        input:SetJustifyH("CENTER")
        local suffix = slider:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        suffix:SetPoint("LEFT", input, "RIGHT", 5, 0)
        suffix:SetText(unit)

        local syncing
        local function Show()
            syncing = true -- SetValue lanza OnValueChanged: no es el jugador
            slider:SetValue(get())
            syncing = false
            if not input:HasFocus() then input:SetText(string.format("%d", math.floor(get() * factor + 0.5))) end
        end
        -- Devuelve el valor a su paso y dentro de los limites
        local function Apply(value)
            value = math.floor(math.max(min, math.min(max, value)) / step + 0.5) / (1 / step)
            if value ~= get() then
                set(value)
                if onChange then onChange() end
            end
            Show()
        end
        slider:SetScript("OnValueChanged", function(_, value)
            if not syncing then Apply(value) end
        end)

        -- Se aplica al pulsar Intro o salir de la casilla, no mientras se escribe
        input:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        input:SetScript("OnEnterPressed", input.ClearFocus)
        input:SetScript("OnEscapePressed", function(self)
            self:SetText("") -- sin numero no cambia nada: vuelve el que habia
            self:ClearFocus()
        end)
        input:SetScript("OnEditFocusLost", function(self)
            self:HighlightText(0, 0)
            local typed = tonumber((self:GetText():gsub(",", ".")))
            Apply(typed and typed / factor or get())
        end)

        local parts = { input }
        for sign, text in pairs({ [-1] = "-", [1] = "+" }) do
            local button = CreateFrame("Button", name .. (sign < 0 and "Minus" or "Plus"), slider, "UIPanelButtonTemplate")
            button:SetSize(24, 22)
            button:SetPoint(sign < 0 and "RIGHT" or "LEFT", slider, sign < 0 and "LEFT" or "RIGHT", sign * 4, 0)
            button:SetText(text)
            button:SetScript("OnClick", function()
                input:ClearFocus()
                Apply(get() + sign * step)
            end)
            parts[#parts + 1] = button
        end
        AddTooltip(slider, tooltip)
        for _, part in ipairs(parts) do AddTooltip(part, tooltip) end

        local SetEnabled = slider.SetEnabled
        slider.SetEnabled = function(self, on)
            SetEnabled(self, on)
            for _, part in ipairs(parts) do part:SetEnabled(on) end
        end
        slider.Refresh = Show
        widgets[#widgets + 1] = slider
        return slider
    end

    -- Desplegable con su rotulo. items: funcion que da { { valor, texto }, ... }
    local function Dropdown(panel, key, label, tooltip, x, y, items, onChange)
        local caption = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        caption:SetPoint("TOPLEFT", x, y)
        caption:SetText(label)
        local dd = CreateFrame("Frame", "SealTimersForever_" .. key, panel, "UIDropDownMenuTemplate")
        dd:SetPoint("LEFT", caption, "RIGHT", 0, -2)
        UIDropDownMenu_SetWidth(dd, 200)
        AddTooltip(dd, tooltip)
        UIDropDownMenu_Initialize(dd, function()
            for _, item in ipairs(items()) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = item[2]
                info.checked = db[key] == item[1]
                info.func = function()
                    db[key] = item[1]
                    UIDropDownMenu_SetText(dd, item[2])
                    if onChange then onChange() end
                end
                UIDropDownMenu_AddButton(info)
            end
        end)
        dd.Refresh = function(self)
            local text = db[key]
            for _, item in ipairs(items()) do
                if item[1] == db[key] then text = item[2] end
            end
            UIDropDownMenu_SetText(self, text)
        end
        dd.SetEnabled = function(self, on)
            if on then UIDropDownMenu_EnableDropDown(self) else UIDropDownMenu_DisableDropDown(self) end
        end
        widgets[#widgets + 1] = dd
        return dd
    end

    -- Opciones que cuelgan de un interruptor: apagado, se ven atenuadas
    local function Dim(list, on)
        for _, widget in ipairs(list) do
            widget:SetEnabled(on)
            widget:SetAlpha(on and 1 or 0.5)
        end
    end

    local function Refresh()
        for _, widget in ipairs(widgets) do widget:Refresh() end
    end

    -- Las opciones de twist cuelgan del interruptor: apagado, se ven desactivadas
    local function UpdateChildren()
        Dim(children, db.twistEnabled)
    end

    --------------------------------------------------
    -- GENERAL
    --------------------------------------------------
    local panel = NewPanel()

    -- General: bloqueo y tamano del bloque
    Card(panel, -44, 140, L.GENERAL_HEADER)
    Checkbox(panel, "locked", L.LOCK, L.LOCK_TOOLTIP, IN, -66, api.ApplyLock)
    Slider(panel, { name = "scale", get = function() return db.scale end,
        set = function(value) api.SetScale("seals", value) end }, L.SIZE, L.SIZE_TOOLTIP, IN, -150, 0.5, 3, 0.01, "%")
    -- El Eco no cuelga del twist: se puede querer solo el Eco con la barra de Blizzard
    Checkbox(panel, "echoIcon", L.ECHO_ICON, L.ECHO_ICON_TOOLTIP, IN, -94, api.ApplyEcho)

    -- Seal twisting: un interruptor general y, colgando de el, sus opciones
    Card(panel, -194, 150, L.TWIST_HEADER, FULL)
    Checkbox(panel, "twistEnabled", L.TWIST_ENABLED, L.TWIST_ENABLED_TOOLTIP, IN, -216, function()
        api.ApplySwingBar()
        api.ApplyHitAnchor()
        UpdateChildren()
    end)
    children[#children + 1] = Checkbox(panel, "swingBar", L.SWING_BAR, L.SWING_BAR_TOOLTIP, CX, -246, api.ApplySwingBar)
    children[#children + 1] = Checkbox(panel, "twistSound", L.TWIST_SOUND, L.TWIST_SOUND_TOOLTIP, CX, -274, nil)
    children[#children + 1] = Checkbox(panel, "hitIcon", L.HIT_ICON, L.HIT_ICON_TOOLTIP, CX, -302, api.ApplyHitAnchor)

    panel:SetScript("OnShow", function()
        Refresh()
        UpdateChildren()
    end)

    ResetButton(panel, -358, function()
        for _, key in ipairs(PANEL_KEYS) do db[key] = api.defaults[key] end
        api.ApplyLock()
        api.ApplyScale()
        api.ApplySwingBar()
        api.ApplyHitAnchor()
        api.ApplyEcho()
        Refresh()
        UpdateChildren()
    end)

    --------------------------------------------------
    -- CARGAS: aviso de cambio de sello y pasos para ver las cargas reales
    --------------------------------------------------
    local stacks = NewPanel()
    local stacksChildren = {}
    local function UpdateStacksChildren() Dim(stacksChildren, db.advice) end
    Card(stacks, -44, 184, L.STACKS_HEADER)
    Checkbox(stacks, "advice", L.ADVICE, L.ADVICE_TOOLTIP, IN, -66, function()
        api.ApplyLock()
        UpdateStacksChildren()
    end)
    stacksChildren[1] = Slider(stacks, "adviceAt", L.ADVICE_AT, L.ADVICE_AT_TOOLTIP, CX, -122, 1, 3, 1, "")
    local function Seals(echoOnly)
        local list = { { "auto", L.ADVICE_AUTO } }
        for _, name in ipairs(api.GetSeals(echoOnly)) do list[#list + 1] = { name, name } end
        return list
    end
    stacksChildren[2] = Dropdown(stacks, "adviceMain", L.ADVICE_MAIN, L.ADVICE_SEAL_TOOLTIP, CX, -160,
        function() return Seals(true) end)
    stacksChildren[3] = Dropdown(stacks, "adviceSwap", L.ADVICE_SWAP, L.ADVICE_SEAL_TOOLTIP, CX, -194,
        function() return Seals(false) end)

    Card(stacks, -238, 172, L.CDM_HEADER, FULL)
    local intro = stacks:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", IN, -268)
    intro:SetWidth(590)
    intro:SetJustifyH("LEFT")
    intro:SetText(L.CDM_INTRO)
    -- Los nombres de las ventanas de Blizzard, como los escribe el propio juego
    local buffs = COOLDOWN_VIEWER_SETTINGS_CATEGORY_TRACKED_BUFF or "Tracked Buffs"
    local frameName = HUD_EDIT_MODE_SYSTEM_TRACKED_BUFFS or buffs
    local steps = {}
    for i, text in ipairs({
        L.CDM_STEP_ON:format(ENABLE_COOLDOWN_VIEWER or COOLDOWN_VIEWER_SETTINGS_TITLE or "Cooldown Manager"),
        L.CDM_STEP_TRACK:format(C_Spell.GetSpellName(1310735) or "Unsealed Wrath", buffs),
        L.CDM_STEP_SHOW:format(frameName),
    }) do
        local mark = stacks:CreateTexture(nil, "ARTWORK")
        mark:SetSize(18, 18)
        mark:SetPoint("TOPLEFT", IN, -312 - (i - 1) * 32)
        local line = stacks:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        line:SetPoint("LEFT", mark, "RIGHT", 8, 0)
        line:SetWidth(550)
        line:SetJustifyH("LEFT")
        line:SetText(text)
        steps[i] = mark
    end
    -- Al dia mientras la pagina esta abierta: el jugador ve como se marcan
    stacks:SetScript("OnUpdate", function()
        local done = { ns.CDM.Steps() }
        for i, mark in ipairs(steps) do
            local state = done[i]
            mark:SetTexture("Interface\\RaidFrame\\ReadyCheck-"
                .. (state and "Ready" or state == nil and "Waiting" or "NotReady"))
        end
    end)
    stacks:SetScript("OnShow", function()
        Refresh()
        UpdateStacksChildren()
    end)
    ResetButton(stacks, -424, function()
        for _, key in ipairs(STACKS_KEYS) do db[key] = api.defaults[key] end
        api.ApplyLock()
        Refresh()
        UpdateStacksChildren()
    end)

    --------------------------------------------------
    -- ARCO junto al personaje, con vista previa que se vacia en bucle
    --------------------------------------------------
    local halfW = math.floor(UIParent:GetWidth() / 2)
    local halfH = math.floor(UIParent:GetHeight() / 2)
    local arcPanel = NewPanel()
    local arcChildren = {}
    local function UpdateArcChildren() Dim(arcChildren, db.arc) end
    local function ArcChanged()
        api.ApplyArc()
        UpdateArcChildren()
    end
    Card(arcPanel, -44, 150, L.ARC_HEADER)
    Card(arcPanel, -202, 220, L.POSITION_HEADER)
    Checkbox(arcPanel, "arc", L.ARC, L.ARC_TOOLTIP, IN, -66, ArcChanged)
    arcChildren[1] = Checkbox(arcPanel, "sealIcon", L.SEAL_ICON, L.SEAL_ICON_TOOLTIP, CX, -94, ArcChanged)
    arcChildren[2] = Dropdown(arcPanel, "arcSide", L.ARC_SIDE, L.ARC_SIDE_TOOLTIP, CX, -162, function()
        return { { "left", L.SIDE_LEFT }, { "right", L.SIDE_RIGHT }, { "both", L.SIDE_BOTH } }
    end, ArcChanged)
    arcChildren[3] = Slider(arcPanel, "arcGap", L.ARC_GAP, L.ARC_GAP_TOOLTIP, IN, -250, 140, 600, 1,
        "px", api.ApplyArc)
    arcChildren[4] = Slider(arcPanel, {
        name = "arcX",
        get = function() return (api.GetOffset("arc")) end,
        set = function(value) api.SetOffset("arc", value, nil) end,
    }, L.POS_X, L.POS_TOOLTIP, IN, -296, -halfW, halfW, 1, "px")
    arcChildren[5] = Slider(arcPanel, {
        name = "arcY",
        get = function() return select(2, api.GetOffset("arc")) end,
        set = function(value) api.SetOffset("arc", nil, value) end,
    }, L.POS_Y, L.POS_TOOLTIP, IN, -342, -halfH, halfH, 1, "px")
    arcChildren[6] = Slider(arcPanel, {
        name = "arcScale",
        get = function() return api.GetScale("arc") end,
        set = function(value) api.SetScale("arc", value) end,
    }, L.SIZE, L.POS_SIZE_TOOLTIP, IN, -388, 0.5, 3, 0.01, "%")
    arcChildren[7] = Checkbox(arcPanel, "arcZoom", L.ARC_ZOOM, L.ARC_ZOOM_TOOLTIP, CX, -122, ArcChanged)
    Card(arcPanel, -202, 220, L.PREVIEW, PREVIEW_W, PREVIEW_X)
    local arcPreview = ns.CreateArc(arcPanel, false)
    arcPreview:SetScale(0.7)
    arcPreview:SetPoint("TOP", arcPanel, "TOPLEFT", (PREVIEW_X + PREVIEW_W / 2) / 0.7, -230 / 0.7)
    arcPanel:SetScript("OnUpdate", function()
        local left = 30 - (GetTime() * 5) % 30 -- los 30 s del sello en 6
        arcPreview:Update(api.SealColor(), left, 30, nil, true)
    end)
    -- Abierta: el arco se ve y se arrastra, como en Posicion
    arcPanel:SetScript("OnShow", function()
        api.SetPreview(true)
        Refresh()
        UpdateArcChildren()
    end)
    arcPanel:SetScript("OnHide", function() api.SetPreview(false) end)
    refreshers[arcPanel] = Refresh
    ResetButton(arcPanel, -436, function()
        for _, key in ipairs(ARC_KEYS) do db[key] = api.defaults[key] end
        api.SetScale("arc", 1)
        api.SetOffset("arc", 0, 0)
        Refresh()
        ArcChanged()
    end)

    --------------------------------------------------
    -- AVISO: brillo cuando el sello se acaba, con vista previa en vivo
    --------------------------------------------------
    local alert = NewPanel()
    local alertChildren = {}
    local function UpdateAlertChildren()
        Dim(alertChildren, db.expireGlow)
    end
    Card(alert, -44, 196, L.ALERT_HEADER)
    Checkbox(alert, "expireGlow", L.EXPIRE_GLOW, L.EXPIRE_GLOW_TOOLTIP, IN, -66, UpdateAlertChildren)

    local styles = {
        { "pulse", L.ALERT_PULSE }, { "steady", L.ALERT_STEADY },
        { "flash", L.ALERT_FLASH }, { "proc", L.ALERT_PROC },
    }
    alertChildren[1] = Dropdown(alert, "expireStyle", L.ALERT_STYLE, L.ALERT_STYLE_TOOLTIP, CX, -108,
        function() return styles end)
    alertChildren[2] = Slider(alert, "expireTime", L.EXPIRE_TIME, L.EXPIRE_TIME_TOOLTIP, CX, -158, 1, 15, 1, "s")
    alertChildren[3] = Slider(alert, "expireIntensity", L.ALERT_INTENSITY, L.ALERT_INTENSITY_TOOLTIP, CX, -204, 0.25, 1, 0.01, "%")

    -- Vista previa: un sello que cuenta el umbral + 2 s en bucle, para ver
    -- como entra el aviso con el tipo y la intensidad elegidos
    Card(alert, -140, 100, L.PREVIEW, PREVIEW_W, PREVIEW_X)
    local preview = api.CreatePreview(alert, 56)
    preview:SetPoint("TOP", alert, "TOPLEFT", PREVIEW_X + PREVIEW_W / 2, -172)
    local previewStart, previewLength = 0, 0
    alert:SetScript("OnUpdate", function()
        local now = GetTime()
        if now >= previewStart + previewLength then
            previewStart, previewLength = now, db.expireTime + 2
            preview.cooldown:SetCooldown(previewStart, previewLength)
        end
        api.UpdateExpireGlow(preview, previewStart + previewLength, now)
    end)

    alert:SetScript("OnShow", function()
        previewLength = 0 -- la vista previa empieza de cero al abrir
        Refresh()
        UpdateAlertChildren()
    end)

    ResetButton(alert, -254, function()
        for _, key in ipairs(ALERT_KEYS) do db[key] = api.defaults[key] end
        previewLength = 0
        Refresh()
        UpdateAlertChildren()
    end)

    --------------------------------------------------
    -- BORDE: grosor y color del marco de todos los iconos, con vista previa
    --------------------------------------------------
    local borderPanel = NewPanel()
    local borderChildren = {}
    local function UpdateBorderChildren()
        Dim(borderChildren, db.border)
    end
    Card(borderPanel, -44, 196, L.BORDER_HEADER)
    Checkbox(borderPanel, "border", L.BORDER, L.BORDER_TOOLTIP, IN, -66, function()
        api.ApplyBorders()
        UpdateBorderChildren()
    end)
    borderChildren[1] = Slider(borderPanel, "borderSize", L.BORDER_SIZE, L.BORDER_SIZE_TOOLTIP, CX, -122, 1, 6, 1, "px", api.ApplyBorders)

    -- Muestra del color; al pulsarla, el selector de color del juego
    local swatch = CreateFrame("Button", "SealTimersForever_borderColor", borderPanel)
    swatch:SetSize(22, 22)
    swatch:SetPoint("TOPLEFT", CX + 4, -160)
    local swatchEdge = swatch:CreateTexture(nil, "BACKGROUND")
    swatchEdge:SetAllPoints()
    swatchEdge:SetColorTexture(1, 1, 1)
    local swatchColor = swatch:CreateTexture(nil, "ARTWORK")
    swatchColor:SetPoint("TOPLEFT", 2, -2)
    swatchColor:SetPoint("BOTTOMRIGHT", -2, 2)
    local swatchLabel = swatch:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    swatchLabel:SetPoint("LEFT", swatch, "RIGHT", 8, 0)
    swatchLabel:SetText(L.BORDER_COLOR)
    swatch.Refresh = function()
        local c = db.borderColor
        swatchColor:SetColorTexture(c.r, c.g, c.b)
    end
    local function SetColor(r, g, b)
        db.borderColor = { r = r, g = g, b = b } -- tabla nueva: la por defecto no se toca
        swatch:Refresh()
        api.ApplyBorders()
    end
    swatch:SetScript("OnClick", function()
        local c = db.borderColor
        ColorPickerFrame:SetupColorPickerAndShow({
            r = c.r, g = c.g, b = c.b,
            swatchFunc = function() SetColor(ColorPickerFrame:GetColorRGB()) end,
            cancelFunc = function(previous) SetColor(previous.r, previous.g, previous.b) end,
        })
    end)
    AddTooltip(swatch, L.BORDER_COLOR_TOOLTIP)
    widgets[#widgets + 1] = swatch
    borderChildren[2] = swatch
    borderChildren[3] = Checkbox(borderPanel, "borderSeal", L.BORDER_SEAL, L.BORDER_SEAL_TOOLTIP, CX, -194, api.ApplyBorders)

    Card(borderPanel, -140, 100, L.PREVIEW, PREVIEW_W, PREVIEW_X)
    local borderPreview = api.CreatePreview(borderPanel, 56)
    borderPreview:SetPoint("TOP", borderPanel, "TOPLEFT", PREVIEW_X + PREVIEW_W / 2, -172)

    borderPanel:SetScript("OnShow", function()
        Refresh()
        UpdateBorderChildren()
    end)

    ResetButton(borderPanel, -254, function()
        for _, key in ipairs(BORDER_KEYS) do db[key] = api.defaults[key] end
        api.ApplyBorders()
        Refresh()
        UpdateBorderChildren()
    end)

    --------------------------------------------------
    -- POSICION: elegir que mover y moverlo al pixel, viendo la muestra
    --------------------------------------------------
    local position = NewPanel()
    Card(position, -44, 252, L.POSITION_HEADER)
    local hint = position:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", IN, -74)
    hint:SetWidth(440)
    hint:SetJustifyH("LEFT")
    hint:SetText(L.POS_HINT)

    local editing = "seals"
    local objects = {
        { "seals", L.POS_SEALS }, { "swing", L.SWING_BAR }, { "hit", L.HIT_ICON }, { "echo", L.ECHO_ICON },
        { "advice", L.ADVICE }, { "arc", L.ARC_HEADER },
    }
    local label = position:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOPLEFT", IN, -118)
    label:SetText(L.POS_OBJECT)
    local dropdown = CreateFrame("Frame", "SealTimersForever_posObject", position, "UIDropDownMenuTemplate")
    dropdown:SetPoint("LEFT", label, "RIGHT", 0, -2)
    UIDropDownMenu_SetWidth(dropdown, 220)
    AddTooltip(dropdown, L.POS_OBJECT_TOOLTIP)
    local function TextOf(value)
        for _, item in ipairs(objects) do
            if item[1] == value then return item[2] end
        end
    end
    UIDropDownMenu_Initialize(dropdown, function()
        for _, item in ipairs(objects) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = item[2]
            info.checked = editing == item[1]
            info.func = function()
                editing = item[1]
                Refresh()
            end
            UIDropDownMenu_AddButton(info)
        end
    end)
    dropdown.Refresh = function(self) UIDropDownMenu_SetText(self, TextOf(editing)) end
    widgets[#widgets + 1] = dropdown

    Slider(position, {
        name = "posX",
        get = function() return (api.GetOffset(editing)) end,
        set = function(value) api.SetOffset(editing, value, nil) end,
    }, L.POS_X, L.POS_TOOLTIP, IN, -170, -halfW, halfW, 1, "px")
    Slider(position, {
        name = "posY",
        get = function() return select(2, api.GetOffset(editing)) end,
        set = function(value) api.SetOffset(editing, nil, value) end,
    }, L.POS_Y, L.POS_TOOLTIP, IN, -216, -halfH, halfH, 1, "px")
    Slider(position, {
        name = "posScale",
        get = function() return api.GetScale(editing) end,
        set = function(value) api.SetScale(editing, value) end,
    }, L.SIZE, L.POS_SIZE_TOOLTIP, IN, -262, 0.5, 3, 0.01, "%")

    ResetButton(position, -310, function()
        api.ResetPositions()
        Refresh()
    end)

    -- Abierta: se ve la muestra de todo para saber donde quedara
    position:SetScript("OnShow", function()
        api.SetPreview(true)
        Refresh()
    end)
    position:SetScript("OnHide", function() api.SetPreview(false) end)
    refreshers[position] = Refresh

    local root = ns.CreateAbout({
        name = "Seal Timers Forever",
        logo = LOGO,
        github = "https://github.com/Pirson-s-Addons/SealTimersForever",
        curseforge = "https://www.curseforge.com/wow/addons/seal-timers-forever",
        commands = {
            { "/stf", L.CMD_OPEN },
            { "/stf check", L.CMD_CHECK },
            { "/stf reset", L.CMD_RESET },
            { "/stf debug", L.CMD_DEBUG },
        },
    })
    local category = Settings.RegisterCanvasLayoutSubcategory(root, panel, L.GENERAL_HEADER)
    Settings.RegisterCanvasLayoutSubcategory(root, stacks, L.STACKS_HEADER)
    Settings.RegisterCanvasLayoutSubcategory(root, arcPanel, L.ARC_HEADER)
    Settings.RegisterCanvasLayoutSubcategory(root, alert, L.ALERT_HEADER)
    Settings.RegisterCanvasLayoutSubcategory(root, borderPanel, L.BORDER_HEADER)
    Settings.RegisterCanvasLayoutSubcategory(root, position, L.POSITION_HEADER)
    return category
end
