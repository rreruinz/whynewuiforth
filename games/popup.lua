-- games/popup.lua
-- "New game detected" popup. Why148 loads this, and it keeps itself queued across
-- teleports so the popup shows again in every new game while Roblox stays open.
--
--   Popup.Watch(config)  keep the popup queued across teleports (no popup right now)
--   Popup.Run(config)    watch + show the popup now (this is what the queue runs)
--   Popup.Reset()        turn the popup back on after a Quit (why148 calls this when it starts)
--
--   config = { Script = "<url of the main why148 script>", Popup = "<url of this file>" }

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local MarketplaceService = game:GetService("MarketplaceService")

-- =========================================================
-- config (same theme as why148)
-- =========================================================
local NAME = "Why148Popup"
local GOLD_HEX = "#f5c342" -- gold accent for text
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
	ICON_ON = Color3.fromRGB(245, 195, 66), -- gold (Yes button)
	ERROR = Color3.fromRGB(204, 102, 102),
}

local WIN_W, WIN_H = 330, 150
local PAD = 14
local HEAD_H = 32 -- header row with the brand and game name
local BTN_H = 30
local GAP = 6 -- space between the buttons
local WIN_RADIUS, BTN_RADIUS = 6, 4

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

-- =========================================================
-- popup
-- =========================================================
local Popup = {}

-- onYes may return false, "reason" to keep the popup open and show the reason.
-- onNo and onQuit are optional callbacks.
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
		Size = UDim2.fromOffset(WIN_W, WIN_H), BackgroundColor3 = COLOR.WINDOW, BorderSizePixel = 0,
	}, gui)
	corner(window, WIN_RADIUS)
	stroke(window, COLOR.WINDOW_LINE)

	-- header row: brand on the left, the game's name on the right
	make("TextLabel", {
		Name = "Brand", BackgroundTransparency = 1, Position = UDim2.fromOffset(PAD, 0), Size = UDim2.fromOffset(120, HEAD_H),
		Text = 'Stars in <font color="' .. GOLD_HEX .. '">light</font>', RichText = true,
		Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = COLOR.TEXT,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, window)

	local gameName = make("TextLabel", {
		Name = "Game", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -PAD, 0, 0), Size = UDim2.new(1, -PAD * 2 - 130, 0, HEAD_H),
		Text = "", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = COLOR.TEXT_DIM,
		TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd,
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
		Name = "Heading", BackgroundTransparency = 1, Position = UDim2.fromOffset(PAD, HEAD_H + 12), Size = UDim2.new(1, -PAD * 2, 0, 20),
		Text = "New game detected", Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = COLOR.TEXT,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, window)

	local body = make("TextLabel", {
		Name = "Body", BackgroundTransparency = 1, Position = UDim2.fromOffset(PAD, HEAD_H + 34), Size = UDim2.new(1, -PAD * 2, 0, 32),
		Text = "Do you want to load Stars in light into this game?", Font = Enum.Font.Gotham, TextSize = 12,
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

	local buttonW = (WIN_W - PAD * 2 - GAP * 2) / 3
	local function button(text, x, primary)
		local base = primary and COLOR.ICON_ON or COLOR.SURFACE
		local hover = primary and Color3.fromRGB(255, 214, 102) or COLOR.PILL
		local textBase = primary and COLOR.WINDOW or COLOR.TEXT_DIM
		local textHover = primary and COLOR.WINDOW or COLOR.TEXT

		local b = make("TextButton", {
			Name = text, AutoButtonColor = false, Text = text, Font = Enum.Font.GothamMedium, TextSize = 12,
			Position = UDim2.fromOffset(x, WIN_H - PAD - BTN_H), Size = UDim2.fromOffset(buttonW, BTN_H),
			BackgroundColor3 = base, TextColor3 = textBase, BorderSizePixel = 0,
		}, window)
		corner(b, BTN_RADIUS)
		if not primary then
			stroke(b)
		end
		b.MouseEnter:Connect(function()
			tween(b, 0.12, { BackgroundColor3 = hover, TextColor3 = textHover })
		end)
		b.MouseLeave:Connect(function()
			tween(b, 0.12, { BackgroundColor3 = base, TextColor3 = textBase })
		end)
		return b
	end

	local yes = button("Yes", PAD, true)
	local no = button("No", PAD + buttonW + GAP, false)
	local quit = button("Quit", PAD + (buttonW + GAP) * 2, false)

	yes.Activated:Connect(function()
		if closed or busy then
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
				body.Text = string.sub(tostring(reason or "Couldn't load Stars in light."), 1, 110)
				body.TextColor3 = COLOR.ERROR
			end
		end)
	end)

	no.Activated:Connect(function()
		if closed or busy then
			return
		end
		close()
		if onNo then
			task.spawn(onNo)
		end
	end)

	quit.Activated:Connect(function()
		if closed or busy then
			return
		end
		close()
		if onQuit then
			task.spawn(onQuit)
		end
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
-- what the queue runs in the new game
-- =========================================================
-- =========================================================
-- quit: no more popups until why148 is run again
-- (a tiny flag file, deleted by Popup.Reset, so a new Roblox session starts fresh)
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
		warn("[why148] couldn't remember Quit, the popup will show again in the next game")
	end
end

function Popup.Reset()
	pcall(function()
		if typeof(isfile) == "function" and isfile(QUIT_FILE) and typeof(delfile) == "function" then
			delfile(QUIT_FILE)
		end
	end)
end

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
		return -- Quit was pressed earlier this session: show nothing, queue nothing
	end
	Popup.Watch(config)
	Popup.Ask(function()
		return loadMain(config.Script)
	end, nil, Popup.Quit)
end

return Popup
