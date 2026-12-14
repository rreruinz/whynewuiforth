local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local AssetService = game:GetService("AssetService")

-- =========================================================
-- config
-- =========================================================
local NAME = "Why148"
local TITLE_DIM = "#50505a" -- the "148" in the title
local TOGGLE_KEY = Enum.KeyCode.RightShift
local SCRIPT_URL = "https://raw.githubusercontent.com/rreruinz/whynewuiforth/main/main/why148.lua" -- THIS script (what "Yes" loads), set to your real file
local POPUP_URL = "https://raw.githubusercontent.com/rreruinz/whynewuiforth/main/games/popup.lua"

local COLOR = {
	WINDOW = Color3.fromRGB(13, 13, 15),
	WINDOW_LINE = Color3.fromRGB(34, 34, 39),
	SURFACE = Color3.fromRGB(19, 19, 22), -- tab pill, user chip, cards
	LINE = Color3.fromRGB(33, 33, 38),
	PILL = Color3.fromRGB(32, 32, 37), -- selected tab
	CHIP = Color3.fromRGB(27, 27, 31),
	TEXT = Color3.fromRGB(226, 226, 232),
	TEXT_DIM = Color3.fromRGB(122, 122, 132),
	ICON_ON = Color3.fromRGB(238, 238, 244),
}

local TABS = {
	{ name = "Combat", icon = "aim", left = "Aim Assists", right = "Trigger bot" },
	{ name = "Visuals", icon = "eye", left = "Players", right = "Effects" },
	{ name = "World", icon = "globe", left = "Environment", right = "Lighting" },
	{ name = "Misc", icon = "bomb", left = "Movement", right = "Utility" },
	{ name = "Settings", icon = "gear", left = "Interface", right = "Configs" },
}

local WIN_W, WIN_H = 780, 480
local PAD = 8
local BAR_H = 56
local TAB_W, TAB_H = 92, 40
local TAB_INSET = 4
local CLICK_SOUND_ID = "rbxassetid://88442833509532" -- played when switching tabs
local CLICK_VOLUME = 0.6
local NAV_X = 124 -- where the merged tabs + account pill starts
local CHIP_W = 148 -- account display width

local ICON = 16 -- icon size on screen (px)
local ICON_QUALITY = 3 -- drawn this many times bigger, then shrunk

local LOGO_W, LOGO_H = 36, 13 -- logo size on screen (px)
local LOGO_QUALITY = 4

-- =========================================================
-- remove a previous copy
-- =========================================================
local okEnv, genv = pcall(getgenv)
if not okEnv or type(genv) ~= "table" then
	genv = _G
end
if genv.Why148 and type(genv.Why148.Unload) == "function" then
	pcall(genv.Why148.Unload)
end

-- =========================================================
-- helpers
-- =========================================================
local function make(class, props, parent)
	local obj = Instance.new(class)
	for k, v in pairs(props) do
		obj[k] = v
	end
	obj.Parent = parent
	return obj
end

