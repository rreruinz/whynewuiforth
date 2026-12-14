-- games/popup.lua
-- "New game detected" popup. Why148 loads this, and it keeps itself queued across
-- teleports so the popup shows again in every new game while Roblox stays open.
--
--   Popup.Watch(config)  keep the popup queued across teleports (no popup right now)
--   Popup.Run(config)    watch + show the popup now (this is what the queue runs)
--   Popup.Reset()        turn the popup back on after "Quit fully" (why148 calls this when it starts)
--
--   config = { Script = "<url of the main why148 script>", Popup = "<url of this file>" }

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local MarketplaceService = game:GetService("MarketplaceService")

-- =========================================================
-- config (same theme as why148)
-- =========================================================
local NAME = "Why148Popup"
local TITLE_DIM = "#50505a" -- the "148" in the title
local CLICK_SOUND_ID = "rbxassetid://88442833509532"
local CLICK_VOLUME = 0.6

local COLOR = {
	WINDOW = Color3.fromRGB(13, 13, 15),
	WINDOW_LINE = Color3.fromRGB(34, 34, 39),
	SURFACE = Color3.fromRGB(19, 19, 22),
	LINE = Color3.fromRGB(33, 33, 38),
	PILL = Color3.fromRGB(32, 32, 37),
	TEXT = Color3.fromRGB(226, 226, 232),
	TEXT_DIM = Color3.fromRGB(122, 122, 132),
	ICON_ON = Color3.fromRGB(238, 238, 244),
	ERROR = Color3.fromRGB(204, 102, 102),
	CONFIRM = Color3.fromRGB(23, 23, 28), -- background of the small "No" popup
	CONFIRM_LINE = Color3.fromRGB(50, 50, 58),
	SHADE = Color3.fromRGB(0, 0, 0), -- dims the main popup behind it
}

local WIN_W, WIN_H = 330, 164
local PAD = 14
local HEAD_H = 32 -- header row with the brand and game name
local BTN_H = 32
local GAP = 8 -- space between the buttons
local WIN_RADIUS, BTN_RADIUS = 10, 7
local ICON = 56 -- game icon size
local SMALL_W, SMALL_H = 250, 100 -- the small "No" popup
local SMALL_PAD = 12

local okEnv, genv = pcall(getgenv)
if not okEnv or type(genv) ~= "table" then
	genv = _G
end

local queueTeleport = (typeof(queue_on_teleport) == "function" and queue_on_teleport)
	or (typeof(queueonteleport) == "function" and queueonteleport)
	or (syn and typeof(syn.queue_on_teleport) == "function" and syn.queue_on_teleport)
	or (fluxus and typeof(fluxus.queue_on_teleport) == "function" and fluxus.queue_on_teleport)
	or nil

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

local function button(parent, text, x, y, width, primary)
	local base = primary and COLOR.ICON_ON or COLOR.SURFACE
	local hover = primary and Color3.new(1, 1, 1) or COLOR.PILL
	local textBase = primary and COLOR.WINDOW or COLOR.TEXT_DIM
	local textHover = primary and COLOR.WINDOW or COLOR.TEXT

	local b = make("TextButton", {
		Name = text, AutoButtonColor = false, Text = text, Font = Enum.Font.GothamMedium, TextSize = 12,
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(width, BTN_H),
		BackgroundColor3 = base, TextColor3 = textBase, BorderSizePixel = 0,
	}, parent)
	corner(b, BTN_RADIUS)
	if not primary then
		stroke(b)
	end
	b.MouseEnter:Connect(function()
		tween(b, 0.12, { BackgroundColor3 = hover, TextColor3 = textHover })
	end)
	b.MouseLeave:Connect(function()
		tween(b, 0.12, { BackgroundColor3 = base, TextColor3 = textBase, BackgroundTransparency = 0 })
	end)
	b.MouseButton1Down:Connect(function()
		tween(b, 0.06, { BackgroundTransparency = 0.25 })
	end)
	b.MouseButton1Up:Connect(function()
		tween(b, 0.12, { BackgroundTransparency = 0 })
	end)
	return b
