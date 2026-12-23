-- Seal Timers Forever: los sellos de paladin activos en pantalla con su tiempo
-- restante, en un bloque que se mueve y cambia de tamano. Solo WoW Forever.
--
-- Valores secretos: en Forever, con restricciones activas (combate, encuentro,
-- PvP...), los datos de las auras son secretos para los addons, incluido todo
-- el contenido de UNIT_AURA. Con un secreto no se puede ni comparar (tampoco
-- con nil) ni preguntar si es verdadero: da un error de Lua, que el juego no
-- muestra por defecto. Regla de todo el fichero: mirar IsSecret ANTES de tocar
-- un valor que venga de un aura.
--
-- El tiempo:
--   * Sello lanzado por el jugador (via principal): se detecta por su
--     LANZAMIENTO. UNIT_SPELLCAST_* solo es secreto si la unidad no es el
--     jugador ni su mascota, asi que siempre se lee. Cuenta desde el
--     lanzamiento con la duracion aprendida o 30 s (la de todo sello en
--     Forever). En la beta las auras de los sellos no se leen ni fuera de combate.
--   * Sello ya activo sin lanzamiento visto (tras /reload): el tiempo del aura.
--     GetAuraDuration da un objeto de duracion que va tal cual a un Cooldown.
-- El evento del lanzamiento llega antes de que el juego renueve el aura, asi
-- que el tiempo se relee un instante despues. Al salir de combate se relee todo.
--
-- En Forever solo hay un sello activo: al lanzar otro, el anterior se sustituye
-- y deja un "Eco". Si el eco lleva el nombre del sello viejo no debe pasar por
-- el sello activo ni ensenar su duracion corta: el activo es el ultimo lanzado,
-- y la duracion aprendida solo puede crecer. El Juicio ya no consume el sello.
-- Barra de golpe: PLAYER_SWING (C_SwingTimer) no es secreto, asi que funciona en
-- combate. El twist de Forever es el talento Colera desellada: cada golpe guarda
-- una copia del sello (un "Eco", hasta 3) y golpear con otro sello las gasta. El
-- aviso de cambio dice que sello toca. El registro de combate si esta
-- restringido (y UNIT_COMBAT llega secreto en combate), asi que el twist y el
-- Eco se deducen de los lanzamientos y los golpes. Lo unico que dice que un
-- sello ha hecho dano es su efecto: un UNIT_SPELLCAST_SUCCEEDED del jugador con
-- el nombre del sello y otro ID (el del Sello de Orden), que no es secreto.
-- Contrastado con Gethe/wow-ui-source, rama "forever".

local _, ns = ...
local L = ns.L

-- Rango 1 de cada sello clasico (Rectitud, Cruzado, Luz, Sabiduria, Justicia y
-- Orden): sirven para pedir al cliente sus nombres en el idioma del jugador y
-- sacar el prefijo comun ("Sello de", "Seal of"...). Los sellos nuevos de
-- Forever (p. ej. Sello de Furia) entran por ese prefijo y por el libro de
-- hechizos, sin saber su ID.
local SEAL_SPELLS = { 21084, 21082, 20165, 20166, 20164, 20375, 20423 }
-- Sellos SIN Eco en Forever (solo el del Cruzado): el resto, incluidos los
-- nuevos como el Sello de Furia, se pueden twistear.
local NO_ECHO_SPELLS = { 21082 }
-- Ecos del talento Colera desellada / Unsealed Wrath (Furia, Orden, Rectitud,
-- Justicia, Luz, Sabiduria): cada golpe guarda una copia del sello activo, 15 s
-- y hasta 3 cargas; golpear con otro sello las gasta todas (datos del cliente
-- 1.60.1.70938). Antes de esa build era Twist of Light, con el mismo ID.
local ECHO_SPELLS = { 1311701, 1311703, 1311704, 1311705, 1328198, 1328206 }
local ECHO_DURATION, ECHO_MAX = 15, 3
-- Sello de cada Eco por su rango 1 (Orden, Rectitud, Justicia, Luz, Sabiduria).
-- El de Furia (1311701) no tiene ID conocido: es el sello del libro que no es clasico.
local ECHO_SEALS = { [1311703] = 20375, [1311704] = 21084, [1311705] = 20164,
                     [1328198] = 20165, [1328206] = 20166 }
-- Talento final de Reprension (Unsealed Wrath): sin el no hay Ecos
local TWIST_TALENT = 1310735
-- Muestra para colocar las cosas: Rectitud en el bloque; Rectitud y Orden
-- (golpe con twist) en el icono de golpe
local DEMO_SEAL, DEMO_HITS = 21084, { 21084, 20375 }
local HOLY = 2

local ICON_SIZE = 40
local SPACING = 4
-- Margen para que un sello recien lanzado no se de por perdido cuando su aura
-- vieja desaparece justo despues de relanzarlo.
local RECAST_GRACE = 1
-- Cuanto esperar tras el lanzamiento para releer el aura ya renovada
local RECAST_REFRESH = 0.2
-- En Forever todos los sellos duran 30 s (datos de habilidades del paladin). Si
-- el aura de un sello se llega a leer, manda su duracion real.
local DEFAULT_DURATION = 30
-- Morado de la marca, el mismo del titulo en todos los addons de Pirson
local BRAND = "|cffd597ff"
local DEFAULTS = {
    locked = true, scale = 1, point = "CENTER", x = 0, y = -150,
    -- Brillo cuando al sello le quedan expireTime s o menos (como el WeakAura)
    expireGlow = true, expireTime = 5, expireStyle = "pulse", expireIntensity = 1,
    -- Borde de los iconos (pedido en CurseForge). El color se sustituye entero, nunca
    -- se modifica en sitio: db.borderColor puede ser esta misma tabla.
    border = false, borderSize = 2, borderColor = { r = 0, g = 0, b = 0 },
    -- El borde toma el color de cada sello en vez de borderColor
    borderSeal = false,
    twistEnabled = true, swingBar = true, twistSound = true,
    -- Icono en cada golpe: donde lo tenia el WeakAura (encima del objetivo)
    hitIcon = true, hitPoint = "CENTER", hitX = 60, hitY = 175,
    -- Icono del Eco de Twist of Light, mientras dure (pedido en CurseForge)
    echoIcon = true,
    -- Cada elemento se mueve y cambia de tamano por su cuenta (pedido en
    -- CurseForge). La barra de golpe y el Eco sin posicion guardada (nil) van
    -- pegados al bloque de sellos, donde estaban antes de la 1.10.
    swingScale = 1, hitScale = 1, echoScale = 1, adviceScale = 1, arcScale = 1,
    -- Arco junto al personaje. arcGap: separacion entre sus dos lados
    sealIcon = true, arc = false, arcSide = "left", arcGap = 260, arcZoom = false,
    arcPoint = "CENTER", arcX = 0, arcY = 0,
    -- Aviso de cambio de sello: con adviceAt cargas de adviceMain, toca adviceSwap.
    -- "auto" o el nombre de un sello.
    advice = true, adviceAt = 3, adviceMain = "auto", adviceSwap = "auto",
}
-- Barra de golpe como la del WeakAura de Kaedin: encima del sello, amarilla
-- sobre azul oscuro, con el tiempo que queda en el centro y la linea del GCD.
local SWING_WIDTH, SWING_HEIGHT = 200, 14
-- Tiempo global de reutilizacion: la linea roja marca el ultimo momento para
-- usar una habilidad con GCD y tenerlo libre en el golpe.
-- ponytail: fijo en 1,5 s; si Forever aplica celeridad al GCD, habria que leerlo.
local GCD = 1.5
-- Cuanto se ve el icono de cada golpe (como el WeakAura: 1,5 s)
local HIT_DURATION = 1.5
local HIT_SIZE = 36
-- El efecto de un sello (y el de su Eco) llega pegado al golpe: lo que caiga
-- en este margen va junto en los iconos de golpe.
local HIT_GROUP = 0.5
local MAIN_HAND = Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand or 0
-- Sube cuando cambia como se aprenden las duraciones: las viejas se descartan
-- (la 1: las antiguas podian ser la de un eco, mucho mas corta).
local DURATIONS_VERSION = 1
local EMPTY = {}

local db
local sealNames, sealPrefix, sealSuffix = {}, nil, nil
local knownSeals = {}          -- spellID del libro de hechizos -> nombre del sello
local icons, order, pool = {}, {}, {}  -- nombre del sello -> icono
local activeSeal               -- nombre del ultimo sello lanzado (o elegido al releer)
local noEcho = {}              -- nombres de los sellos sin Eco
local swingStart, swingDuration
local sealAtLastSwing          -- sello activo cuando cayo el ultimo golpe
local swingBar
local hitAnchor, hitIcons = nil, {}
local sealTextures = {}        -- nombre del sello -> ultima textura vista
local debugMode = false
local echoNames, echoIDs = {}, {}  -- nombre de cada Eco; /stf debug: auraInstanceID -> nombre
local echoTex                  -- textura del Eco pendiente (de su aura o deducido), o nil
local echoStacks, echoSeal, echoAt -- sus cargas; deducido: de que sello y desde cuando
-- Deduccion: un golpe solo cuenta si a la vez cambian tus auras (UNIT_AURA llega aunque sea
-- secreto): un fallo, esquiva o parada no guarda Eco y no las toca
local echoSwingAt, echoAuraAt, ConfirmEcho
local ECHO_CONFIRM = 0.4 -- segundos entre el golpe y su cambio de auras, en cualquier orden
local echoIcon, echoAnchor     -- su icono y el marco que lo mueve
local echoLive                 -- lo que ensena el Gestor de Blizzard en combate (puede ser secreto)
local stackedSeal              -- sello con el que se juntaron las cargas (aviso automatico)
local adviceAnchor, adviceIcon
local arcAnchor, arcBody, arcs -- arcBody: los dos lados juntos, crece y encoge con la camara
local previewing = false       -- pestana Posicion abierta: se ve la muestra
local anchor