local function corner(parent, radius)
	return make("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function stroke(parent, color)
	return make("UIStroke", {
		Color = color or COLOR.LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function tween(obj, time, props, style)
	local t = TweenService:Create(obj, TweenInfo.new(time, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

local function guiParent()
	local ok, ui = pcall(function()
		return typeof(gethui) == "function" and gethui() or nil
	end)
	if ok and ui then
		return ui
	end
	local ok2, core = pcall(function()
		return game:GetService("CoreGui")
	end)
	if ok2 and core then
		return core
	end
	return Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- =========================================================
-- png writer (for executors that support writefile)
-- =========================================================
local crcTable = {}
for i = 0, 255 do
	local c = i
	for _ = 1, 8 do
		c = (c % 2 == 1) and bit32.bxor(0xEDB88320, bit32.rshift(c, 1)) or bit32.rshift(c, 1)
	end
	crcTable[i] = c
end

local function crc32(s)
	local crc = 0xFFFFFFFF
	for i = 1, #s do
		crc = bit32.bxor(crcTable[bit32.band(bit32.bxor(crc, s:byte(i)), 0xFF)], bit32.rshift(crc, 8))
	end
	return bit32.bxor(crc, 0xFFFFFFFF)
end

local function adler32(s)
	local a, b = 1, 0
	for i = 1, #s do
		a = (a + s:byte(i)) % 65521
		b = (b + a) % 65521
	end
	return b * 65536 + a
end

local function pngChunk(kind, data)
	return string.pack(">I4", #data) .. kind .. data .. string.pack(">I4", crc32(kind .. data))
end

-- uncompressed RGBA png; raw = every row as bytes, each row starting with a 0 filter byte
local function buildPng(w, h, raw)
	local parts, pos = { "\120\1" }, 1
	while pos <= #raw do
		local len = math.min(65535, #raw - pos + 1)
		parts[#parts + 1] = string.char(pos + len > #raw and 1 or 0)
			.. string.pack("<I2I2", len, bit32.bxor(len, 0xFFFF))
			.. raw:sub(pos, pos + len - 1)
		pos = pos + len
	end
	parts[#parts + 1] = string.pack(">I4", adler32(raw))
	return "\137PNG\r\n\26\n"
		.. pngChunk("IHDR", string.pack(">I4I4", w, h) .. "\8\6\0\0\0")
		.. pngChunk("IDAT", table.concat(parts))
		.. pngChunk("IEND", "")
end

-- =========================================================
-- image loading: png file -> EditableImage -> (caller falls back to pixels)
-- rgba(i) returns r, g, b, a (0..255) for pixel i (0-based)
-- =========================================================
local imageCache = {}

local function applyImage(label, key, w, h, rgba)
	local entry = imageCache[key]
	if not entry then
		entry = {}
		imageCache[key] = entry
	end

	local asset = (typeof(getcustomasset) == "function" and getcustomasset)
		or (typeof(getsynasset) == "function" and getsynasset)
		or nil

	if not entry.asset and asset and typeof(writefile) == "function" then
		pcall(function()
			local rows = {}
			for y = 0, h - 1 do
				local row = { "\0" }
				for x = 0, w - 1 do
					row[#row + 1] = string.char(rgba(y * w + x))
				end
				rows[#rows + 1] = table.concat(row)
			end
			writefile(key, buildPng(w, h, table.concat(rows)))
			entry.asset = asset(key)
		end)
	end
	if entry.asset then
		label.Image = entry.asset
		return true
	end

	return (pcall(function()
		if not entry.editable then
			local img = AssetService:CreateEditableImage({ Size = Vector2.new(w, h) })
			local buf = buffer.create(w * h * 4)
			for i = 0, w * h - 1 do
				local r, g, b, a = rgba(i)
				buffer.writeu8(buf, i * 4, r)
				buffer.writeu8(buf, i * 4 + 1, g)
				buffer.writeu8(buf, i * 4 + 2, b)
				buffer.writeu8(buf, i * 4 + 3, a)
			end
			img:WritePixelsBuffer(Vector2.zero, Vector2.new(w, h), buf)
			entry.editable = img
		end
		if not pcall(function()
			label.ImageContent = Content.fromObject(entry.editable)
		end) then
			entry.editable.Parent = label -- older API
		end
	end))
end

-- =========================================================
-- icon shapes (distance fields on a 100x100 grid; below 0 = inside)
-- =========================================================
local function circle(cx, cy, radius)
	return function(x, y)
		return math.sqrt((x - cx) ^ 2 + (y - cy) ^ 2) - radius
	end
end

local function line(x1, y1, x2, y2, thickness)
	local dx, dy = x2 - x1, y2 - y1
	return function(x, y)
		local t = math.clamp(((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy), 0, 1)
		return math.sqrt((x - x1 - dx * t) ^ 2 + (y - y1 - dy * t) ^ 2) - thickness / 2
	end
end

local function box(cx, cy, half, degrees, radius)
	local cos, sin = math.cos(math.rad(degrees)), math.sin(math.rad(degrees))
	return function(x, y)
		local dx, dy = x - cx, y - cy
		local qx = math.abs(dx * cos + dy * sin) - half + radius
		local qy = math.abs(dy * cos - dx * sin) - half + radius
		local outside = math.sqrt(math.max(qx, 0) ^ 2 + math.max(qy, 0) ^ 2)
		return outside + math.min(math.max(qx, qy), 0) - radius
	end
end

local function union(...)
	local shapes = { ... }
	return function(x, y)
		local d = math.huge
		for _, shape in ipairs(shapes) do
			d = math.min(d, shape(x, y))
		end
		return d
	end
end

local function subtract(base, hole)
	return function(x, y)
		return math.max(base(x, y), -hole(x, y))
	end
end

local function intersect(a, b)
	return function(x, y)
		return math.max(a(x, y), b(x, y))
	end
end

-- any closed shape from points: { {x, y}, ... }
local function polygon(points)
	return function(x, y)
		local n = #points
		local d = (x - points[1][1]) ^ 2 + (y - points[1][2]) ^ 2
		local s, j = 1, n
		for i = 1, n do
			local ax, ay, bx, by = points[i][1], points[i][2], points[j][1], points[j][2]
			local ex, ey, wx, wy = bx - ax, by - ay, x - ax, y - ay
			local t = math.clamp((wx * ex + wy * ey) / (ex * ex + ey * ey), 0, 1)
			local px, py = wx - ex * t, wy - ey * t
			d = math.min(d, px * px + py * py)
			local c1, c2, c3 = y >= ay, y < by, ex * wy > ey * wx
			if (c1 and c2 and c3) or (not c1 and not c2 and not c3) then
				s = -s
			end
			j = i
		end
		return s * math.sqrt(d)
	end
end

-- point(t) returns x, y for t from 0 to 1
local function curve(thickness, point)
	local segments = {}
	local lastX, lastY = point(0)
	for step = 1, 20 do
		local x, y = point(step / 20)
		table.insert(segments, line(lastX, lastY, x, y, thickness))
		lastX, lastY = x, y
	end
	return union(table.unpack(segments))
end

-- four-point sparkle: a square with a circle bitten out of each corner
local function sparkle(cx, cy, half)
	local shape = box(cx, cy, half, 0, 0)
	for _, x in ipairs({ -half, half }) do
		for _, y in ipairs({ -half, half }) do
			shape = subtract(shape, circle(cx + x, cy + y, half * 0.9))
		end
	end
	return shape
end

local ICON_SHAPES = {
	aim = function()
		return union(
			subtract(circle(50, 50, 36), circle(50, 50, 25)),
			line(50, 8, 50, 29, 11),
			line(50, 71, 50, 92, 11),
			line(8, 50, 29, 50, 11),
			line(71, 50, 92, 50, 11),
			circle(50, 50, 9)
		)
	end,

	eye = function()
		local almond = intersect(circle(50, 68.6, 49.6), circle(50, 31.4, 49.6))
		return union(
			subtract(almond, circle(50, 50, 22)),
			subtract(circle(50, 50, 13), circle(44, 44, 6.5))
		)
	end,

	globe = function()
		local lines = { line(0, 50, 100, 50, 7) }
		for _, side in ipairs({ -1, 1 }) do
			table.insert(lines, curve(7, function(t)
				return 50 + side * 20 * math.sin(math.pi * t), 50 - 46 * math.cos(math.pi * t)
			end))
		end
		return subtract(circle(50, 50, 44), union(table.unpack(lines)))
	end,

	bomb = function()
		local shine = curve(8, function(t)
			local angle = math.rad(188 + 74 * t)
			return 43 + 23 * math.cos(angle), 59 + 23 * math.sin(angle)
		end)
		return union(
			subtract(circle(43, 59, 35), shine),
			box(66, 36, 12, 45, 3), -- cap
			sparkle(85, 15, 14)
		)
	end,

	gear = function()
		local parts = { circle(50, 50, 32) }
		for tooth = 0, 5 do
			local degrees = tooth * 60 - 90
			local angle = math.rad(degrees)
			table.insert(parts, box(50 + 33 * math.cos(angle), 50 + 33 * math.sin(angle), 12, degrees, 6))
		end
		return subtract(union(table.unpack(parts)), circle(50, 50, 15))
	end,
}

-- how solid a pixel is, 0..1
local function coverage(shape, column, row, resolution)
	local step = 100 / resolution
	return math.clamp(0.5 - shape((column + 0.5) * step, (row + 0.5) * step) / step, 0, 1)
end

-- backup when no image mode works: one tiny Frame per pixel
local function pixelIcon(shape, parent)
	local holder = make("Frame", {
		Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.fromOffset(ICON, ICON), AnchorPoint = Vector2.new(0, 0.5),
	}, parent)
	local pixels = {}
	for row = 0, ICON - 1 do
		for column = 0, ICON - 1 do
			local alpha = coverage(shape, column, row, ICON)
			if alpha > 0.05 then
				pixels[#pixels + 1] = make("Frame", {
					Size = UDim2.fromOffset(1, 1), Position = UDim2.fromOffset(column, row),
					BackgroundColor3 = COLOR.TEXT_DIM, BackgroundTransparency = 1 - alpha, BorderSizePixel = 0,
				}, holder)
			end
		end
	end
	local tint = make("Color3Value", { Value = COLOR.TEXT_DIM }, holder)
	tint.Changed:Connect(function(color)
		for _, pixel in ipairs(pixels) do
			pixel.BackgroundColor3 = color
		end
	end)
	return {
		Frame = holder,
		Paint = function(color)
			tint.Value = color
		end,
		Tween = function(color)
			tween(tint, 0.15, { Value = color })
		end,
	}
end

-- returns { Frame, Paint(color), Tween(color) }
local function buildIcon(kind, parent)
	local shape = ICON_SHAPES[kind]()
	local res = ICON * ICON_QUALITY

	local label = make("ImageLabel", {
		Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.fromOffset(ICON, ICON), AnchorPoint = Vector2.new(0, 0.5), ImageColor3 = COLOR.TEXT_DIM,
	}, parent)

	local ok = applyImage(label, "Why148Icon_" .. kind .. "_" .. res .. ".png", res, res, function(i)
		local row, column = math.floor(i / res), i % res
		return 255, 255, 255, math.floor(coverage(shape, column, row, res) * 255 + 0.5)
	end)

	if ok then
		return {
			Frame = label,
			Paint = function(color)
				label.ImageColor3 = color
			end,
			Tween = function(color)
				tween(label, 0.15, { ImageColor3 = color })
			end,
		}
	end

	label:Destroy()
	return pixelIcon(shape, parent)
end

-- =========================================================
-- logo: four ribbons drawn into one white image, shading baked into alpha
-- =========================================================
local ART_X, ART_Y, ART_W = 30, 123, 520 -- artwork window: left edge, vertical centre, width

local function slab(topY, topX, width, botY, botX)
	return polygon({ { topX, topY }, { topX + width, topY }, { botX + width, botY }, { botX, botY } })
end

local function ramp(y0, y1, from, to)
	return function(_, y)
		return from + (to - from) * math.clamp((y - y0) / (y1 - y0), 0, 1)
	end
end

-- drawn back to front. shade = brightness, fade = see-through amount
local LOGO_LAYERS = {
	{ shape = slab(38, 35, 93, 208, 135), shade = ramp(38, 208, 1, 0.82) }, -- left \
	{ shape = slab(52, 205, 92, 208, 352), shade = ramp(52, 208, 1, 0.85) }, -- big middle \
	{
		shape = slab(38, 440, 108, 208, 400), -- right /, fades out to the left and down
		shade = function()
			return 1
		end,
		fade = function(x, y)
			return math.clamp((x - 370) / 170, 0.05, 1) * (1 - 0.6 * math.clamp((y - 38) / 170, 0, 1))
		end,
	},
	{ shape = slab(52, 210, 62, 208, 160), shade = ramp(52, 208, 0.8, 0.6) }, -- middle / (fold)
}

local function logoPixel(col, row, pw)
	local unit = ART_W / pw
	local x = ART_X + (col + 0.5) * unit
	local y = ART_Y - ART_W * LOGO_H / LOGO_W / 2 + (row + 0.5) * unit
	local alpha, tone = 0, 0
	for _, layer in ipairs(LOGO_LAYERS) do
		local a = math.clamp(0.5 - layer.shape(x, y) / unit, 0, 1) * (layer.fade and layer.fade(x, y) or 1)
		if a > 0 then
			local newAlpha = a + alpha * (1 - a)
			tone = (layer.shade(x, y) * a + tone * alpha * (1 - a)) / newAlpha
			alpha = newAlpha
		end
	end
	return 255, 255, 255, math.floor(alpha * tone * 255 + 0.5)
end

local function drawLogo(label)
	local pw, ph = LOGO_W * LOGO_QUALITY, LOGO_H * LOGO_QUALITY
	return applyImage(label, "Why148Logo_" .. pw .. "x" .. ph .. ".png", pw, ph, function(i)
		return logoPixel(i % pw, math.floor(i / pw), pw)
	end)
end

-- =========================================================
-- window
-- =========================================================
local gui = make("ScreenGui", {
	Name = NAME, ResetOnSpawn = false, IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 100,
}, guiParent())

local clickSound = make("Sound", {
	Name = "TabClick", SoundId = CLICK_SOUND_ID, Volume = CLICK_VOLUME,
}, gui)

local scale = make("UIScale", { Scale = 1 }, gui)
local function updateScale()
	local view = gui.AbsoluteSize
	scale.Scale = math.max(0.5, math.min(1, view.X / (WIN_W + 40), view.Y / (WIN_H + 40)))
end
updateScale()

local window = make("Frame", {
	Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(WIN_W, WIN_H), BackgroundColor3 = COLOR.WINDOW, BorderSizePixel = 0,
}, gui)
corner(window, 14)
stroke(window, COLOR.WINDOW_LINE)

-- ---------------------------------------------------------
-- top bar: invisible. Only the logo, tab pill and user chip
-- are drawn, floating straight on the window background.
-- ---------------------------------------------------------
local bar = make("Frame", {
	Name = "TopBar", Position = UDim2.fromOffset(PAD, PAD), Size = UDim2.new(1, -PAD * 2, 0, BAR_H),
	BackgroundTransparency = 1, BorderSizePixel = 0,
}, window)

-- logo + name (left)
local mark = make("ImageLabel", {
	Name = "Logo", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 4, 0.5, 0),
	Size = UDim2.fromOffset(LOGO_W, LOGO_H), BackgroundTransparency = 1, BorderSizePixel = 0,
	ImageColor3 = Color3.new(1, 1, 1),
}, bar)
if not drawLogo(mark) then
	mark:Destroy()
	make("TextLabel", {
		Name = "Logo", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 4, 0.5, 0),
		Size = UDim2.fromOffset(LOGO_W, LOGO_H), BackgroundTransparency = 1, Text = "w",
		Font = Enum.Font.GothamBold, TextSize = 22, TextColor3 = Color3.new(1, 1, 1),
	}, bar)
end

make("TextLabel", {
	Name = "Title", BackgroundTransparency = 1, Position = UDim2.fromOffset(52, 0), Size = UDim2.fromOffset(70, BAR_H),
	Text = 'why<font color="' .. TITLE_DIM .. '">148</font>', RichText = true,
	Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = COLOR.TEXT,
	TextXAlignment = Enum.TextXAlignment.Left,
}, bar)

-- one pill: tabs on the left, account display on the right
local tabBar = make("Frame", {
	Name = "Tabs", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, NAV_X, 0.5, 0),
	Size = UDim2.new(1, -NAV_X - 4, 0, TAB_H + TAB_INSET * 2),
	BackgroundColor3 = COLOR.SURFACE, BorderSizePixel = 0,
}, bar)
corner(tabBar, 12)
stroke(tabBar)

local activePill = make("Frame", {
	Name = "ActivePill", Position = UDim2.fromOffset(TAB_INSET, TAB_INSET), Size = UDim2.fromOffset(TAB_W, TAB_H),
	BackgroundColor3 = COLOR.PILL, BorderSizePixel = 0, ZIndex = 1,
}, tabBar)
corner(activePill, 9)

-- account display (right side of the same pill, same height as a tab)
local me = Players.LocalPlayer

local chip = make("Frame", {
	Name = "User", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -TAB_INSET, 0.5, 0),
	Size = UDim2.fromOffset(CHIP_W, TAB_H), BackgroundTransparency = 1, BorderSizePixel = 0,
}, tabBar)

local avatar = make("ImageLabel", {
	Name = "Avatar", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 5, 0.5, 0),
	Size = UDim2.fromOffset(30, 30), BackgroundColor3 = COLOR.CHIP, BorderSizePixel = 0, Image = "",
}, chip)
corner(avatar, 99)
make("TextLabel", {
	BackgroundTransparency = 1, Position = UDim2.fromOffset(44, 0), Size = UDim2.new(1, -52, 1, 0),
	Text = me and me.DisplayName or "User", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = COLOR.TEXT,
	TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
}, chip)

task.spawn(function()
	local ok, img = pcall(function()
		return Players:GetUserThumbnailAsync(me.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
	end)
	if ok and avatar.Parent then
		avatar.Image = img
	end
end)

-- ---------------------------------------------------------
-- pages (two empty cards per tab)
-- ---------------------------------------------------------
local bodyY = PAD * 2 + BAR_H
local cardW = math.floor((WIN_W - PAD * 3) / 2)
local cardH = WIN_H - bodyY - PAD

local function makeCard(parent, x, title)
	local card = make("Frame", {
		Name = "Card", Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(cardW, cardH),
		BackgroundColor3 = COLOR.SURFACE, BorderSizePixel = 0,
	}, parent)
	corner(card, 12)
	stroke(card)
	local label = make("TextLabel", {
		Name = "Title", BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 16),
		Text = title, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = COLOR.TEXT_DIM,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, card)
	local body = make("Frame", {
		Name = "Body", BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = UDim2.fromOffset(14, 36), Size = UDim2.new(1, -28, 1, -50),
	}, card)
	return { Card = card, Title = label, Body = body }
end

local pages, buttons = {}, {}
local current = nil

local function tabPosition(index)
	return UDim2.fromOffset(TAB_INSET + (index - 1) * TAB_W, TAB_INSET)
end

local function selectTab(name)
	if not buttons[name] or current == name then
		return
	end
	local first = current == nil
	current = name

	for tabName, b in pairs(buttons) do
		local on = tabName == name
		tween(b.text, 0.15, { TextColor3 = on and COLOR.TEXT or COLOR.TEXT_DIM })
		b.icon.Tween(on and COLOR.ICON_ON or COLOR.TEXT_DIM)
		pages[tabName].Frame.Visible = on
	end

	local target = tabPosition(buttons[name].index)
	if first then
		activePill.Position = target
	else
		tween(activePill, 0.22, { Position = target }, Enum.EasingStyle.Quint)
		clickSound:Play()
		for _, card in ipairs({ pages[name].Left, pages[name].Right }) do
			card.Title.TextTransparency = 1
			tween(card.Title, 0.25, { TextTransparency = 0 })
		end
	end
end

for i, tab in ipairs(TABS) do
	local page = make("Frame", {
		Name = tab.name, BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(PAD, bodyY),
		Size = UDim2.fromOffset(WIN_W - PAD * 2, cardH), Visible = false,
	}, window)
	pages[tab.name] = {
		Frame = page,
		Left = makeCard(page, 0, tab.left),
		Right = makeCard(page, cardW + PAD, tab.right),
	}

	local button = make("TextButton", {
		Name = tab.name, AutoButtonColor = false, Text = "", BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = tabPosition(i), Size = UDim2.fromOffset(TAB_W, TAB_H), ZIndex = 2,
	}, tabBar)

	local icon = buildIcon(tab.icon, button)
	icon.Frame.Position = UDim2.new(0, 12, 0.5, 0)
	icon.Frame.ZIndex = 3
	icon.Paint(COLOR.TEXT_DIM)

	local text = make("TextLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -38, 1, 0),
		Text = tab.name, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = COLOR.TEXT_DIM,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
	}, button)

	buttons[tab.name] = { button = button, icon = icon, text = text, index = i }

	button.MouseEnter:Connect(function()
		if current ~= tab.name then
			tween(text, 0.12, { TextColor3 = COLOR.TEXT })
			icon.Tween(COLOR.TEXT)
		end
	end)
	button.MouseLeave:Connect(function()
		if current ~= tab.name then
			tween(text, 0.12, { TextColor3 = COLOR.TEXT_DIM })
			icon.Tween(COLOR.TEXT_DIM)
		end
	end)
	button.Activated:Connect(function()
		selectTab(tab.name)
	end)
end

selectTab(TABS[1].name)

-- ---------------------------------------------------------
-- dragging (top bar) and show / hide
-- ---------------------------------------------------------
local connections = {}
local dragging, dragStart, startPos = false, nil, nil

local function isPointer(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

bar.InputBegan:Connect(function(input)
	if isPointer(input) then
		dragging = true
		dragStart = Vector2.new(input.Position.X, input.Position.Y)
		startPos = window.Position
	end
end)

connections[#connections + 1] = UserInputService.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local delta = (Vector2.new(input.Position.X, input.Position.Y) - dragStart) / scale.Scale
		window.Position = UDim2.new(
			startPos.X.Scale, startPos.X.Offset + delta.X,
			startPos.Y.Scale, startPos.Y.Offset + delta.Y
		)
	end
end)

connections[#connections + 1] = UserInputService.InputEnded:Connect(function(input)
	if isPointer(input) then
		dragging = false
	end
end)

local shown = true
local home = window.Position

local function setShown(on)
	if on == shown then
		return
	end
	shown = on
	if on then
		window.Visible = true
		window.Position = UDim2.new(home.X.Scale, home.X.Offset, home.Y.Scale, home.Y.Offset + 14)
		tween(window, 0.3, { Position = home }, Enum.EasingStyle.Quint)
	else
		home = window.Position
		window.Visible = false
	end
end

connections[#connections + 1] = UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == TOGGLE_KEY then
		setShown(not shown)
	end
end)
connections[#connections + 1] = gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)

-- opening animation
window.Position = UDim2.new(0.5, 0, 0.5, 16)
tween(window, 0.45, { Position = UDim2.fromScale(0.5, 0.5) }, Enum.EasingStyle.Quint)

-- =========================================================
-- new game popup (games/popup.lua): asks again after every teleport
-- =========================================================
task.spawn(function()
	local ok, popup = pcall(function()
		return loadstring(game:HttpGet(POPUP_URL))()
	end)
	if ok and type(popup) == "table" then
		popup.Watch({ Script = SCRIPT_URL, Popup = POPUP_URL })
	else
		warn("[why148] couldn't load popup.lua: " .. tostring(ok and "file is empty or missing on GitHub" or popup))
	end
end)

-- =========================================================
-- api
-- =========================================================
local api = {
	Gui = gui,
	Window = window,
	Pages = pages,
	Select = selectTab,
	Toggle = function()
		setShown(not shown)
	end,
	Unload = function()
		for _, c in ipairs(connections) do
			pcall(function()
				c:Disconnect()
			end)
		end
		connections = {}
		if gui.Parent then
			gui:Destroy()
		end
		if genv.Why148 == api then
			genv.Why148 = nil
		end
	end,
}
genv.Why148 = api

return api
