-- games/popup.lua
-- "New game detected" popup. Why148 loads this, and it keeps itself queued across
-- teleports so the popup shows again in every new game while Roblox stays open.
--
--   Popup.Watch(config)  keep the popup queued across teleports (no popup right now)
--   Popup.Run(config)    watch + show the popup now (this is what the queue runs)
--
--   config = { Script = "<url of the main why148 script>", Popup = "<url of this file>" }

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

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
}

local WIN_W, WIN_H = 340, 170
local PAD = 16
local BTN_H = 36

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

-- onYes / onNo are optional callbacks
function Popup.Ask(onYes, onNo)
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
	corner(window, 14)
	stroke(window, COLOR.WINDOW_LINE)

	-- small brand tag
	make("TextLabel", {
		Name = "Brand", BackgroundTransparency = 1, Position = UDim2.fromOffset(PAD, 14), Size = UDim2.new(1, -PAD * 2, 0, 16),
		Text = 'why<font color="' .. TITLE_DIM .. '">148</font>', RichText = true,
		Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = COLOR.TEXT,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, window)

	make("TextLabel", {
		Name = "Heading", BackgroundTransparency = 1, Position = UDim2.fromOffset(PAD, 38), Size = UDim2.new(1, -PAD * 2, 0, 24),
		Text = "New game detected", Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = COLOR.TEXT,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, window)

	make("TextLabel", {
		Name = "Body", BackgroundTransparency = 1, Position = UDim2.fromOffset(PAD, 68), Size = UDim2.new(1, -PAD * 2, 0, 36),
		Text = "Do you want to load why148 into this game?", Font = Enum.Font.Gotham, TextSize = 13,
		TextColor3 = COLOR.TEXT_DIM, TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
	}, window)

	local closed = false
	local function close(callback)
		if closed then
			return
		end
		closed = true
		sound:Play()
		tween(window, 0.18, { Position = UDim2.new(0.5, 0, 0.5, 12) })
		task.delay(0.3, function()
			gui:Destroy()
		end)
		if callback then
			task.spawn(callback)
		end
	end

	local buttonW = (WIN_W - PAD * 2 - 8) / 2
	local function button(text, x, primary)
		local base = primary and COLOR.ICON_ON or COLOR.SURFACE
		local hover = primary and Color3.new(1, 1, 1) or COLOR.PILL
		local textBase = primary and COLOR.WINDOW or COLOR.TEXT_DIM
		local textHover = primary and COLOR.WINDOW or COLOR.TEXT

		local b = make("TextButton", {
			Name = text, AutoButtonColor = false, Text = text, Font = Enum.Font.GothamMedium, TextSize = 13,
			Position = UDim2.fromOffset(x, WIN_H - PAD - BTN_H), Size = UDim2.fromOffset(buttonW, BTN_H),
			BackgroundColor3 = base, TextColor3 = textBase, BorderSizePixel = 0,
		}, window)
		corner(b, 10)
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

	local no = button("No", PAD, false)
	local yes = button("Yes", PAD + buttonW + 8, true)

	no.Activated:Connect(function()
		close(onNo)
	end)
	yes.Activated:Connect(function()
		close(onYes)
	end)

	tween(window, 0.45, { Position = UDim2.fromScale(0.5, 0.5) }, Enum.EasingStyle.Quint)
	return gui
end

-- =========================================================
-- teleport watcher: queues this popup for the next game
-- =========================================================
function Popup.Watch(config)
	local existing = genv.Why148Watch
	if existing and existing.JobId == game.JobId then
		return existing -- already watching in this server
	end
	if existing then
		pcall(existing.Stop) -- left over from an earlier game
	end

	if not queueTeleport then
		warn("[why148] queue_on_teleport isn't available here, so the new game popup can't follow you")
		return nil
	end

	local source = string.format(
		"loadstring(game:HttpGet(%q))().Run({ Script = %q, Popup = %q })",
		config.Popup, config.Script, config.Popup
	)

	local queued = false
	local connection = Players.LocalPlayer.OnTeleport:Connect(function(state)
		if not queued and state ~= Enum.TeleportState.Failed then
			queued = true
			queueTeleport(source)
		end
	end)

	local handle = { JobId = game.JobId }
	function handle.Stop()
		connection:Disconnect()
		if genv.Why148Watch == handle then
			genv.Why148Watch = nil
		end
	end
	genv.Why148Watch = handle
	return handle
end

-- =========================================================
-- what the queue runs in the new game
-- =========================================================
function Popup.Run(config)
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	Popup.Watch(config)
	Popup.Ask(function()
		local ok, err = pcall(function()
			loadstring(game:HttpGet(config.Script))()
		end)
		if not ok then
			warn("[why148] couldn't load: " .. tostring(err))
		end
	end)
end

return Popup