-- Se ensena la muestra: desbloqueado o con la pestana Posicion abierta
local function Demo()
    return previewing or not db.locked
end

--------------------------------------------------
-- VALORES SECRETOS
--------------------------------------------------
local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- Se puede usar: ni secreto ni nil. IsSecret va primero: comparar un secreto
-- con nil ya es un error.
local function Readable(value)
    if IsSecret(value) then return false end
    return value ~= nil
end

-- Una lista del evento, o vacia si es secreta o no hay
local function List(value)
    if not Readable(value) then return EMPTY end
    return value
end

local function Debug(msg)
    if debugMode then print(BRAND .. "STF|r " .. msg) end
end

--------------------------------------------------
-- QUE ES UN SELLO
--------------------------------------------------
local function CommonPrefix(a, b)
    local i = 0
    while i < #a and i < #b and a:byte(i + 1) == b:byte(i + 1) do i = i + 1 end
    return a:sub(1, i)
end

-- En chino y coreano el nombre comun va al final (正義聖印, 정의의 문장)
local function CommonSuffix(a, b)
    return CommonPrefix(a:reverse(), b:reverse()):reverse()
end

local function BuildSealNames()
    local count = 0
    for _, spellID in ipairs(SEAL_SPELLS) do
        local name = C_Spell.GetSpellName(spellID)
        if name then
            sealNames[name] = true
            sealPrefix = sealPrefix and CommonPrefix(sealPrefix, name) or name
            sealSuffix = sealSuffix and CommonSuffix(sealSuffix, name) or name
            count = count + 1
        end
    end
    for _, spellID in ipairs(NO_ECHO_SPELLS) do
        local name = C_Spell.GetSpellName(spellID)
        if name then noEcho[name] = true end
    end
    for _, spellID in ipairs(ECHO_SPELLS) do
        local name = C_Spell.GetSpellName(spellID)
        if name then echoNames[name] = true end
    end
    -- Con un solo nombre, o un prefijo tan corto que casaria con cualquier cosa,
    -- solo valen los nombres exactos.
    if count < 2 or #sealPrefix < 4 then sealPrefix = nil end
    if count < 2 or #sealSuffix < 4 then sealSuffix = nil end
end