end

-- tiny X drawn from two thin lines, so it looks the same with any font
local function closeButton(parent)
	local b = make("TextButton", {
		Name = "Close", AutoButtonColor = false, Text = "", AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = COLOR.PILL, BackgroundTransparency = 1, BorderSizePixel = 0,
	}, parent)
	corner(b, BTN_RADIUS)

	local lines = {}
	for i, angle in ipairs({ 45, -45 }) do
		lines[i] = make("Frame", {
			Name = "Stroke" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(9, 1), Rotation = angle,
			BackgroundColor3 = COLOR.TEXT_DIM, BorderSizePixel = 0,
		}, b)
	end

	local function paint(color, transparency)
		tween(b, 0.12, { BackgroundTransparency = transparency })
		for _, line in ipairs(lines) do
			tween(line, 0.12, { BackgroundColor3 = color })
		end
	end
	b.MouseEnter:Connect(function()
		paint(COLOR.TEXT, 0)
	end)
	b.MouseLeave:Connect(function()
		paint(COLOR.TEXT_DIM, 1)
	end)
	return b
end

-- =========================================================
-- popup
-- =========================================================
local Popup = {}

-- onYes may return false, "reason" to keep the popup open and show the reason.
-- onNo ("Load next time") and onQuit ("Quit fully") are optional callbacks.
function Popup.Ask(onYes, onNo, onQuit)
	local parent = guiParent()
	local old = parent:FindFirstChild(NAME)
	if old then
		old:Destroy() -- never stack two popups
	end

	local gui = make("ScreenGui", {
		Name = NAME, ResetOnSpawn = false, IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 200,
	}, parent)

	local sound = make("Sound", { Name = "Click", SoundId = CLICK_SOUND_ID, Volume = CLICK_VOLUME }, gui)

	local scale = make("UIScale", { Scale = 1 }, gui)
	local function updateScale()
		local view = gui.AbsoluteSize
		scale.Scale = math.max(0.5, math.min(1, view.X / (WIN_W + 40), view.Y / (WIN_H + 40)))
	end
	updateScale()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)

	local window = make("Frame", {
		Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 16),
		Size = UDim2.fromOffset(WIN_W, WIN_H), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
	}, gui)
	corner(window, WIN_RADIUS)
	make("UIGradient", {
		Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(23, 23, 28), Color3.fromRGB(11, 11, 13)),
	}, window)
	make("UIGradient", {
		Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(68, 68, 80), Color3.fromRGB(32, 32, 38)),
	}, stroke(window, Color3.new(1, 1, 1)))
	local windowPop = make("UIScale", { Scale = 0.94 }, window)
	tween(windowPop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)

	-- header row: brand on the left, the game's name on the right
	make("TextLabel", {
		Name = "Brand", BackgroundTransparency = 1, Position = UDim2.fromOffset(PAD, 0), Size = UDim2.fromOffset(80, HEAD_H),
		Text = 'why<font color="' .. TITLE_DIM .. '">148</font>', RichText = true,
		Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = COLOR.TEXT,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, window)

	-- game icon on the left (GameId is what Roblox uses for game icons)
	local icon = make("ImageLabel", {
		Name = "Icon", Position = UDim2.fromOffset(PAD, HEAD_H + 14), Size = UDim2.fromOffset(ICON, ICON),
		BackgroundColor3 = COLOR.PILL, BorderSizePixel = 0,
		Image = "rbxthumb://type=GameIcon&id=" .. game.GameId .. "&w=150&h=150",
	}, window)
	corner(icon, BTN_RADIUS)
	stroke(icon, COLOR.CONFIRM_LINE)

	local textX = PAD + ICON + 12
	local gameName = make("TextLabel", {
		Name = "Game", BackgroundTransparency = 1, Position = UDim2.fromOffset(textX, HEAD_H + 34),
		Size = UDim2.new(1, -textX - PAD, 0, 16), Text = "This game", Font = Enum.Font.GothamMedium,
		TextSize = 12, TextColor3 = COLOR.TEXT,
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
	}, window)
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(game.PlaceId)
		end)
		if ok and info and info.Name and gameName.Parent then
			gameName.Text = info.Name
		end
	end)

	make("Frame", {
		Name = "Line", Position = UDim2.fromOffset(0, HEAD_H), Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = COLOR.LINE, BorderSizePixel = 0,
	}, window)

	make("TextLabel", {
		Name = "Heading", BackgroundTransparency = 1, Position = UDim2.fromOffset(textX, HEAD_H + 13), Size = UDim2.new(1, -textX - PAD, 0, 20),
		Text = "New game detected", Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = COLOR.TEXT,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, window)

	local body = make("TextLabel", {
		Name = "Body", BackgroundTransparency = 1, Position = UDim2.fromOffset(textX, HEAD_H + 52), Size = UDim2.new(1, -textX - PAD, 0, 28),
		Text = "Load why148 here?", Font = Enum.Font.Gotham, TextSize = 11,
		TextColor3 = COLOR.TEXT_DIM, TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
	}, window)

	local closed, busy = false, false
	local function close()
		if closed then
			return
		end
		closed = true
		sound:Play()
		tween(window, 0.18, { Position = UDim2.new(0.5, 0, 0.5, 12) })
		task.delay(0.3, function()
			gui:Destroy()
		end)
	end

	local buttonW = (WIN_W - PAD * 2 - GAP) / 2
	local buttonY = WIN_H - PAD - BTN_H
	local yes = button(window, "Yes", PAD, buttonY, buttonW, true)
	local no = button(window, "No", PAD + buttonW + GAP, buttonY, buttonW, false)

	-- small popup shown on top of the main one after "No"
	local confirm -- the shade + small popup while it's open
	local function openConfirm()
		sound:Play()

		-- a button, so clicks can't reach Yes / No underneath
		confirm = make("TextButton", {
			Name = "Confirm", AutoButtonColor = false, Text = "", Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = COLOR.SHADE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 10,
		}, window)
		corner(confirm, WIN_RADIUS)
		tween(confirm, 0.18, { BackgroundTransparency = 0.35 })

		local small = make("Frame", {
			Name = "Small", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(SMALL_W, SMALL_H), BackgroundColor3 = COLOR.CONFIRM, BorderSizePixel = 0,
		}, confirm)
		corner(small, WIN_RADIUS)
		stroke(small, COLOR.CONFIRM_LINE)
		local pop = make("UIScale", { Scale = 0.9 }, small)
		tween(pop, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)

		make("TextLabel", {
			Name = "Heading", BackgroundTransparency = 1, Position = UDim2.fromOffset(SMALL_PAD, 8),
			Size = UDim2.new(1, -SMALL_PAD * 2 - 20, 0, 18),
			Text = "Not this game", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = COLOR.TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, small)

		make("TextLabel", {
			Name = "Body", BackgroundTransparency = 1, Position = UDim2.fromOffset(SMALL_PAD, 30),
			Size = UDim2.new(1, -SMALL_PAD * 2, 0, 16),
			Text = "Should why148 ask again?", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = COLOR.TEXT_DIM,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, small)

		local smallW = (SMALL_W - SMALL_PAD * 2 - GAP) / 2
		local smallY = SMALL_H - SMALL_PAD - BTN_H
		local quitFully = button(small, "Quit fully", SMALL_PAD, smallY, smallW, false)
		local nextTime = button(small, "Load next time", SMALL_PAD + smallW + GAP, smallY, smallW, true)

		local function choose(callback)
			if closed then
				return
			end
			close()
			if callback then
				task.spawn(callback)
			end
		end
		quitFully.Activated:Connect(function()
			choose(onQuit)
		end)
		nextTime.Activated:Connect(function()
			choose(onNo) -- the popup is already queued for the next game
		end)

		-- X goes back to the main popup
		closeButton(small).Activated:Connect(function()
			if closed or not confirm then
				return
			end
			sound:Play()
			confirm:Destroy()
			confirm = nil
		end)
	end

	yes.Activated:Connect(function()
		if closed or busy or confirm then
			return
		end
		busy = true
		yes.Text = "Loading..."
		task.spawn(function()
			local ok, reason = true, nil
			if onYes then
				local called, result, message = pcall(onYes)
				if not called then
					ok, reason = false, result
				elseif result == false then
					ok, reason = false, message
				end
			end
			if ok then
				close()
			else
				busy = false
				yes.Text = "Yes"
				body.Text = string.sub(tostring(reason or "Couldn't load why148."), 1, 110)
				body.TextColor3 = COLOR.ERROR
			end
		end)
	end)

	no.Activated:Connect(function()
		if closed or busy or confirm then
			return
		end
		openConfirm()
	end)

	tween(window, 0.45, { Position = UDim2.fromScale(0.5, 0.5) }, Enum.EasingStyle.Quint)
	return gui
end

-- =========================================================
-- teleport watcher: queues this popup for the next game
-- =========================================================
function Popup.Watch(config)
	if genv.Why148Autoexec then
		return true -- the autoexec loader already shows the popup in every game
	end

	local key = tostring(game.PlaceId) .. ":" .. game.JobId
	if genv.Why148Queued == key then
		return true -- already queued from this server
	end

	if not queueTeleport then
		warn("[why148] queue_on_teleport isn't available here, so the new game popup can't follow you")
		return false
	end

	local source = string.format(
		"loadstring(game:HttpGet(%q))().Run({ Script = %q, Popup = %q })",
		config.Popup, config.Script, config.Popup
	)

	-- queue right away instead of waiting for OnTeleport, which some executors miss
	local ok, err = pcall(queueTeleport, source)
	if not ok then
		warn("[why148] couldn't queue the popup: " .. tostring(err))
		return false
	end
	genv.Why148Queued = key
	return true
end

-- =========================================================
-- quit fully: no more popups until why148 is run again
-- (a tiny flag file, deleted by Popup.Reset when the main script starts)
-- =========================================================
local QUIT_FILE = "Why148.quit"

local function quitSet()
	local ok, found = pcall(function()
		return typeof(isfile) == "function" and isfile(QUIT_FILE)
	end)
	return ok and found == true
end

function Popup.Quit()
	local ok = pcall(function()
		writefile(QUIT_FILE, "1")
	end)
	if not ok then
		warn("[why148] couldn't remember Quit fully, the popup will show again in the next game")
	end
end

function Popup.Reset()
	pcall(function()
		if typeof(isfile) == "function" and isfile(QUIT_FILE) and typeof(delfile) == "function" then
			delfile(QUIT_FILE)
		end
	end)
end

-- =========================================================
-- what the queue runs in the new game
-- =========================================================
local function loadMain(url)
	local got, body = pcall(function()
		return game:HttpGet(url)
	end)
	if not got or type(body) ~= "string" or body == "" or string.sub(body, 1, 3) == "404" then
		return false, "Couldn't download the script. Check SCRIPT_URL in Why148.lua."
	end
	local fn, err = loadstring(body)
	if not fn then
		return false, "The script has an error: " .. tostring(err)
	end
	local ran, runErr = pcall(fn)
	if not ran then
		return false, "The script errored: " .. tostring(runErr)
	end
	return true
end

function Popup.Run(config)
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	if quitSet() then
		return -- "Quit fully" was pressed: show nothing, queue nothing
	end
	Popup.Watch(config)
	Popup.Ask(function()
		return loadMain(config.Script)
	end, nil, Popup.Quit)
end

return Popup
