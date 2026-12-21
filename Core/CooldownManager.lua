-- Cargas reales de Colera desellada / Unsealed Wrath en combate.
--
-- En combate un addon no puede leer el aura del Eco, pero el Gestor de
-- reutilizaciones de Blizzard si la ensena, si el jugador ha puesto el talento en
-- "Bufos seguidos". Su texto y su textura se copian tal cual a nuestro icono:
-- SetText y SetTexture admiten valores secretos de un addon, compararlos no. Por
-- eso State devuelve una tabla y quien la usa no mira lo que lleva dentro.

local _, ns = ...

-- Entrada del talento (1310735) en el gestor: CooldownSetSpell del cliente, build
-- 1.60.1, categoria 2 (bufos seguidos, en iconos)
local COOLDOWN_ID = 200341
local HIDDEN = Enum.CooldownViewerVisibleSetting and Enum.CooldownViewerVisibleSetting.Hidden or 2

local CDM = {}
ns.CDM = CDM

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local item
local function IsOurs(frame)
    local id = frame.cooldownID
    return not IsSecret(id) and id == COOLDOWN_ID
end

-- El gestor reparte sus marcos de nuevo al cambiar algo: se comprueba cada vez
local function Find()
    if item and IsOurs(item) then return item end
    if item then item:SetAlpha(1) end -- ahora es de otro bufo
    item = nil
    local viewer = BuffIconCooldownViewer
    if not viewer then return nil end
    for _, frame in ipairs({ viewer:GetChildren() }) do
        if IsOurs(frame) then
            item = frame
            return item
        end
    end
    return nil
end

-- nil: el gestor no sirve (apagado, oculto o sin el talento). Si no:
-- { active, texture, count, time }. active false = no hay Eco. count y time pueden
-- ser secretos; count va vacio con 1 carga (asi lo pinta Blizzard) y time es nil si
-- el jugador ha quitado los numeros al gestor.
function CDM.State()
    local viewer = BuffIconCooldownViewer
    local frame = Find()
    -- Escondido no se actualiza: lo que tenga dentro es viejo
    if not frame or not viewer:IsShown() then return nil end
    local active = frame.isActive
    if IsSecret(active) then return nil end
    if not active then return { active = false } end
    local state = { active = true, texture = frame.Icon:GetTexture(),
        count = frame.Applications.Applications:GetText() }
    if not frame.Cooldown:GetHideCountdownNumbers() then
        state.time = frame.Cooldown:GetCountdownFontString():GetText()
    end
    return state
end

-- Esconde el icono de Blizzard mientras se ve el nuestro. No en el Modo Edicion ni
-- con la ventana del gestor abierta: alli el jugador lo esta buscando.
function CDM.HideIcon(hide)
    local frame = Find()
    if not frame then return end
    local settings = CooldownViewerSettings
    if BuffIconCooldownViewer.isEditing or (settings and settings:IsShown()) then hide = false end
    frame:SetAlpha(hide and 0 or 1)
end

-- Que pasos faltan: encendido, talento en Bufos seguidos, no oculto en el Modo
-- Edicion. tracked es nil si no se puede saber (los iconos estan escondidos ahora).
function CDM.Steps()
    local viewer = BuffIconCooldownViewer
    local on = viewer ~= nil and C_CVar.GetCVarBool("cooldownViewerEnabled") == true
    local visible = viewer ~= nil and viewer.visibleSetting ~= HIDDEN
    local tracked
    if Find() then tracked = true elseif viewer and viewer:IsShown() then tracked = false end
    return on, tracked, visible
end