local function IsSeal(name)
    if not Readable(name) then return false end
    return sealNames[name] or (sealPrefix ~= nil and name:sub(1, #sealPrefix) == sealPrefix)
        or (sealSuffix ~= nil and name:sub(-#sealSuffix) == sealSuffix)
end

-- Todos los sellos que conoce el jugador, tambien los nuevos de Forever
local function ScanSpellBook()
    for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
        for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
            local item = C_SpellBook.GetSpellBookItemInfo(slot, Enum.SpellBookSpellBank.Player)
            if item and item.spellID and IsSeal(item.name) then
                knownSeals[item.spellID] = item.name
                sealNames[item.name] = true
            end
        end
    end
end

local function HasEcho(name)
    return name ~= nil and not noEcho[name]
end

local function SealTexture(name)
    return sealTextures[name] or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- Unsealed Wrath aprendido. Sin la funcion (cliente raro) se da por bueno.
local function HasTwistTalent()
    if not C_SpellBook.IsSpellKnown then return true end
    return C_SpellBook.IsSpellKnown(TWIST_TALENT) == true
end

-- Solo por ID, nunca por nombre: el dano del Sello de Orden (y otros efectos
-- del sello) se llama igual que el sello y tambien lanza UNIT_SPELLCAST_SUCCEEDED,
-- asi que por nombre cada golpe con efecto reiniciaba el contador.
local function SealNameForSpell(spellID)
    if not Readable(spellID) then return nil end
    if knownSeals[spellID] then return knownSeals[spellID] end
    if tContains(SEAL_SPELLS, spellID) then return C_Spell.GetSpellName(spellID) end
    return nil
end

-- El EFECTO de un sello al golpear: otro ID con el nombre del sello (el dano
-- del Sello de Orden) o con el de un Eco. UNIT_SPELLCAST_SUCCEEDED del jugador
-- no es secreto, asi que dice cuando salta de verdad (el registro de combate y
-- UNIT_COMBAT si lo son: medido en la beta).
local function SealEffectName(spellID)
    if not Readable(spellID) or SealNameForSpell(spellID) then return nil end
    local name = C_Spell.GetSpellName(spellID)
    if name and (IsSeal(name) or echoNames[name]) then return name end
    return nil
end

--------------------------------------------------
-- ICONOS (uno por sello, por nombre)
--------------------------------------------------
local HideSeal, Layout

-- Segundos truncados, como el tiempo del bufo de Blizzard (su formateador usa
-- Truncate). El contador del Cooldown redondea hacia arriba y marcaba 1 s mas.
local truncSeconds
if C_StringUtil and C_StringUtil.CreateNumericRuleFormatter then
    truncSeconds = C_StringUtil.CreateNumericRuleFormatter()
    truncSeconds:SetBreakpoints({ { threshold = 0, step = 1,
        rounding = Enum.NumericRuleFormatRounding.Down, format = "%d" } })
end

local function TruncateCountdown(cooldown)
    if truncSeconds then pcall(cooldown.SetCountdownFormatter, cooldown, truncSeconds) end
end

-- Aviso de "el sello se acaba". Tipos (expireStyle): pulse = brillo rojo que
-- late, steady = brillo rojo fijo, flash = el icono parpadea, proc = el destello
-- de Blizzard de las habilidades activadas. expireIntensity (0,25-1) es su fuerza.
local function AddExpireGlow(icon, size)
    size = size or ICON_SIZE
    icon.expire = icon:CreateTexture(nil, "OVERLAY")
    icon.expire:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    icon.expire:SetBlendMode("ADD")
    icon.expire:SetVertexColor(1, 0.15, 0.1)
    icon.expire:SetPoint("CENTER")
    icon.expire:SetSize(size * 1.8, size * 1.8)
    icon.expire:Hide()
    -- Destello de Blizzard (Blizzard_ActionBar, tambien en Forever); si la
    -- plantilla no existiera, ese tipo usa el brillo que late.
    local ok, proc = pcall(CreateFrame, "Frame", nil, icon, "ActionButtonSpellAlertTemplate")
    if ok and proc then
        proc:SetSize(size * 1.4, size * 1.4)
        proc:SetPoint("CENTER")
        proc:Hide()
        icon.proc = proc
    end
end

-- Muestra el aviso del tipo elegido, o lo quita (on = false)
local function SetExpireAlert(icon, on, now)
    local style, power = db.expireStyle, db.expireIntensity
    if style == "proc" and not icon.proc then style = "pulse" end
    local glow = on and (style == "pulse" or style == "steady")
    icon.expire:SetShown(glow)
    if glow then
        icon.expire:SetAlpha(power * (style == "pulse" and 0.6 + 0.4 * math.sin(now * 8) or 1))
    end
    local flash = on and style == "flash"
    icon.texture:SetAlpha(flash and 1 - power * 0.8 * (0.5 + 0.5 * math.sin(now * 10)) or 1)
    if icon.proc then
        local proc = on and style == "proc"
        if proc then
            icon.proc:SetAlpha(power)
            if not icon.proc:IsShown() then
                icon.proc:Show()
                icon.proc.ProcLoop:Play()
            end
        elseif icon.proc:IsShown() then
            icon.proc.ProcLoop:Stop()
            icon.proc:Hide()
        end
    end
end

-- Enciende el aviso si al icono le quedan expireTime s o menos (endsAt nil = sin tiempo)
local function UpdateExpireGlow(icon, endsAt, now)
    local left = endsAt and endsAt - now
    SetExpireAlert(icon, db.expireGlow and left and left > 0 and left <= db.expireTime, now)
end

-- Borde: un color solido detras del icono que asoma borderSize px por cada lado
local allIcons = {}
local function ApplyBorder(icon)
    local border, size, c = icon.border, db.borderSize, db.borderColor
    border:SetShown(db.border)
    if db.borderSeal then
        border:SetColorTexture(unpack(ns.SealColor(icon.colorSeal)))
    else
        border:SetColorTexture(c.r, c.g, c.b)
    end
    border:ClearAllPoints()
    border:SetPoint("TOPLEFT", -size, size)
    border:SetPoint("BOTTOMRIGHT", size, -size)
end
local function ApplyBorders()
    for _, icon in ipairs(allIcons) do ApplyBorder(icon) end
end

-- De que sello es lo que ensena un icono, para el color de su borde
local function SetIconSeal(icon, name)
    if icon.colorSeal == name then return end
    icon.colorSeal = name
    ApplyBorder(icon)
end

-- Icono con cuenta atras grande y amarilla, como la de OmniCC en los WeakAuras
local function BuildIcon(parent, size, fontSize)
    local icon = CreateFrame("Frame", nil, parent)
    icon:SetSize(size, size)
    icon.border = icon:CreateTexture(nil, "BACKGROUND")
    allIcons[#allIcons + 1] = icon
    ApplyBorder(icon)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetAllPoints()
    icon.texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon.cooldown = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    icon.cooldown:SetAllPoints()
    icon.cooldown:SetReverse(true)
    icon.cooldown:SetDrawEdge(false)
    icon.cooldown:SetHideCountdownNumbers(false)
    local countdown = icon.cooldown:GetCountdownFontString()
    countdown:SetFont(STANDARD_TEXT_FONT, fontSize, "OUTLINE")
    countdown:SetTextColor(1, 0.82, 0)
    return icon
end

local function AcquireIcon()
    local icon = table.remove(pool)
    if not icon then
        icon = BuildIcon(anchor, ICON_SIZE, 18)
        TruncateCountdown(icon.cooldown)
        AddExpireGlow(icon)
        -- Se acabo el tiempo: el sello expiro (tambien cubre retiradas que
        -- llegaron secretas y no se pudieron leer).
        icon.cooldown:SetScript("OnCooldownDone", function(self)
            local parent = self:GetParent()
            if parent.hasTimer and parent.sealName then
                HideSeal(parent.sealName)
                Layout()
            end
        end)
    end
    icon:Show()
    return icon
end

-- Sello de muestra en el bloque mientras se coloca, si no hay ninguno de verdad
local function UpdateSealDemo()
    local demo = anchor.demo
    local show = Demo() and #order == 0
    if show and not demo:IsShown() then
        demo.startAt = GetTime()
        demo.cooldown:SetCooldown(demo.startAt, DEFAULT_DURATION)
    end
    demo:SetShown(show)
end

Layout = function()
    for i, name in ipairs(order) do
        local icon = icons[name]
        icon:ClearAllPoints()
        icon:SetPoint("LEFT", anchor, "LEFT", (i - 1) * (ICON_SIZE + SPACING), 0)
    end
    UpdateSealDemo()
end

local function ShowSeal(name, texture)
    local icon = icons[name]
    if not icon then
        icon = AcquireIcon()
        icon.sealName = name
        icons[name] = icon
        order[#order + 1] = name
        SetIconSeal(icon, name)
    end
    if Readable(texture) then
        icon.texture:SetTexture(texture)
        sealTextures[name] = texture
    end
    return icon
end

HideSeal = function(name)
    local icon = icons[name]
    if not icon then return end
    icon:Hide()
    SetExpireAlert(icon, false)
    -- El temporizador se para antes de volver al pool: un OnCooldownDone tardio
    -- no debe quitar el sello que reutilice este icono.
    icon.hasTimer = false
    icon.cooldown:Clear()
    icon.sealName, icon.auraInstanceID, icon.castAt, icon.auraEndsAt = nil, nil, nil, nil
    if activeSeal == name then activeSeal = nil end
    pool[#pool + 1] = icon
    icons[name] = nil
    for i = #order, 1, -1 do
        if order[i] == name then table.remove(order, i) end
    end
end

-- Solo un sello activo a la vez
local function HideOtherSeals(name)
    for i = #order, 1, -1 do
        if order[i] ~= name then HideSeal(order[i]) end
    end
end

-- En combate no se puede preguntar: GetAuraDataByAuraInstanceID da error
-- ("Auras cannot be accessed when secret while tainted"). Se da por buena y al
-- salir de combate FullScan relee todo.
local function AuraExists(id)
    if C_Secrets.ShouldAurasBeSecret() then return true end
    local data = C_UnitAuras.GetAuraDataByAuraInstanceID("player", id)
    if IsSecret(data) then return true end
    return data ~= nil
end

-- La duracion de un sello es fija: solo crece. Asi un eco corto con el mismo
-- nombre, o un aura a medias, no la estropea.
local function Learn(name, total)
    if Readable(total) and total > (db.durations[name] or 0) then
        db.durations[name] = total
        Debug(("aprendido %s = %.1f s"):format(name, total))
    end
end

local function SealDuration(name)
    return db.durations[name] or DEFAULT_DURATION
end

-- Cuando se acaba el sello de un icono, o nil si no se sabe (un aura secreta sin
-- lanzamiento visto, o un sello permanente)
local function SealEnd(name, icon)
    if not icon.hasTimer then return nil end
    return icon.castAt and icon.castAt + SealDuration(name) or icon.auraEndsAt
end

-- Si el aura es legible, aprende de paso su duracion real
-- Solo fuera de combate: en combate el aura puede ser secreta o haber cambiado
-- de ID tras relanzar, y consultarla podria fallar.
local function LearnFromAura(name, id)
    if C_Secrets.ShouldAurasBeSecret() or not AuraExists(id) then return end
    local duration = C_UnitAuras.GetAuraDuration("player", id)
    if not duration or duration:HasSecretValues() or duration:IsZero() then return end
    Learn(name, duration:GetTotalDuration())
end

local function StartTimer(name)
    local icon = icons[name]
    if not icon then return end
    local cooldown = icon.cooldown
    if icon.castAt then
        -- Lanzado por el jugador: su duracion desde el lanzamiento. Relanzar un
        -- sello lo renueva entero, asi que es exacto y no depende de nada secreto.
        -- El temporizador va PRIMERO: nada de lo que venga despues puede
        -- impedir que un relanzamiento lo reinicie.
        cooldown:SetCooldown(icon.castAt, SealDuration(name))
        icon.hasTimer = true
        Debug(("%s: %.1f s desde el lanzamiento"):format(name, SealDuration(name)))
        if icon.auraInstanceID then LearnFromAura(name, icon.auraInstanceID) end
    elseif icon.auraInstanceID then
        -- Sin lanzamiento visto (p. ej. tras /reload): el tiempo del aura
        local duration = C_UnitAuras.GetAuraDuration("player", icon.auraInstanceID)
        -- HasSecretValues nunca es secreto (ReturnsNeverSecret). Con valores
        -- secretos el objeto solo se le pasa al Cooldown, sin preguntarle nada.
        if duration:HasSecretValues() then
            cooldown:SetCooldownFromDurationObject(duration)
            icon.hasTimer = true
            Debug(name .. ": tiempo del aura (secreto)")
            return
        end
        local isZero = duration:IsZero()
        if isZero then
            -- Sello permanente: sin temporizador (uno de 0 s acabaria al momento)
            icon.hasTimer = false
            cooldown:Clear()
            Debug(name .. ": sin duracion")
            return
        end
        cooldown:SetCooldownFromDurationObject(duration)
        icon.hasTimer = true
        Learn(name, duration:GetTotalDuration())
        Debug(name .. ": tiempo del aura")
    else
        icon.hasTimer = false
        cooldown:Clear()
        Debug(name .. ": sin tiempo")
    end
end

-- El aura que seguiamos ya no esta. Si el sello se acaba de relanzar, sigue con
-- el tiempo del lanzamiento; si no, se fue (expiro o se sustituyo).
local function LoseAura(name)
    local icon = icons[name]
    if icon.castAt and GetTime() - icon.castAt < RECAST_GRACE then
        icon.auraInstanceID = nil
        StartTimer(name)
    else
        Debug(name .. ": su aura ya no esta")
        HideSeal(name)
    end
end

-- Un aura con nombre de sello. Si no es el sello activo (el ultimo lanzado) es
-- un eco o un resto del cambio: se ignora.
local function TrackAura(aura)
    local name = aura.name
    if not IsSeal(name) then return end
    if activeSeal and name ~= activeSeal then
        Debug(name .. ": ignorada (el sello activo es " .. activeSeal .. ")")
        return
    end
    activeSeal = name
    local icon = ShowSeal(name, aura.icon)
    local id = aura.auraInstanceID
    if Readable(id) then icon.auraInstanceID = id end
    local endsAt = aura.expirationTime
    if Readable(endsAt) and endsAt > 0 then icon.auraEndsAt = endsAt end
    HideOtherSeals(name)
    StartTimer(name)
end

--------------------------------------------------
-- EVENTOS
--------------------------------------------------
-- Relee las auras (fuera de combate son legibles). Si hay varias con nombre de
-- sello, gana el activo; si no se sabe cual es, la de mas duracion (un eco dura
-- menos que el sello).
local function FullScan()
    -- Justo al salir de combate (o tras /reload en combate) las auras aun son
    -- secretas y GetUnitAuras da error: se deja todo como esta y se reintenta.
    local ok, auras = pcall(C_UnitAuras.GetUnitAuras, "player", "HELPFUL")
    if not ok then
        Debug("auras aun secretas: se relee en 0,5 s")
        C_Timer.After(0.5, FullScan)
        return
    end
    -- HideSeal borra el sello activo y cuando se lanzo: se guardan antes
    local wanted = activeSeal
    local wantedCastAt = wanted and icons[wanted] and icons[wanted].castAt
    for i = #order, 1, -1 do HideSeal(order[i]) end
    local best, bestTotal
    for _, aura in ipairs(List(auras)) do
        local name, id = aura.name, aura.auraInstanceID
        if IsSeal(name) and Readable(id) then
            if name == wanted then
                best = aura
                break
            end
            local total = C_UnitAuras.GetAuraDuration("player", id):GetTotalDuration()
            total = Readable(total) and total or 0
            if not best or total > bestTotal then best, bestTotal = aura, total end
        end
    end
    activeSeal = nil
    if best then
        TrackAura(best)
        local icon = icons[best.name]
        if icon and best.name == wanted and wantedCastAt then
            icon.castAt = wantedCastAt
            StartTimer(best.name)
        end
    end
    Layout()
end

-- Repasa los sellos seguidos por su aura: sigue ahi -> tiempo al dia; no -> fuera
local function RefreshTracked()
    for i = #order, 1, -1 do
        local name = order[i]
        local icon = icons[name]
        if icon.auraInstanceID then
            if AuraExists(icon.auraInstanceID) then StartTimer(name) else LoseAura(name) end
        end
    end
end

-- /stf debug: aparece un Eco de Twist of Light (si su aura se puede leer)
local function DebugEcho(aura)
    local name, id = aura.name, aura.auraInstanceID
    if not Readable(name) or not echoNames[name] then return end
    if Readable(id) then echoIDs[id] = name end
    Debug("eco: " .. name)
end

-- /stf debug: dano que recibe el objetivo (UNIT_COMBAT), para ver si el del
-- sello llega aparte y legible. Sagrado (2) justo tras el golpe = sello o Eco.
local function DebugUnitCombat(action, amount, school)
    if not debugMode then return end
    if IsSecret(action) or IsSecret(amount) or IsSecret(school) then
        -- Aunque sea secreto, cuantos llegan y cuando dice algo: un golpe con
        -- sello deberia traer dos (arma + Sagrado) casi a la vez.
        Debug("objetivo: UNIT_COMBAT secreto, " .. (swingStart and ("%.2f s tras tu golpe"):format(GetTime() - swingStart) or "sin golpe"))
        return
    end
    local since = swingStart and ("%.2f s tras tu golpe"):format(GetTime() - swingStart) or "sin golpe"
    Debug(("objetivo: %s %s, escuela %s%s, %s"):format(tostring(action), tostring(amount),
        tostring(school), school == HOLY and " (Sagrado)" or "", since))
end

local ApplyEcho

-- Las auras de los Ecos no son secretas (medido en la beta). Si el juego las
-- marcara secretas, GetPlayerAuraBySpellID no daria nada: entonces el Eco se
-- deduce de los golpes (DeduceEcho).
local function EchoAurasReadable()
    for _, spellID in ipairs(ECHO_SPELLS) do
        if C_Secrets.ShouldSpellAuraBeSecret(spellID) then return false end
    end
    return true
end

-- Cargas de un aura: su numero, o el texto que da el juego si fuera secreto
local function AuraStacks(aura)
    local count = aura.applications
    if Readable(count) then return count end
    local id = aura.auraInstanceID
    if not Readable(id) or not C_UnitAuras.GetAuraApplicationDisplayCount then return nil end
    local ok, text = pcall(C_UnitAuras.GetAuraApplicationDisplayCount, "player", id, 1, ECHO_MAX)
    return ok and text or nil
end

-- Se pueden leer ahora: fuera de combate siempre (ShouldSpellAuraBeSecret dice
-- si lo seria en combate, no si lo es ya)
local function EchoReadableNow()
    return not C_Secrets.ShouldAurasBeSecret() or EchoAurasReadable()
end

-- Nombre del sello que guarda un Eco, para seguir deduciendo desde lo leido
local function EchoSealName(echoID)
    local sealID = ECHO_SEALS[echoID]
    if sealID then return C_Spell.GetSpellName(sealID) end
    for _, name in pairs(knownSeals) do
        if not sealNames[name] then return name end
    end
end

-- El Eco con mas cargas manda (tras cambiar de sello puede haber dos un momento).
-- Devuelve true si ha leido el aura de verdad.
local function ScanEchoes()
    if not EchoReadableNow() then return end
    local best, bestCount, bestID
    for _, spellID in ipairs(ECHO_SPELLS) do
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
        if not ok or IsSecret(aura) then return end
        if aura then
            local count = AuraStacks(aura)
            local n = type(count) == "number" and count or 1
            if not best or n > bestCount then best, bestCount, bestID = aura, n, spellID end
        end
    end
    if best then
        echoTex = Readable(best.icon) and best.icon or C_Spell.GetSpellTexture(bestID)
        local count = AuraStacks(best)
        echoStacks = type(count) == "number" and math.max(count, 1) or count
        -- Se guarda de que sello es y desde cuando: borrarlo hacia que el siguiente
        -- combate (deducido) volviera a contar desde 1
        echoSeal = EchoSealName(bestID)
        local expires = best.expirationTime
        echoAt = Readable(expires) and expires > 0 and expires - ECHO_DURATION or GetTime()
        Debug(("eco activo: %s x%s"):format(C_Spell.GetSpellName(bestID) or bestID, tostring(bestCount)))
    else
        echoTex, echoStacks, echoSeal, echoAt = nil, nil, nil, nil
    end
    ApplyEcho(best and best.auraInstanceID)
    return true
end

local function OnUnitAura(info)
    if echoIcon and ScanEchoes() then
        echoSwingAt = nil -- el aura leida ya incluye ese golpe
    else
        echoAuraAt = GetTime()
        if ConfirmEcho then ConfirmEcho() end
    end
    if not Readable(info) then
        Debug("UNIT_AURA sin datos legibles")
        RefreshTracked()
        Layout()
        return
    end
    local full = info.isFullUpdate
    if IsSecret(full) then
        Debug("UNIT_AURA con datos secretos")
    elseif full then
        -- En combate, con las auras secretas, releer todo borraria los sellos
        -- que no se pueden reconocer: solo se refresca lo que ya se sigue.
        if C_Secrets.ShouldAurasBeSecret() then RefreshTracked() else FullScan() end
        Layout()
        return
    end
    for _, aura in ipairs(List(info.addedAuras)) do
        if debugMode then DebugEcho(aura) end
        TrackAura(aura)
    end
    for _, id in ipairs(List(info.removedAuraInstanceIDs)) do
        if Readable(id) and echoIDs[id] then
            Debug("eco consumido: " .. echoIDs[id])
            echoIDs[id] = nil
        end
        if Readable(id) then
            for _, name in ipairs(order) do
                if icons[name].auraInstanceID == id then LoseAura(name) break end
            end
        end
    end
    RefreshTracked()
    Layout()
end

local function OnSealCast(spellID)
    local name = SealNameForSpell(spellID)
    if not name then return end
    Debug(("lanzado %s (%s)"):format(name, tostring(spellID)))
    activeSeal = name
    local icon = ShowSeal(name, C_Spell.GetSpellTexture(spellID))
    icon.castAt = GetTime()
    HideOtherSeals(name)
    -- El contador se reinicia ANTES de tocar ninguna aura: en combate el aura
    -- vieja puede ser secreta o haber desaparecido, y si consultarla falla
    -- (error oculto) el relanzamiento no reiniciaria nada.
    StartTimer(name)
    Layout()
    -- El aura se renueva justo despues del lanzamiento: se relee entonces
    C_Timer.After(RECAST_REFRESH, function()
        if icons[name] then
            RefreshTracked()
            Layout()
        end
    end)
    -- En combate no devuelve nada (el aura es secreta). Ojo: nada de "x and y"
    -- aqui, que con x = nil deja un false que pasaria por un ID valido.
    local aura = C_UnitAuras.GetPlayerAuraBySpellID(spellID)
    local id
    if Readable(aura) then id = aura.auraInstanceID end
    if Readable(id) then
        icon.auraInstanceID = id
    elseif icon.auraInstanceID and not AuraExists(icon.auraInstanceID) then
        icon.auraInstanceID = nil
    end
end

--------------------------------------------------
-- ELEMENTOS MOVILES
--------------------------------------------------
-- Bloque de sellos, barra de golpe, iconos de golpe, del Eco y de cambio, y arco: cada uno con
-- su punto y su tamano en la BD. Las posiciones van en la escala del propio
-- marco, como al arrastrar. "beside": donde va sin posicion guardada.
local POSITIONS = {
    seals = { point = "point", x = "x", y = "y", scale = "scale" },
    swing = { point = "swingPoint", x = "swingX", y = "swingY", scale = "swingScale",
        beside = function(f) f:SetPoint("BOTTOM", anchor, "TOP", 0, 6) end },
    hit = { point = "hitPoint", x = "hitX", y = "hitY", scale = "hitScale" },
    echo = { point = "echoPoint", x = "echoX", y = "echoY", scale = "echoScale",
        beside = function(f) f:SetPoint("LEFT", anchor, "RIGHT", SPACING, 0) end },
    advice = { point = "advicePoint", x = "adviceX", y = "adviceY", scale = "adviceScale",
        beside = function(f) f:SetPoint("TOP", anchor, "BOTTOM", 0, -20) end },
    arc = { point = "arcPoint", x = "arcX", y = "arcY", scale = "arcScale" },
}

local function Place(pos)
    local f = pos.frame
    f:ClearAllPoints()
    if db[pos.point] then
        f:SetPoint(db[pos.point], UIParent, db[pos.point], db[pos.x], db[pos.y])
    else
        pos.beside(f)
    end
end

-- Se arrastra (cuando Demo() le activa el raton) y guarda donde se suelta
local function MakeMovable(f, what)
    local pos = POSITIONS[what]
    pos.frame = f
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        db[pos.point], db[pos.x], db[pos.y] = point, x, y
        if ns.RefreshOptions then ns.RefreshOptions() end
    end)
    f:SetScale(db[pos.scale])
    Place(pos)
end

-- Fondo violeta y rotulo "<nombre> - Arrastra para mover" mientras se coloca
local function AddDragHint(f, text, withBg)
    if withBg then
        f.bg = f:CreateTexture(nil, "BACKGROUND")
        f.bg:SetAllPoints()
        f.bg:SetColorTexture(0.84, 0.59, 1, 0.35)
    end
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.label:SetPoint("BOTTOM", f, "TOP", 0, 2)
    f.label:SetText(BRAND .. text .. "|r - " .. L.DRAG_HINT)
end

local function ShowDragHint(f, on)
    f:EnableMouse(on)
    if f.bg then f.bg:SetShown(on) end
    f.label:SetShown(on)
end

--------------------------------------------------
-- TEMPORIZADOR DE GOLPE Y TWIST
--------------------------------------------------
-- Linea roja: ultimo GCD (GCD s antes del golpe)
local function UpdateTicks()
    if not swingDuration or swingDuration <= 0 then return end
    local tick, fraction = swingBar.gcdTick, (swingDuration - GCD) / swingDuration
    tick:SetShown(fraction > 0)
    if fraction > 0 then
        tick:ClearAllPoints()
        tick:SetPoint("TOP", swingBar, "TOPLEFT", SWING_WIDTH * fraction, 0)
        tick:SetPoint("BOTTOM", swingBar, "BOTTOMLEFT", SWING_WIDTH * fraction, 0)
    end
end

-- Crece y encoge como el personaje al acercar o alejar la camara. arcZoomRef es la
-- distancia que habia al activarlo: con ella el arco queda como lo dejo el jugador.
local ZOOM_MIN, ZOOM_MAX = 0.5, 2 -- de lejos se siguen leyendo los segundos y de cerca no tapa todo
local function UpdateArcZoom()
    local scale = 1
    local zoom
    if db.arcZoom and GetCameraZoom then zoom = GetCameraZoom() end
    if Readable(zoom) then
        zoom = math.max(zoom, 1) -- 0 en primera persona
        db.arcZoomRef = db.arcZoomRef or zoom
        scale = math.max(ZOOM_MIN, math.min(ZOOM_MAX, db.arcZoomRef / zoom))
    end
    arcBody:SetScale(scale)
end

-- El arco del sello activo (o el de muestra), con el mismo aviso que el icono
local function UpdateArc(now)
    if not arcs then return end
    local name = activeSeal
    local icon = name and icons[name]
    local demo = not icon and Demo()
    local show = db.arc and (icon ~= nil or demo) and true or false
    for side, arc in pairs(arcs) do
        arc:SetShown(show and (db.arcSide == "both" or db.arcSide == side))
    end
    if not show then return end
    UpdateArcZoom()
    local endsAt, total = nil, DEFAULT_DURATION
    if demo then
        name = C_Spell.GetSpellName(DEMO_SEAL)
        endsAt = anchor.demo.startAt and anchor.demo.startAt + DEFAULT_DURATION
    else
        endsAt, total = SealEnd(name, icon), SealDuration(name)
    end
    local left = endsAt and endsAt - now
    local alert
    if db.expireGlow and left and left <= db.expireTime then
        -- Brillo: fijo, o latiendo; la intensidad es cuanto baja en cada latido
        alert = db.expireStyle == "steady" and 1 or 1 - db.expireIntensity * (0.5 + 0.5 * math.sin(now * 8))
    end
    -- Los segundos, en un solo lado
    for side, arc in pairs(arcs) do
        arc:Update(ns.SealColor(name), left, total, alert,
            side == "left" or db.arcSide == "right")
    end
end

local function UpdateExpireGlows(now)
    for name, icon in pairs(icons) do
        UpdateExpireGlow(icon, SealEnd(name, icon), now)
    end
    local demo = anchor.demo
    if demo:IsShown() then UpdateExpireGlow(demo, demo.startAt + DEFAULT_DURATION, now) end
end

-- Cargas de verdad en combate, copiadas del Gestor de Blizzard. Sin el gestor
-- preparado, echoLive es nil y quedan las deducidas.
local LIVE_EVERY = 0.1 -- segundos entre copias
local liveAt = 0
local function UpdateEchoLive(now)
    if not echoIcon or now - liveAt < LIVE_EVERY then return end
    liveAt = now
    ns.CDM.HideIcon(db.echoIcon)
    local before = echoLive
    echoLive = not EchoReadableNow() and ns.CDM.State() or nil
    if not echoLive then
        if before then ApplyEcho() end
        return
    end
    if not echoLive.active then
        -- No hay Eco. Si se acaba de deducir uno, el gestor puede ir un instante por detras
        if echoAt and now - echoAt > 0.5 then echoTex, echoStacks, echoSeal, echoAt = nil, nil, nil, nil end
        echoLive = nil
    elseif Readable(echoLive.count) and echoSeal then
        echoStacks = tonumber(echoLive.count) or 1 -- vacio = 1 carga
    end
    ApplyEcho()
end

-- Textura de un sello del libro, o nil si el jugador no lo tiene
local function KnownTexture(name)
    for spellID, known in pairs(knownSeals) do
        if known == name then return C_Spell.GetSpellTexture(spellID) end
    end
end

-- Que sello toca lanzar, o nil. Con las cargas juntas, el otro; cuando el golpe
-- con ese las ha gastado, otra vez el primero.
-- ponytail: en combate cuenta las cargas deducidas (las del gestor son secretas),
-- asi que puede ir una por delante o por detras.
local function AdvisedSeal()
    if not (db.advice and swingStart and HasTwistTalent()) then return nil end
    local main = db.adviceMain ~= "auto" and db.adviceMain or stackedSeal
    if not main then return nil end
    local command, righteousness = C_Spell.GetSpellName(20375), C_Spell.GetSpellName(21084)
    local swap = db.adviceSwap
    if swap == "auto" then swap = main == command and righteousness or command end
    if swap == main or not (KnownTexture(main) and KnownTexture(swap)) then return nil end
    if activeSeal == main then
        local ready = echoSeal == main and Readable(echoStacks) and (tonumber(echoStacks) or 1) >= db.adviceAt
        return ready and swap or nil
    end
    -- Con otro sello puesto y las cargas aun sin gastar: falta el golpe
    if activeSeal and echoSeal == main then return nil end
    return main
end

local function UpdateAdvice()
    if not adviceIcon then return end
    local seal = AdvisedSeal()
    local show = (seal ~= nil or db.advice and Demo()) and true or false
    if show then
        adviceIcon.texture:SetTexture(seal and KnownTexture(seal) or C_Spell.GetSpellTexture(DEMO_SEAL))
        SetIconSeal(adviceIcon, seal or C_Spell.GetSpellName(DEMO_SEAL))
    end
    if show == adviceIcon:IsShown() then return end
    adviceIcon:SetShown(show)
    local proc = adviceIcon.proc
    if proc then
        proc:SetShown(show)
        if show then proc.ProcLoop:Play() else proc.ProcLoop:Stop() end
    end
end

-- El reloj de todo va en el bloque (siempre visible), no en la barra: asi
-- funciona aunque la barra este desactivada.
local ARC_STEP, arcAt = 0.05, 0 -- 20 veces/s: a 30 s de sello, menos de medio pixel cada vez
local function OnSwingUpdate()
    local now = GetTime()
    UpdateExpireGlows(now)
    if now - arcAt >= ARC_STEP then
        arcAt = now
        UpdateArc(now)
    end
    UpdateEchoLive(now)
    UpdateAdvice()
    -- Eco deducido: sus 15 s sin golpes
    if echoAt and now - echoAt > ECHO_DURATION then
        echoTex, echoStacks, echoSeal, echoAt = nil, nil, nil, nil
        ApplyEcho()
    end
    if not swingStart then return end
    local elapsed = now - swingStart
    -- Sin golpes un rato (fin del combate, sin objetivo): se esconde
    if elapsed > swingDuration + 1 then
        swingStart = nil
        if not Demo() then swingBar:Hide() end
        return
    end
    if swingBar:IsShown() then
        swingBar:SetValue(math.min(elapsed / swingDuration, 1))
        swingBar.text:SetFormattedText("%.1f", math.max(swingDuration - elapsed, 0))
    end
end

local function ApplySwingBar()
    -- Al colocarla (Demo) se ensena aunque no haya golpes
    local enabled = db.twistEnabled and db.swingBar
    local show = enabled and (swingStart ~= nil or Demo())
    swingBar:SetShown(show)
    ShowDragHint(swingBar, enabled and Demo())
    if Demo() and not swingStart then
        swingDuration = swingDuration or 3.5
        UpdateTicks()
        swingBar:SetValue(0.7)
        swingBar.text:SetText("1.0")
    end
end

local function Tick(r, g, b)
    local tick = swingBar:CreateTexture(nil, "OVERLAY")
    tick:SetWidth(2)
    tick:SetColorTexture(r, g, b, 1)
    return tick
end

local function CreateSwingBar()
    swingBar = CreateFrame("StatusBar", "SealTimersForeverSwingBar", UIParent)
    swingBar:SetSize(SWING_WIDTH, SWING_HEIGHT)
    MakeMovable(swingBar, "swing")
    AddDragHint(swingBar, L.SWING_BAR)
    swingBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    swingBar:SetStatusBarColor(0.8, 0.75, 0.05)
    swingBar:SetMinMaxValues(0, 1)
    swingBar.bg = swingBar:CreateTexture(nil, "BACKGROUND")
    swingBar.bg:SetAllPoints()
    swingBar.bg:SetColorTexture(0.1, 0.1, 0.45, 0.9)
    swingBar.gcdTick = Tick(1, 0.1, 0.1)
    swingBar.text = swingBar:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    swingBar.text:SetPoint("CENTER")
    swingBar:Hide()
    anchor:SetScript("OnUpdate", OnSwingUpdate)
end

-- Iconos de golpe: el sello activo y, si el golpe aplica un twist, tambien el
-- anterior (el Eco), con HIT_DURATION s de cuenta atras.
local ApplyHitAnchor

local function CreateHitIcon(index)
    local hit = BuildIcon(hitAnchor, HIT_SIZE, 16)
    hit:SetPoint("LEFT", hitAnchor, "LEFT", (index - 1) * (HIT_SIZE + SPACING), 0)
    hit.cooldown:SetScript("OnCooldownDone", function(self)
        self:GetParent():Hide()
        -- Colocandolo, tras un golpe de verdad vuelve la muestra
        if Demo() then ApplyHitAnchor() end
    end)
    hit:Hide()
    return hit
end

-- Lo que salta en un mismo golpe (sello, su efecto, el Eco) se junta: hasta
-- dos iconos, sin repetir.
local hitTextures, hitAt = {}, nil
local function AddHit(texture, name)
    if not (db.twistEnabled and db.hitIcon) then return end
    local now = GetTime()
    if not hitAt or now - hitAt > HIT_GROUP then
        wipe(hitTextures)
        hitAt = now
    end
    if tContains(hitTextures, texture) or #hitTextures >= #hitIcons then return end
    hitTextures[#hitTextures + 1] = texture
    SetIconSeal(hitIcons[#hitTextures], name)
    for i = 1, #hitIcons do hitIcons[i]:Hide() end
    for i, tex in ipairs(hitTextures) do
        local hit = hitIcons[i]
        hit.texture:SetTexture(tex)
        hit.cooldown:SetCooldown(hitAt, HIT_DURATION)
        hit:Show()
    end
end

ApplyHitAnchor = function()
    local enabled = db.twistEnabled and db.hitIcon
    local demo = enabled and Demo()
    ShowDragHint(hitAnchor, demo)
    -- Muestra: un golpe con twist (sello activo y su Eco), sin cuenta atras
    for i, hit in ipairs(hitIcons) do
        if demo then
            hit.texture:SetTexture(C_Spell.GetSpellTexture(DEMO_HITS[i]))
            SetIconSeal(hit, C_Spell.GetSpellName(DEMO_HITS[i]))
            hit.cooldown:Clear()
        end
        hit:SetShown(demo)
    end
end

local function CreateHitAnchor()
    hitAnchor = CreateFrame("Frame", "SealTimersForeverHitAnchor", UIParent)
    hitAnchor:SetSize(HIT_SIZE, HIT_SIZE)
    hitAnchor:SetHitRectInsets(0, -(HIT_SIZE + SPACING), 0, 0) -- tambien el segundo icono
    MakeMovable(hitAnchor, "hit")
    AddDragHint(hitAnchor, L.HIT_ICON, true)
    hitIcons[1], hitIcons[2] = CreateHitIcon(1), CreateHitIcon(2)
    ApplyHitAnchor()
end

-- Unsealed Wrath sin poder leer su aura: el golpe con otro sello gasta las
-- cargas guardadas, y luego guarda una del sello activo (hasta ECHO_MAX).
-- ponytail: un golpe fallado que coincida con otro cambio de auras cuenta igual
-- (UNIT_COMBAT es secreto en combate); se corrige al salir de combate (ScanEchoes).
local function DeduceEcho()
    if not HasTwistTalent() then return end
    if echoSeal and echoSeal ~= activeSeal then echoSeal, echoStacks = nil, nil end
    if activeSeal and HasEcho(activeSeal) then
        echoStacks = echoSeal == activeSeal and math.min((tonumber(echoStacks) or 0) + 1, ECHO_MAX) or 1
        echoSeal, echoAt = activeSeal, GetTime()
        if echoStacks >= db.adviceAt then stackedSeal = activeSeal end
    end
    echoTex = echoSeal and SealTexture(echoSeal) or nil
    if not echoSeal then echoAt = nil end
    ApplyEcho()
end

-- Golpe pendiente y cambio de auras a menos de ECHO_CONFIRM: el golpe acerto y se cuenta
ConfirmEcho = function()
    if not (echoSwingAt and echoAuraAt) or math.abs(echoSwingAt - echoAuraAt) > ECHO_CONFIRM then return end
    echoSwingAt = nil
    DeduceEcho()
end

local function OnSwing(duration, swingType)
    if swingType ~= MAIN_HAND or not Readable(duration) or duration <= 0 then return end
    Debug(("golpe (%.1f s)"):format(duration))
    -- Twist acertado: entre el golpe anterior y este se cambio desde un sello
    -- con Eco, asi que este golpe aplica el sello anterior ademas del nuevo.
    local twisted = sealAtLastSwing and activeSeal and activeSeal ~= sealAtLastSwing
        and HasEcho(sealAtLastSwing) and HasTwistTalent()
    if twisted then
        Debug(("twist: %s -> %s"):format(sealAtLastSwing, activeSeal))
        if db.twistEnabled and db.twistSound then PlaySound(SOUNDKIT.MAP_PING) end
    end
    -- Un sello cuyo efecto ya se ha visto (Orden: salta por probabilidad) solo
    -- sale cuando salta, con OnSealEffect. El resto, en cada golpe.
    if activeSeal and not db.effectSeals[activeSeal] then AddHit(SealTexture(activeSeal), activeSeal) end
    if twisted and not db.effectSeals[sealAtLastSwing] then AddHit(SealTexture(sealAtLastSwing), sealAtLastSwing) end
    -- Si el aura se lee, manda su UNIT_AURA; si llega ya secreto, se deduce con ConfirmEcho
    echoSwingAt = GetTime()
    if not EchoReadableNow() then ConfirmEcho() end
    sealAtLastSwing = activeSeal
    swingStart, swingDuration = GetTime(), duration
    UpdateTicks()
    ApplySwingBar()
end

-- El efecto de un sello ha saltado de verdad: su icono de golpe. El sello queda
-- marcado (db.effectSeals) y desde entonces solo sale cuando salta.
local function SinceSwing()
    return swingStart and ("%.2f s tras tu golpe"):format(GetTime() - swingStart) or "sin golpe"
end

local function OnSealEffect(spellID)
    local name = SealEffectName(spellID)
    if debugMode and not name and Readable(spellID) and not SealNameForSpell(spellID) then
        Debug(("hechizo %s (%d), %s"):format(C_Spell.GetSpellName(spellID) or "?", spellID, SinceSwing()))
    end
    if not name then return end
    Debug(("efecto de %s (%d), %s"):format(name, spellID, SinceSwing()))
    db.effectSeals[name] = true
    AddHit(sealTextures[name] or C_Spell.GetSpellTexture(spellID), name)
end

-- Icono del Eco, en su propio marco (a la derecha del bloque si no se ha
-- movido), mientras exista, con sus cargas y sus 15 s. No depende del
-- interruptor de twist: hay quien usa la barra de golpe de Blizzard y solo
-- quiere el Eco. Con la muestra (pestana Posicion o desbloqueado) se ve uno de
-- Orden con 3 cargas. auraID: el aura leida, para su tiempo exacto.
ApplyEcho = function(auraID)
    local demo = db.echoIcon and Demo()
    local live = echoLive
    local real = live ~= nil or echoTex ~= nil
    local show = db.echoIcon and (real or Demo())
    if show then
        -- Lo de live no se compara ni se pregunta: puede ser secreto
        if live then
            echoIcon.texture:SetTexture(live.texture)
            echoIcon.count:SetText(live.count)
        else
            echoIcon.texture:SetTexture(echoTex or C_Spell.GetSpellTexture(DEMO_HITS[2]))
            local count = echoStacks
            if not real then count = ECHO_MAX end
            echoIcon.count:SetText(count) -- puede ser secreto o nil: sin preguntar por el
        end
        SetIconSeal(echoIcon, real and echoSeal or not real and C_Spell.GetSpellName(DEMO_HITS[2]) or nil)
        local cooldown = echoIcon.cooldown
        -- El tiempo del gestor es el exacto; el nuestro, desde el ultimo golpe visto
        local copyTime = live ~= nil and live.time ~= nil
        cooldown:SetHideCountdownNumbers(copyTime)
        echoIcon.time:SetShown(copyTime)
        if copyTime then echoIcon.time:SetText(live.time) end
        if auraID ~= nil and Readable(auraID) then
            local ok, duration = pcall(C_UnitAuras.GetAuraDuration, "player", auraID)
            if ok and duration then cooldown:SetCooldownFromDurationObject(duration) end
        elseif real and echoAt then
            cooldown:SetCooldown(echoAt, ECHO_DURATION)
        else
            cooldown:Clear()
        end
    end
    echoIcon:SetShown(show)
    ShowDragHint(echoAnchor, demo)
end

local function CreateEchoIcon()
    echoAnchor = CreateFrame("Frame", "SealTimersForeverEchoAnchor", UIParent)
    echoAnchor:SetSize(ICON_SIZE, ICON_SIZE)
    MakeMovable(echoAnchor, "echo")
    AddDragHint(echoAnchor, L.ECHO_ICON, true)
    echoIcon = BuildIcon(echoAnchor, ICON_SIZE, 18)
    echoIcon:SetAllPoints()
    TruncateCountdown(echoIcon.cooldown)
    echoIcon.label = echoIcon:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    echoIcon.label:SetPoint("TOPLEFT", echoIcon, "TOPLEFT", 2, -2)
    echoIcon.label:SetText(BRAND .. L.ECHO .. "|r")
    -- Cargas de Unsealed Wrath, abajo a la derecha como las del bufo de Blizzard
    echoIcon.count = echoIcon:CreateFontString(nil, "OVERLAY")
    echoIcon.count:SetFont(STANDARD_TEXT_FONT, 16, "OUTLINE")
    echoIcon.count:SetPoint("BOTTOMRIGHT", echoIcon, "BOTTOMRIGHT", -1, 2)
    -- Los segundos copiados del Gestor de Blizzard, donde van los nuestros
    echoIcon.time = echoIcon:CreateFontString(nil, "OVERLAY")
    echoIcon.time:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
    echoIcon.time:SetTextColor(1, 0.82, 0)
    echoIcon.time:SetPoint("CENTER")
    echoIcon:Hide()
end

local function CreateAdviceIcon()
    adviceAnchor = CreateFrame("Frame", "SealTimersForeverAdviceAnchor", UIParent)
    adviceAnchor:SetSize(ICON_SIZE, ICON_SIZE)
    MakeMovable(adviceAnchor, "advice")
    AddDragHint(adviceAnchor, L.ADVICE, true)
    -- El rotulo a la derecha: encima esta el del bloque de sellos
    adviceAnchor.label:ClearAllPoints()
    adviceAnchor.label:SetPoint("LEFT", adviceAnchor, "RIGHT", 6, 0)
    adviceIcon = BuildIcon(adviceAnchor, ICON_SIZE, 18)
    adviceIcon:SetAllPoints()
    AddExpireGlow(adviceIcon) -- de aqui sale el destello de Blizzard (proc)
    adviceIcon:Hide()
end

-- Un solo marco para los dos lados, centrado en el personaje: asi se mueven juntos
local function ApplyArc()
    arcAnchor:SetSize(db.arcGap, 256)
    arcBody:SetSize(db.arcGap, 256)
    if not db.arcZoom then db.arcZoomRef = nil end -- al reactivarlo se mide otra vez
    ShowDragHint(arcAnchor, db.arc and Demo())
    -- Ocupa el centro de la pantalla: apagado no puede quedarse con los clics
    arcAnchor:EnableMouse(db.arc and Demo() and true or false)
    -- Sin iconos de sello el bloque sigue ahi (lleva el reloj), pero no se ve
    anchor:SetAlpha((db.sealIcon or Demo()) and 1 or 0)
    UpdateArc(GetTime())
end

local function CreateArcs()
    arcAnchor = CreateFrame("Frame", "SealTimersForeverArcAnchor", UIParent)
    arcAnchor:SetFrameStrata("LOW") -- ocupa mucho: al colocar, los demas quedan encima
    MakeMovable(arcAnchor, "arc")
    AddDragHint(arcAnchor, L.ARC_HEADER, true)
    arcAnchor.bg:SetAlpha(0.3)
    arcBody = CreateFrame("Frame", nil, arcAnchor)
    arcBody:SetPoint("CENTER")
    arcs = { left = ns.CreateArc(arcBody, false), right = ns.CreateArc(arcBody, true) }
    arcs.left:SetPoint("LEFT")
    arcs.right:SetPoint("RIGHT")
    ApplyArc()
end

--------------------------------------------------
-- BLOQUE MOVIL
--------------------------------------------------
-- Arrastrar, el fondo, el rotulo y la muestra: desbloqueado o con la pestana
-- Posicion abierta
local function ApplyLock()
    ShowDragHint(anchor, Demo())
    UpdateSealDemo()
    if swingBar then ApplySwingBar() end
    if hitAnchor then ApplyHitAnchor() end
    if echoIcon then ApplyEcho() end
    if adviceIcon then
        ShowDragHint(adviceAnchor, db.advice and Demo())
        UpdateAdvice()
    end
    if arcs then ApplyArc() end
end

local function SetPreview(on)
    previewing = on
    ApplyLock()
end

-- Posicion al pixel (pestana Posicion). Los deslizadores van en pixeles de
-- pantalla desde el centro; db guarda el punto en la escala de cada marco, como
-- al arrastrar.
local function Round(value) return math.floor(value + 0.5) end

local function GetOffset(what)
    local pos = POSITIONS[what]
    local scale = db[pos.scale]
    if db[pos.point] == "CENTER" then return Round(db[pos.x] * scale), Round(db[pos.y] * scale) end
    -- Arrastrado (otro punto de anclaje) o pegado al bloque: se mide donde quedo
    local x, y = pos.frame:GetCenter()
    if not x then return 0, 0 end -- ponytail: sin colocar aun, sale en 0
    local cx, cy = UIParent:GetCenter()
    return Round(x * scale - cx), Round(y * scale - cy)
end

local function SetOffset(what, x, y)
    local pos = POSITIONS[what]
    local scale = db[pos.scale]
    local ox, oy = GetOffset(what)
    db[pos.point], db[pos.x], db[pos.y] = "CENTER", (x or ox) / scale, (y or oy) / scale
    Place(pos)
end

local function ApplyScale()
    for _, pos in pairs(POSITIONS) do
        if pos.frame then pos.frame:SetScale(db[pos.scale]) end
    end
end

-- Posiciones y tamanos de todo (la barra y el Eco vuelven junto al bloque)
local function ResetPositions()
    for _, pos in pairs(POSITIONS) do
        db[pos.point], db[pos.x], db[pos.y] = DEFAULTS[pos.point], DEFAULTS[pos.x], DEFAULTS[pos.y]
        db[pos.scale] = DEFAULTS[pos.scale]
    end
    ApplyScale()
    for _, pos in pairs(POSITIONS) do Place(pos) end
end

local function GetScale(what) return db[POSITIONS[what].scale] end

-- Cambia el tamano sin moverlo de sitio: se queda donde estaba su centro (lo
-- que va pegado al bloque sigue pegado)
local function SetScale(what, value)
    local pos = POSITIONS[what]
    local x, y = GetOffset(what)
    db[pos.scale] = value
    pos.frame:SetScale(value)
    if db[pos.point] then SetOffset(what, x, y) end
end

local function CreateAnchor()
    anchor = CreateFrame("Frame", "SealTimersForeverAnchor", UIParent)
    anchor:SetSize(ICON_SIZE, ICON_SIZE)
    MakeMovable(anchor, "seals")
    -- Solo se ven al colocarlo: marcan donde va el bloque aunque no haya sellos.
    -- El rotulo va debajo: encima esta la barra de golpe.
    AddDragHint(anchor, L.TITLE, true)
    anchor.label:ClearAllPoints()
    anchor.label:SetPoint("TOP", anchor, "BOTTOM", 0, -2)
    -- Sello de muestra: vuelve a empezar al acabar mientras se coloca
    anchor.demo = BuildIcon(anchor, ICON_SIZE, 18)
    TruncateCountdown(anchor.demo.cooldown)
    anchor.demo:SetPoint("LEFT", anchor, "LEFT", 0, 0)
    anchor.demo.texture:SetTexture(C_Spell.GetSpellTexture(DEMO_SEAL))
    SetIconSeal(anchor.demo, C_Spell.GetSpellName(DEMO_SEAL))
    AddExpireGlow(anchor.demo)
    anchor.demo.cooldown:SetScript("OnCooldownDone", function(self)
        anchor.demo.startAt = GetTime()
        self:SetCooldown(anchor.demo.startAt, DEFAULT_DURATION)
    end)
    anchor.demo:Hide()

    ApplyLock()
    ApplyScale()
end

--------------------------------------------------
-- OPCIONES
--------------------------------------------------
local function Check()
    print(BRAND .. "Seal Timers Forever|r: " .. L.CHECK_HEADER)
    local any = false
    for spellID, name in pairs(knownSeals) do
        any = true
        if C_Secrets.ShouldUnitSpellCastBeSecret("player", spellID) then
            print("  " .. L.CHECK_CAST_SECRET:format(name))
        elseif C_Secrets.ShouldSpellAuraBeSecret(spellID) then
            local seen = db.durations[name]
            print("  " .. L.CHECK_SECRET:format(name, seen and (seen .. " s") or L.NOT_SEEN))
        else
            print("  " .. L.CHECK_OPEN:format(name))
        end
    end
    if not any then print("  " .. L.CHECK_NONE) end
end

-- El panel vive en UI/Options.lua; aqui solo se le pasa lo que necesita
local function CreateOptions()
    local category = ns.CreateOptions({
        db = db, defaults = DEFAULTS,
        ApplyLock = ApplyLock, ApplyScale = ApplyScale, ApplySwingBar = ApplySwingBar,
        ApplyHitAnchor = ApplyHitAnchor, UpdateTicks = UpdateTicks, ApplyEcho = ApplyEcho,
        SetPreview = SetPreview, GetOffset = GetOffset, SetOffset = SetOffset,
        GetScale = GetScale, SetScale = SetScale, ResetPositions = ResetPositions,
        ApplyBorders = ApplyBorders, ApplyArc = ApplyArc,
        -- Sellos conocidos, por nombre y sin repetir (rangos), para los desplegables
        GetSeals = function(echoOnly)
            local list = {}
            for _, name in pairs(knownSeals) do
                if not tContains(list, name) and (not echoOnly or HasEcho(name)) then list[#list + 1] = name end
            end
            table.sort(list)
            return list
        end,
        SealColor = function() return ns.SealColor(C_Spell.GetSpellName(DEMO_SEAL)) end,
        -- Vista previa de las paginas Aviso y Borde: un sello de muestra grande
        CreatePreview = function(parent, size)
            local icon = BuildIcon(parent, size, 24)
            TruncateCountdown(icon.cooldown)
            icon.texture:SetTexture(C_Spell.GetSpellTexture(DEMO_SEAL))
            SetIconSeal(icon, C_Spell.GetSpellName(DEMO_SEAL))
            AddExpireGlow(icon, size)
            return icon
        end,
        UpdateExpireGlow = UpdateExpireGlow,
    })

    SLASH_SEALTIMERSFOREVER1 = "/stf"
    SlashCmdList.SEALTIMERSFOREVER = function(msg)
        local command = (msg or ""):lower():match("^%s*(%S*)")
        if command == "check" then return Check() end
        if command == "debug" then
            debugMode = not debugMode
            print(BRAND .. "Seal Timers Forever|r: " .. (debugMode and L.DEBUG_ON or L.DEBUG_OFF))
            -- Si el juego marca los Ecos como secretos en combate
            Debug("talento Unsealed Wrath: " .. (HasTwistTalent() and "si" or "no"))
            for _, spellID in ipairs(ECHO_SPELLS) do
                Debug(("eco %s (%d): %s en combate"):format(C_Spell.GetSpellName(spellID) or "?", spellID,
                    C_Secrets.ShouldSpellAuraBeSecret(spellID) and "secreto" or "legible"))
            end
            return
        end
        if command == "reset" then
            wipe(db.durations)
            print(BRAND .. "Seal Timers Forever|r: " .. L.RESET_DONE)
            return
        end
        Settings.OpenToCategory(category:GetID())
    end
end

--------------------------------------------------
-- ARRANQUE
--------------------------------------------------
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, arg1, arg2, arg3, arg4, arg5)
    if event == "PLAYER_LOGIN" then
        -- Solo tiene sentido para paladines: en el resto no se crea nada.
        if select(2, UnitClass("player")) ~= "PALADIN" then
            self:UnregisterAllEvents()
            return
        end
        SealTimersForeverDB = SealTimersForeverDB or {}
        db = SealTimersForeverDB
        -- Antes de la 1.10 todo iba con el tamano del bloque: se conserva
        if db.scale and db.swingScale == nil then
            db.swingScale, db.hitScale, db.echoScale = db.scale, db.scale, db.scale
        end
        for key, value in pairs(DEFAULTS) do
            if db[key] == nil then db[key] = value end
        end
        if db.durationsVersion ~= DURATIONS_VERSION then
            db.durations, db.durationsVersion = {}, DURATIONS_VERSION
        end
        db.effectSeals = db.effectSeals or {}
        BuildSealNames()
        ScanSpellBook()
        CreateAnchor()
        CreateSwingBar()
        ApplySwingBar()
        CreateHitAnchor()
        CreateEchoIcon()
        ApplyEcho()
        CreateAdviceIcon()
        CreateArcs()
        ApplyLock()
        CreateOptions()
        -- Una sola vez: como tener las cargas reales en combate
        C_Timer.After(8, function()
            if db.cdmHint or not HasTwistTalent() then return end
            local on, tracked, visible = ns.CDM.Steps()
            if on and tracked ~= false and visible then return end
            db.cdmHint = true
            print(BRAND .. "Seal Timers Forever|r: " .. L.CDM_HINT)
        end)
        self:RegisterUnitEvent("UNIT_AURA", "player")
        self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("SPELLS_CHANGED")
        self:RegisterEvent("PLAYER_SWING")
        self:RegisterUnitEvent("UNIT_COMBAT", "target")
        FullScan()
    elseif event == "UNIT_AURA" then
        OnUnitAura(arg2)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        OnSealCast(arg3)
        OnSealEffect(arg3)
    elseif event == "PLAYER_SWING" then
        OnSwing(arg1, arg2)
    elseif event == "UNIT_COMBAT" then
        DebugUnitCombat(arg2, arg4, arg5)
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- Fuera de combate el siguiente golpe no cuenta como twist
        sealAtLastSwing = nil
        FullScan()
        -- En combate las cargas del Eco se deducen por golpes (cuenta tambien los
        -- fallados): fuera, el aura ya se lee y manda su numero de verdad. Otra vez
        -- al momento por si el aura tarda en dejar de ser secreta.
        if echoIcon then
            ScanEchoes()
            C_Timer.After(0.5, function() if echoIcon then ScanEchoes() end end)
        end
    elseif event == "SPELLS_CHANGED" then
        ScanSpellBook()
    end
end)

--------------------------------------------------
-- API PUBLICA (solo lectura)
--------------------------------------------------
-- Para otros addons (p. ej. Rotation Guide, para saber cuando renovar el
-- sello): el sello activo y cuando se acaba. Va aqui y no en su fichero porque
-- el estado (activeSeal, icons) es local de este.
--
-- expiresAt es en tiempo de GetTime() y solo se da cuando se conoce de verdad:
-- desde un lanzamiento visto. Si el tiempo sale del aura (tras /reload) puede
-- ser secreto, y entonces va a nil aunque el icono lo pinte.
--
-- version solo sube si cambia el significado de algo ya existente; anadir
-- funciones o campos no la sube.
--
--   local api = SealTimersForeverAPI
--   local seal = api and api.version == 1 and api.GetActiveSeal()
--   if seal and seal.expiresAt then print(seal.name, seal.expiresAt - GetTime()) end

SealTimersForeverAPI = {
    version = 1,

    -- { name, texture, castAt, duration, expiresAt, canTwist } o nil sin sello.
    -- castAt / expiresAt: nil si no se vio el lanzamiento (tras /reload).
    GetActiveSeal = function()
        local name = activeSeal
        local icon = name and icons[name]
        if not icon then return nil end
        local duration = SealDuration(name)
        return {
            name = name, texture = sealTextures[name], castAt = icon.castAt, duration = duration,
            expiresAt = icon.castAt and icon.castAt + duration or nil,
            canTwist = HasEcho(name),
        }
    end,

    -- Sellos que conoce el jugador: { { spellID, name }, ... }
    GetKnownSeals = function()
        local out = {}
        for spellID, name in pairs(knownSeals) do out[#out + 1] = { spellID = spellID, name = name } end
        table.sort(out, function(a, b) return a.name < b.name end)
        return out
    end,

    -- Si un nombre de hechizo o aura es un sello (en el idioma del cliente)
    IsSeal = function(name)
        return type(name) == "string" and IsSeal(name) or false
    end,
}

-- Menu de addons del minimapa (## AddonCompartmentFunc del .toc): lo mismo que el comando
function SealTimersForever_OnAddonCompartmentClick()
    local open = SlashCmdList and SlashCmdList.SEALTIMERSFOREVER
    if open then open("") end
end
