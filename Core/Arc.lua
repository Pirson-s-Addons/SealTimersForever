-- Arco del sello: una media luna junto al personaje que se vacia de arriba abajo
-- con el tiempo del sello, en el color de cada uno. Las muescas van cada 5 s.
--
-- Texturas blancas de _project/tools/stf_arc.py; la curva de aqui abajo tiene que
-- ser la de ese fichero para que el destello vaya por encima de ella. Vaciarla es
-- recortar la textura: el tiempo se sabe por el lanzamiento, nada de esto es secreto.

local _, ns = ...

local IMG = "Interface\\AddOns\\SealTimersForever\\img\\"
local WIDTH, HEIGHT = 64, 256
local HALF, SAGITTA, LEFT = 116, 40, 12
local RADIUS = (HALF ^ 2 + SAGITTA ^ 2) / (2 * SAGITTA)
local URGENT = { 1, 0.15, 0.1 }

-- Color de cada sello por su ID clasico; un sello nuevo sale en el morado de la marca
local COLORS = {
    [21084] = { 1, 0.82, 0.2 },      -- Rectitud
    [20375] = { 1, 0.45, 0.12 },     -- Orden
    [20423] = { 0.95, 0.2, 0.2 },    -- Furia
    [20164] = { 0.85, 0.85, 0.95 },  -- Justicia
    [20165] = { 1, 1, 0.65 },        -- Luz
    [20166] = { 0.3, 0.6, 1 },       -- Sabiduria
    [21082] = { 0.96, 0.55, 0.73 },  -- Cruzado
}
local DEFAULT_COLOR = { 0.84, 0.59, 1 }
local byName

-- Por nombre (el del cliente): en Forever un sello puede tener varios IDs (rangos)
function ns.SealColor(name)
    if not byName then
        byName = {}
        for spellID, color in pairs(COLORS) do
            local spell = C_Spell.GetSpellName(spellID)
            if spell then byName[spell] = color end
        end
    end
    return name and byName[name] or DEFAULT_COLOR
end

-- La parte de abajo de la textura (share: 1 = entera), en espejo si va a la derecha
local function Crop(texture, share, mirror)
    texture:SetHeight(HEIGHT * share)
    texture:SetTexCoord(mirror and 1 or 0, mirror and 0 or 1, 1 - share, 1)
end

function ns.CreateArc(parent, mirror)
    local arc = CreateFrame("Frame", nil, parent)
    arc:SetSize(WIDTH, HEIGHT)
    local function Layer(file, level, add)
        local texture = arc:CreateTexture(nil, level)
        texture:SetTexture(IMG .. file)
        texture:SetWidth(WIDTH)
        texture:SetPoint("BOTTOM")
        if add then texture:SetBlendMode("ADD") end
        Crop(texture, 1, mirror)
        return texture
    end
    -- Silueta negra detras de todo: sin ella el arco se pierde en la nieve o la arena
    local back = Layer("arc_back", "BACKGROUND")
    back:SetDrawLayer("BACKGROUND", -1)
    back:SetVertexColor(0, 0, 0, 0.8)
    arc.track = Layer("arc", "BACKGROUND")
    arc.glow = Layer("arc_glow", "BORDER", true)
    arc.body = Layer("arc", "ARTWORK")
    arc.spark = arc:CreateTexture(nil, "OVERLAY")
    arc.spark:SetTexture(IMG .. "arc_spark")
    arc.spark:SetBlendMode("ADD")
    arc.spark:SetSize(32, 32)
    -- Segundos, en el hueco de la curva
    arc.text = arc:CreateFontString(nil, "OVERLAY")
    arc.text:SetFont(STANDARD_TEXT_FONT, 22, "THICKOUTLINE")
    arc.text:SetShadowOffset(1, -1)
    arc.text:SetPoint("CENTER", arc, "CENTER", mirror and -14 or 14, 0)

    -- left: segundos que quedan, o nil si no se saben (arco entero, sin destello).
    -- alert: nil, o si se esta acabando, su brillo (0-1): se tine de rojo y parpadea con el.
    function arc:Update(color, left, total, alert, showText)
        local share = left and math.max(0, math.min(1, left / total)) or 1
        local c = alert and URGENT or color
        self.track:SetVertexColor(c[1] * 0.6, c[2] * 0.6, c[3] * 0.6, 0.5)
        self.body:SetVertexColor(c[1], c[2], c[3], alert and 0.15 + 0.85 * alert or 1)
        self.glow:SetVertexColor(c[1], c[2], c[3], alert or 0.55)
        -- La curva no llega a los bordes de la textura: se recorta entre sus puntas
        local tip = HEIGHT / 2 - HALF + 2 * HALF * share
        Crop(self.body, tip / HEIGHT, mirror)
        Crop(self.glow, tip / HEIGHT, mirror)
        self.spark:SetShown(left ~= nil and share > 0 and share < 1)
        local y = tip - HEIGHT / 2
        local x = LEFT + RADIUS - math.sqrt(RADIUS ^ 2 - y ^ 2) + 3
        self.spark:ClearAllPoints()
        self.spark:SetPoint("CENTER", self, mirror and "BOTTOMRIGHT" or "BOTTOMLEFT", mirror and -x or x, tip)
        self.text:SetTextColor(1, alert and 0.3 or 0.82, alert and 0.2 or 0)
        self.text:SetText(showText and left and ("%d"):format(math.floor(math.max(left, 0))) or "")
    end
    return arc
end
