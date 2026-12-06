-- ZoneMapQuests: Questie's quest markers on the Shift+M zone map (Blizzard's battlefield map) too - the ones
-- the world map shows, with their icons, colours and fades, hidden ones left out. Hover one for Questie's own
-- tooltip (every quest under the cursor).
--
-- Questie keeps its world-map markers in its HereBeDragons-Pins module (worldmapPins: icon frame -> world
-- position). The zone map gets copies, drawn by a data provider of our own on BattlefieldMapFrame; Questie's
-- icons themselves stay on the world map. The copies follow Questie: refreshed when it adds or removes
-- markers, and every second while the zone map is open (for markers it hides, fades or recolours).
-- They're drawn in Questie's world-map order (turn-ins in front, townsfolk at the back), in a band of frame
-- levels of their own over the map's art and under the party icons and the player arrow.
-- Steps aside when something else already puts HereBeDragons pins on the zone map (Questie gained it).
-- /zmq: on/off; /zmq size 0.5-2 (1 = the size the world map shows them).
local addonName = ...

local TEMPLATE = 'ZoneMapQuestsPin'
local DEFAULT_SIZE, MIN_SIZE, MAX_SIZE = 1, 0.5, 2
local TICK = 1          -- seconds between refreshes while the zone map is open
local SOON = 0.2        -- after Questie adds or removes markers (it adds them in batches, frame by frame)
local SHOW_CURRENT = 0  -- HereBeDragons' HBD_PINS_WORLDMAP_SHOW_CURRENT: only on the marker's own map
local MAP_TYPE = _G.Enum and _G.Enum.UIMapType or {}
local ZONE, DUNGEON, MICRO = MAP_TYPE.Zone or 3, MAP_TYPE.Dungeon or 4, MAP_TYPE.Micro or 5
-- Questie sets each world-map marker's frame level from 2016 (QuestieMap.utils.SetDrawOrder): townsfolk
-- +0-3, quest markers +4-7 (objectives, then quests on offer), turn-ins +8. The copies get 9 levels of
-- their own, in that order.
local QUESTIE_LEVEL, LEVELS = 2016, 9
local AREA_POI, OUR_LEVELS = 'PIN_FRAME_LEVEL_AREA_POI', 'PIN_FRAME_LEVEL_ZONEMAPQUESTS'
local levelType = AREA_POI -- (OUR_LEVELS once they're on the map)

local map, provider, ticker, soon, hooked, steppedAside
local wantX, wantY, keep, drop = {}, {}, {}, {}

local function DB()
	_G.ZoneMapQuestsDB = _G.ZoneMapQuestsDB or {}
	return _G.ZoneMapQuestsDB
end

local function On() return DB().enabled ~= false end

local function Size()
	local s = tonumber(DB().size)
	return s and math.max(MIN_SIZE, math.min(MAX_SIZE, s)) or DEFAULT_SIZE
end

-- One of Questie's modules (nil without Questie).
local function Questie(name)
	local loader = _G.QuestieLoader
	if not (loader and loader.ImportModule) then return nil end
	local ok, mod = pcall(loader.ImportModule, loader, name)
	return ok and mod or nil
end

-- Where a marker falls on a zone-level map (0..1), or nil: Questie's rule for the world map - a marker shows
-- on its own map, and on any other zone map it falls on unless it's for its own map only.
local function Where(data, mapID, HBD)
	local info = HBD.mapData and HBD.mapData[mapID]
	if not (info and type(data) == 'table' and data.x and data.y) then return nil end
	local kind = info.mapType
	if kind ~= ZONE and kind ~= DUNGEON and kind ~= MICRO then return nil end
	if data.uiMapID ~= mapID and data.worldMapShowFlag == SHOW_CURRENT then return nil end
	return HBD:GetZoneCoordinatesFromWorldInstance(data.x, data.y, data.instanceID, mapID)
end

-- A world-map marker the world map would show: not a minimap one, not hidden (Questie's FakeHide), not faded
-- out completely.
local function Showable(icon)
	if type(icon) ~= 'table' or icon.miniMapIcon or icon.hidden or not icon.texture then return false end
	local a = icon.texture.a -- (Questie keeps the colour it sets on the texture)
	if a == nil and icon.texture.GetVertexColor then a = select(4, icon.texture:GetVertexColor()) end
	return (a or 1) > 0
end

local function GlowColor(icon)
	local data = icon.data
	local profile = _G.Questie and _G.Questie.db and _G.Questie.db.profile
	if not (profile and profile.alwaysGlowMap and data and data.ObjectiveData and data.ObjectiveData.Color) then return nil end
	if data.Type == 'available' or data.Type == 'complete' then return nil end
	return data.ObjectiveData.Color
end

-- Where the copy goes in our levels: where Questie has the marker on the world map.
local function Order(icon)
	local level = icon.GetFrameLevel and icon:GetFrameLevel()
	if type(level) ~= 'number' then return 1 end
	return math.max(1, math.min(LEVELS, level - QUESTIE_LEVEL + 1))
end

-- The copy looks like Questie's marker: texture, colour and fade, overlay (an item or object starts the
-- quest), glow, size (times /zmq size), its own alpha (party members' objectives are dimmed) and its place
-- in front of or behind the others.
local function Look(pin)
	local icon, b = pin.icon, pin.button
	local order = Order(icon)
	if pin.order ~= order then
		pin.order = order
		pin:UseFrameLevelType(levelType, order)
		if pin.ApplyFrameLevel then pin:ApplyFrameLevel() end
	end
	local tex = icon.texture
	local w, h = icon:GetSize()
	w, h = (w and w > 0) and w or 16, (h and h > 0) and h or 16
	local s = Size()
	pin:SetSize(w * s, h * s)
	b.texture:SetTexture(tex:GetTexture())
	local r, g, bl, a = tex.r, tex.g, tex.b, tex.a
	if r == nil and tex.GetVertexColor then r, g, bl, a = tex:GetVertexColor() end
	b.texture:SetVertexColor(r or 1, g or 1, bl or 1, a or 1)
	local over = icon.overlayTexture
	local overTex = over and over:IsShown() and over:GetTexture()
	if overTex then
		b.overlay:SetTexture(overTex)
		b.overlay:Show()
	else
		b.overlay:Hide()
	end
	local glow = GlowColor(icon)
	if glow then
		b.glow:SetTexture(_G.Questie.icons and _G.Questie.icons.glow)
		b.glow:SetSize(w * s * 1.13, h * s * 1.13)
		b.glow:SetVertexColor(glow[1], glow[2], glow[3], a or 1)
		b.glow:Show()
	else
		b.glow:Hide()
	end
	pin:SetAlpha(icon:GetAlpha() or 1)
end

-- Hover: Questie's tooltip for the marker, with the markers drawn on or touching it (Questie also adds the
-- ones near it on the world map). Leaving runs Questie's own leave (tooltip hidden, highlights reset).
local function Touching(a, b)
	local ax, ay = a:GetCenter()
	local bx, by = b:GetCenter()
	if not (ax and ay and bx and by) then return false end
	local as, bs = a:GetEffectiveScale() or 1, b:GetEffectiveScale() or 1
	local reach = (a:GetWidth() or 0) * as
	local dx, dy = ax * as - bx * bs, ay * as - by * bs
	return dx * dx + dy * dy <= reach * reach
end

local function Enter(button)
	local pin = button:GetParent()
	local icon, tip = pin.icon, Questie('MapIconTooltip')
	if not (icon and icon.data and tip and tip.ShowOnTooltip) then return end
	local near = {}
	for other in pin:GetMap():EnumeratePinsByTemplate(TEMPLATE) do
		if other ~= pin and other.icon and other.icon.data and Touching(pin, other) then near[#near + 1] = other.icon end
	end
	tip.ShowOnTooltip(icon, _G.GameTooltip, button, near)
end

local function Leave(button)
	local icon = button:GetParent().icon
	local leave = icon and icon.GetScript and icon:GetScript('OnLeave')
	if leave then
		leave(icon)
	else
		_G.GameTooltip:Hide()
	end
end

-- Pins: a holder the map places and scales (like HereBeDragons' own), with a button inside that takes
-- hovers only - clicks reach the map (dragging it, Leatrix Maps' unlock).
local PinMixin = CreateFromMixins(MapCanvasPinMixin)

function PinMixin:OnLoad()
	self:UseFrameLevelType(levelType, 1)
	self:SetScalingLimits(1, 1.0, 1.2)
end

function PinMixin:OnAcquired(icon, x, y)
	self.icon, self.x, self.y = icon, x, y
	self:SetPosition(x, y)
	Look(self)
end

function PinMixin:OnReleased()
	if self.button:IsMouseOver() then Leave(self.button) end
	self.icon, self.order = nil, nil
end

PinMixin.SetPassThroughButtons = function() end -- (HereBeDragons does the same: blocked in combat)

local function NewPin(canvas)
	local pin = Mixin(CreateFrame('Frame', nil, canvas), PinMixin)
	pin:SetSize(16, 16)
	local b = CreateFrame('Button', nil, pin)
	b:SetAllPoints(pin)
	b.glow = b:CreateTexture(nil, 'OVERLAY', nil, -1)
	b.glow:SetPoint('CENTER', b, 'CENTER', 0, 0)
	b.glow:Hide()
	b.texture = b:CreateTexture(nil, 'OVERLAY', nil, 0)
	b.texture:SetAllPoints(b)
	b.overlay = b:CreateTexture(nil, 'OVERLAY', nil, 1)
	b.overlay:SetAllPoints(b)
	b.overlay:Hide()
	b:SetMouseClickEnabled(false)
	b:SetMouseMotionEnabled(true)
	b:SetScript('OnEnter', Enter)
	b:SetScript('OnLeave', Leave)
	pin.button = b
	return pin
end

local function MakePool(m)
	local canvas = m:GetCanvas()
	local pool = CreateUnsecuredRegionPoolInstance and CreateUnsecuredRegionPoolInstance(TEMPLATE) or CreateFramePool('FRAME')
	local function create() return NewPin(canvas) end
	local function reset(_, pin)
		pin:Hide()
		pin:ClearAllPoints()
		pin:OnReleased()
		pin.pinTemplate, pin.owningMap = nil, nil
	end
	pool.parent = canvas
	pool.createFunc, pool.resetFunc = create, reset
	pool.creationFunc, pool.resetterFunc = create, reset -- (older pool names)
	m.pinPools[TEMPLATE] = pool
end

-- Something else puts HereBeDragons pins on the zone map: Questie (or another add-on) does this itself now.
local function Upstream(m)
	for key in pairs(m.pinPools or {}) do
		if key ~= TEMPLATE and type(key) == 'string' and key:find('HereBeDragons') then return key end
	end
	return nil
end

provider = CreateFromMixins(MapCanvasDataProviderMixin)

function provider:RemoveAllData()
	local m = self:GetMap()
	if m then m:RemoveAllPinsByTemplate(TEMPLATE) end
end

-- Pins for the markers on the map now: kept ones moved and restyled, gone ones released, new ones placed.
function provider:RefreshAllData()
	local m = self:GetMap()
	if not m then return end
	local up = Upstream(m)
	if up and not steppedAside then
		steppedAside = up
		print('ZoneMapQuests: something else (' .. up .. ') puts markers on the zone map now - ZoneMapQuests steps aside. It isn\'t needed any more: disable or remove it.')
	end
	local pins, HBD = Questie('HBDPins'), Questie('HBD')
	local list, mapID = pins and pins.worldmapPins, m:GetMapID()
	if steppedAside or not On() or not (list and HBD and HBD.GetZoneCoordinatesFromWorldInstance and mapID) then
		self:RemoveAllData()
		return
	end
	wipe(wantX); wipe(wantY); wipe(keep); wipe(drop)
	for icon, data in pairs(list) do
		if Showable(icon) then
			local x, y = Where(data, mapID, HBD)
			if x and y then wantX[icon], wantY[icon] = x, y end
		end
	end
	for pin in m:EnumeratePinsByTemplate(TEMPLATE) do
		local icon = pin.icon
		local x = icon and wantX[icon]
		if x and not keep[icon] then
			keep[icon] = true
			if x ~= pin.x or wantY[icon] ~= pin.y then
				pin.x, pin.y = x, wantY[icon]
				pin:SetPosition(pin.x, pin.y)
			end
			Look(pin)
		else
			drop[#drop + 1] = pin
		end
	end
	for _, pin in ipairs(drop) do m:RemovePin(pin) end -- (not while going through them)
	for icon, x in pairs(wantX) do
		if not keep[icon] then m:AcquirePin(TEMPLATE, icon, x, wantY[icon]) end
	end
	wipe(drop)
end

local function Refresh()
	if map and map:IsShown() then provider:RefreshAllData() end
end

function provider:OnShow()
	if ticker then ticker:Cancel() end
	ticker = C_Timer.NewTicker(TICK, Refresh)
end

function provider:OnHide()
	if ticker then ticker:Cancel() end
	ticker = nil
end

-- Questie added or removed markers: refresh shortly (once for a whole batch).
local function Soon()
	if soon or not (map and map:IsShown()) then return end
	soon = true
	C_Timer.After(SOON, function()
		soon = nil
		Refresh()
	end)
end

local function HookQuestie()
	if hooked then return end
	local pins = Questie('HBDPins')
	if not (pins and pins.AddWorldMapIconMap) then return end
	hooked = true
	for _, name in ipairs({ 'AddWorldMapIconMap', 'AddWorldMapIconWorld', 'RemoveWorldMapIcon', 'RemoveAllWorldMapIcons' }) do
		if type(pins[name]) == 'function' then hooksecurefunc(pins, name, Soon) end
	end
end

-- Our band of levels, just above the map's own markers (and so under the party icons and the player arrow,
-- whose pins are given their new, higher levels). Without it, the copies share the map's marker level.
local function Level(fl, kind, index)
	local ok, level = pcall(fl.GetValidFrameLevel, fl, kind, index)
	return ok and type(level) == 'number' and level or nil
end

local function OwnLevels(m)
	local fl = m.GetPinFrameLevelsManager and m:GetPinFrameLevelsManager()
	if not (fl and fl.InsertFrameLevelAbove and fl.GetValidFrameLevel) then return AREA_POI end
	if not pcall(fl.InsertFrameLevelAbove, fl, OUR_LEVELS, AREA_POI, LEVELS) then return AREA_POI end
	for _, pool in pairs(m.pinPools) do
		if type(pool) == 'table' and pool.EnumerateActive then
			for pin in pool:EnumerateActive() do
				if type(pin) == 'table' and pin.ApplyFrameLevel then pcall(pin.ApplyFrameLevel, pin) end
			end
		end
	end
	local poi, first, last = Level(fl, AREA_POI, 1), Level(fl, OUR_LEVELS, 1), Level(fl, OUR_LEVELS, LEVELS)
	if poi and first and last and first > poi and last - first == LEVELS - 1 then return OUR_LEVELS end
	return AREA_POI
end

local function Attach()
	local m = _G.BattlefieldMapFrame
	if map or not (m and m.pinPools and m.AddDataProvider) then return end
	map = m
	levelType = OwnLevels(m)
	MakePool(m)
	m:AddDataProvider(provider)
	HookQuestie()
	if m:IsShown() then
		provider:RefreshAllData()
		provider:OnShow()
	end
end

local events = CreateFrame('Frame')
events:RegisterEvent('ADDON_LOADED')
events:RegisterEvent('PLAYER_LOGIN')
events:SetScript('OnEvent', function(_, event, name)
	if event == 'ADDON_LOADED' and name == 'Blizzard_BattlefieldMap' then
		Attach()
	elseif event == 'PLAYER_LOGIN' then
		HookQuestie()
		Attach() -- (the zone map loads on demand: Shift+M, or entering a battleground)
	end
end)

_G.SLASH_ZONEMAPQUESTS1 = '/zmq'
_G.SLASH_ZONEMAPQUESTS2 = '/zonemapquests'
_G.SlashCmdList.ZONEMAPQUESTS = function(msg)
	msg = (msg or ''):lower():gsub('^%s+', ''):gsub('%s+$', '')
	local cmd, arg = msg:match('^(%a*)%s*(.-)$')
	if cmd == 'size' then
		local s = tonumber(arg)
		if s then DB().size = math.max(MIN_SIZE, math.min(MAX_SIZE, s)) end
		Refresh()
		print(('ZoneMapQuests: marker size %.2f (%.1f-%d; 1 = as on the world map)'):format(Size(), MIN_SIZE, MAX_SIZE))
		return
	elseif cmd == '' or cmd == 'on' or cmd == 'off' or cmd == 'toggle' then
		if cmd == 'on' then DB().enabled = true
		elseif cmd == 'off' then DB().enabled = false
		else DB().enabled = not On() end
		Refresh()
		print('ZoneMapQuests: Questie markers on the zone map ' .. (On() and 'on' or 'off')
			.. (steppedAside and ' (stepped aside: something else draws them)' or '')
			.. (not _G.QuestieLoader and ' - Questie isn\'t loaded' or '') .. '; /zmq size N')
		return
	end
	print('ZoneMapQuests: /zmq (on/off), /zmq size 0.5-2')
end
