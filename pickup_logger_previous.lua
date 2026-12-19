if not shared then
	return warn("No shared, no script.")
end

local replicatedStorage = game:GetService("ReplicatedStorage")
local runService = game:GetService("RunService")
local userInputService = game:GetService("UserInputService")
local tweenService = game:GetService("TweenService")

local PICKUP_PATH = { "Shared", "Universe", "Network", "RemoteEvent", "Pickup" }
local MODEL_FOLDER_NAME = "ObjectModels"
local ENTITY_ATTRIBUTES = { "entity_server", "serverEntity" }
local DATA2CODE_URLS = {
	"https://raw.githubusercontent.com/Awakenchan/GcViewerV2/refs/heads/main/Utility/Data2Code%40Amity.lua",
	"https://raw.githubusercontent.com/Awakenchan/GcViewerV2/refs/heads/main/Utility/Data2Code@Amity.lua",
}
local ALL_CHIP_NAME = "ALL PICKABLE"
local HOVER = Color3.fromRGB(52, 56, 98)
local startClock = os.clock()
local ITEM_GROUPS = {
	{ title = "Melee", items = { "shovel", "hammer", "tomahawk", "sword", "jade_sword", "spear", "boxing_gloves", "pickaxe", "cavalry_sword", "excalibur", "vampire_knife", "spear_of_longinus", "holy_wrench" } },
	{ title = "Ranged", items = { "revolver", "navy_revolver", "mauser", "flintlock", "sawed_off_shotgun", "blunderbuss", "shotgun", "rifle", "elephant_rifle", "revolving_rifle", "bolt_action_rifle", "springfield", "thompson", "crossbow", "firework_gun", "ray_pistol", "ray_rifle", "electrocutioner", "tesla_cannon" } },
	{ title = "Throwables", items = { "molotov", "dynamite", "frost_grenade", "holy_hand_grenade", "skeleton_grenade", "holy_water", "crucifix", "bear_trap", "landmine", "acid_mine", "bottle_rocket_launcher", "flamethrower" } },
	{ title = "Ammo", items = { "light_ammo", "rifle_ammo", "shotgun_shells", "special_ammo" } },
	{ title = "Healing", items = { "bandage", "snake_oil" } },
	{ title = "Armor", items = { "helmet", "mining_helmet", "chestplate" } },
	{ title = "Tools", items = { "lantern", "torch", "canteen", "banjo", "camera", "glass_bottle" } },
}

local EXCLUDED_ITEMS = {
	coal = true, fuelbarrel = true, goldbar = true, silverbar = true, bond = true,
	newspaper = true, sheetmetal = true, corpse = true,
}

local ALL_KEY = "__all"

local function normalizeName(name)
	return (string.lower(name):gsub("[^%w]", ""))
end
local HIDE_KEY = Enum.KeyCode.RightControl
local MAX_ROWS = 150
local MAX_HISTORY = 1000

local ACCENT = Color3.fromRGB(110, 120, 255)
local BACKGROUND = Color3.fromRGB(18, 18, 24)
local PANEL = Color3.fromRGB(26, 26, 36)
local KIND_COLORS = {
	pickup = Color3.fromRGB(80, 200, 255),
	spawn = Color3.fromRGB(90, 230, 130),
	remove = Color3.fromRGB(255, 100, 110),
	info = Color3.fromRGB(190, 190, 205),
}

local PickupLogger = {
	active = true,
	paused = false,
	connections = {},
	queue = {},
	history = {},
	rows = {},
	counts = {},
	dirty = {},
	names = {},
	modelIds = {},
	totalFires = 0,
	spawns = 0,
	removes = 0,
	uniqueIds = 0,
	pickableNames = {},
	drop = { enabled = false, learning = false, learned = nil, reported = false, elapsed = 0, interval = 0.5 },
	infinite = { enabled = false, all = false, selected = { rifle = true }, tracked = {}, folder = nil },
}

local serializer = nil

local function tryLoadSerializer(url)
	local success, response = pcall(request, { Url = url, Method = "GET" })
	if not success then
		return nil, "request error: " .. tostring(response)
	end

	if not response or not response.Success or not response.Body then
		return nil, string.format("HTTP %s %s", tostring(response and response.StatusCode), tostring(response and response.StatusMessage))
	end

	local chunk, compileError = loadstring(response.Body)
	if not chunk then
		return nil, "compile error: " .. tostring(compileError)
	end

	local loaded, class = pcall(chunk)
	if not loaded then
		return nil, "run error: " .. tostring(class)
	end

	return class
end

local function loadSerializer()
	local reasons = {}

	for _, url in ipairs(DATA2CODE_URLS) do
		local class, reason = tryLoadSerializer(url)
		if class then
			return class
		end

		table.insert(reasons, reason)
	end

	return nil, table.concat(reasons, " | ")
end

local function serialize(value)
	if serializer then
		local success, result = pcall(serializer.Convert, value, false)
		if success and typeof(result) == "string" then
			return (result:gsub("%s+", " "))
		end
	end

	return tostring(value)
end

local function findPath(root, path)
	for _, name in ipairs(path) do
		root = root and root:FindFirstChild(name)
	end

	return root
end

local function getEntityId(model)
	for _, attributeName in ipairs(ENTITY_ATTRIBUTES) do
		local value = model:GetAttribute(attributeName)
		if typeof(value) == "number" then
			return value
		end
	end
end

local gui = {}

local function createFrame(parent, size, position, color)
	local frame = Instance.new("Frame")
	frame.Size = size
	frame.Position = position
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame

	return frame
end

local function createLabel(parent, text, size, position, textSize)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextSize = textSize
	label.Font = Enum.Font.GothamMedium
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent

	return label
end

local function createButton(parent, text, position, callback, size)
	local button = Instance.new("TextButton")
	button.Size = size or UDim2.new(0, 80, 0, 26)
	button.Position = position
	button.BackgroundColor3 = PANEL
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Text = text
	button.TextSize = 12
	button.Font = Enum.Font.GothamBold
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.Color = ACCENT
	stroke.Transparency = 0.6
	stroke.Parent = button

	button.MouseEnter:Connect(function()
		if button:GetAttribute("Selected") then
			return
		end

		tweenService:Create(button, TweenInfo.new(0.15), { BackgroundColor3 = HOVER }):Play()
	end)

	button.MouseLeave:Connect(function()
		local color = button:GetAttribute("Selected") and ACCENT or PANEL
		tweenService:Create(button, TweenInfo.new(0.15), { BackgroundColor3 = color }):Play()
	end)

	button.MouseButton1Click:Connect(callback)

	return button
end

local function makeDraggable(handle, target)
	local dragging, dragInput, dragStart, startPosition = false, nil, nil, nil

	table.insert(
		PickupLogger.connections,
		handle.InputBegan:Connect(function(input)
			local inputType = input.UserInputType
			if inputType ~= Enum.UserInputType.MouseButton1 and inputType ~= Enum.UserInputType.Touch then
				return
			end

			dragging = true
			dragStart = input.Position
			startPosition = target.Position

			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end)
	)

	table.insert(
		PickupLogger.connections,
		handle.InputChanged:Connect(function(input)
			local inputType = input.UserInputType
			if inputType == Enum.UserInputType.MouseMovement or inputType == Enum.UserInputType.Touch then
				dragInput = input
			end
		end)
	)

	table.insert(
		PickupLogger.connections,
		userInputService.InputChanged:Connect(function(input)
			if not dragging or input ~= dragInput then
				return
			end

			local delta = input.Position - dragStart
			target.Position = UDim2.new(
				startPosition.X.Scale,
				startPosition.X.Offset + delta.X,
				startPosition.Y.Scale,
				startPosition.Y.Offset + delta.Y
			)
		end)
	)
end

local function refreshStats()
	gui.stats.Text = string.format(
		"Fires %d   |   Unique ids %d   |   Spawns %d   |   Removes %d",
		PickupLogger.totalFires,
		PickupLogger.uniqueIds,
		PickupLogger.spawns,
		PickupLogger.removes
	)
end

local function addRow(kind, text)
	local row = Instance.new("TextLabel")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, -8, 0, 16)
	row.Text = text
	row.TextColor3 = KIND_COLORS[kind]
	row.TextSize = 12
	row.Font = Enum.Font.Code
	row.TextXAlignment = Enum.TextXAlignment.Left
	row.TextTruncate = Enum.TextTruncate.AtEnd
	row.LayoutOrder = #PickupLogger.history
	row.Parent = gui.list

	local children = {}
	for _, child in ipairs(gui.list:GetChildren()) do
		if child:IsA("TextLabel") then
			table.insert(children, child)
		end
	end

	if #children > MAX_ROWS then
		table.sort(children, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		children[1]:Destroy()
	end

	gui.list.CanvasPosition = Vector2.new(0, gui.list.AbsoluteCanvasSize.Y)

	return row
end

local function stamp()
	return string.format("%7.2fs", os.clock() - startClock)
end

local function log(kind, text)
	local line = string.format("[%s] [%s] %s", stamp(), kind:upper(), text)
	table.insert(PickupLogger.history, line)
	if #PickupLogger.history > MAX_HISTORY then
		table.remove(PickupLogger.history, 1)
	end

	return addRow(kind, line)
end

local function isPickable(model)
	local key = normalizeName(model.Name)
	if EXCLUDED_ITEMS[key] then
		return false
	end

	if PickupLogger.pickableNames[key] then
		return true
	end

	return model:FindFirstChildWhichIsA("ProximityPrompt", true) ~= nil
end

local function countInfinite()
	local count = 0
	for _ in pairs(PickupLogger.infinite.tracked) do
		count += 1
	end

	return count
end

local function trackInfinite(model)
	local infinite = PickupLogger.infinite
	local wanted = infinite.selected[normalizeName(model.Name)] or (infinite.all and isPickable(model))
	if not wanted then
		return
	end

	local entityId = getEntityId(model)
	if entityId then
		infinite.tracked[model] = entityId
	end
end

local function rebuildInfinite()
	local infinite = PickupLogger.infinite
	table.clear(infinite.tracked)

	if not infinite.folder then
		return
	end

	for _, model in ipairs(infinite.folder:GetChildren()) do
		trackInfinite(model)
	end
end

local function hookInfiniteFolder()
	local infinite = PickupLogger.infinite
	if infinite.folder then
		return true
	end

	local folder = workspace:FindFirstChild(MODEL_FOLDER_NAME)
	if not folder then
		return false
	end

	infinite.folder = folder

	table.insert(PickupLogger.connections, folder.ChildAdded:Connect(trackInfinite))
	table.insert(
		PickupLogger.connections,
		folder.ChildRemoved:Connect(function(model)
			infinite.tracked[model] = nil
		end)
	)

	rebuildInfinite()

	return true
end

local function onInfiniteStep()
	local infinite = PickupLogger.infinite
	if not infinite.enabled or not PickupLogger.remote then
		return
	end

	for model, entityId in pairs(infinite.tracked) do
		if model.Parent then
			PickupLogger.remote:FireServer(entityId)
		else
			infinite.tracked[model] = nil
		end
	end
end

local function createInfinitePage(page)
	local infinite = PickupLogger.infinite

	local title = createLabel(page, "Infinite Items", UDim2.new(1, -28, 0, 22), UDim2.new(0, 14, 0, 10), 16)
	title.Font = Enum.Font.GothamBold

	local description = createLabel(
		page,
		"Fires Pickup every frame for each selected item model, matched to its own entity id.",
		UDim2.new(1, -28, 0, 32),
		UDim2.new(0, 14, 0, 34),
		12
	)
	description.TextColor3 = KIND_COLORS.info
	description.TextWrapped = true
	description.TextYAlignment = Enum.TextYAlignment.Top

	local statusLabel = createLabel(page, "", UDim2.new(1, -28, 0, 20), UDim2.new(0, 14, 0, 256), 12)
	statusLabel.TextColor3 = KIND_COLORS.info
	gui.infiniteStatus = statusLabel

	createLabel(page, "Select items", UDim2.new(0, 120, 0, 18), UDim2.new(0, 14, 0, 76), 12).TextColor3 =
		KIND_COLORS.info

	local chipArea = Instance.new("ScrollingFrame")
	chipArea.Size = UDim2.new(1, -28, 0, 92)
	chipArea.Position = UDim2.new(0, 14, 0, 98)
	chipArea.BackgroundTransparency = 1
	chipArea.BorderSizePixel = 0
	chipArea.ScrollBarThickness = 3
	chipArea.ScrollBarImageColor3 = ACCENT
	chipArea.CanvasSize = UDim2.new(0, 0, 0, 0)
	chipArea.AutomaticCanvasSize = Enum.AutomaticSize.Y
	chipArea.Parent = page

	local chipLayout = Instance.new("UIListLayout")
	chipLayout.FillDirection = Enum.FillDirection.Horizontal
	chipLayout.Wraps = true
	chipLayout.Padding = UDim.new(0, 6)
	chipLayout.SortOrder = Enum.SortOrder.LayoutOrder
	chipLayout.Parent = chipArea

	local chips = {}
	local groupChips = {}

	local function setChipState(chip, on)
		chip:SetAttribute("Selected", on and true or false)
		tweenService:Create(chip, TweenInfo.new(0.15), { BackgroundColor3 = on and ACCENT or PANEL }):Play()
	end

	local function countSelected()
		local count = 0
		for _ in pairs(infinite.selected) do
			count += 1
		end

		return count
	end

	local function refreshChips()
		for key, chip in pairs(chips) do
			setChipState(chip, if key == ALL_KEY then infinite.all else infinite.selected[key])
		end

		for _, group in ipairs(groupChips) do
			local allOn = true
			for _, key in ipairs(group.keys) do
				if not infinite.selected[key] then
					allOn = false
					break
				end
			end

			setChipState(group.chip, allOn)
		end
	end

	local function addChip(name, order, key)
		key = key or normalizeName(name)
		if chips[key] then
			return
		end

		local chip = createButton(chipArea, name, UDim2.new(), function()
			if key == ALL_KEY then
				infinite.all = not infinite.all
			else
				if infinite.selected[key] and countSelected() <= 1 then
					return
				end

				infinite.selected[key] = not infinite.selected[key] or nil
			end

			rebuildInfinite()
			refreshChips()
		end, UDim2.fromOffset(118, 28))

		chip.TextSize = 11
		chip.TextTruncate = Enum.TextTruncate.AtEnd
		chip.LayoutOrder = order
		chips[key] = chip
	end

	local function addGroupChip(title, keys, order)
		local chip = createButton(chipArea, "+ " .. title, UDim2.new(), function()
			local allOn = true
			for _, key in ipairs(keys) do
				if not infinite.selected[key] then
					allOn = false
					break
				end
			end

			for _, key in ipairs(keys) do
				infinite.selected[key] = (not allOn) or nil
			end

			if countSelected() == 0 then
				infinite.selected[keys[1]] = true
			end

			rebuildInfinite()
			refreshChips()
		end, UDim2.fromOffset(118, 28))

		chip.TextSize = 11
		chip.Font = Enum.Font.GothamBold
		chip.LayoutOrder = order
		table.insert(groupChips, { chip = chip, keys = keys })
	end

	gui.addChip = addChip
	gui.refreshChips = refreshChips

	addChip(ALL_CHIP_NAME, 0, ALL_KEY)

	local order = 10
	for groupIndex, group in ipairs(ITEM_GROUPS) do
		local keys = {}

		for _, name in ipairs(group.items) do
			local key = normalizeName(name)
			table.insert(keys, key)
			PickupLogger.pickableNames[key] = true

			order += 1
			addChip(name, order)
		end

		addGroupChip(group.title, keys, groupIndex)
	end

	refreshChips()

	createButton(page, "Scan", UDim2.new(1, -94, 0, 72), function()
		local folder = workspace:FindFirstChild(MODEL_FOLDER_NAME)
		if not folder then
			statusLabel.Text = MODEL_FOLDER_NAME .. " not found."
			return
		end

		local added, skipped, skippedNames = 0, 0, {}
		for _, model in ipairs(folder:GetChildren()) do
			if getEntityId(model) and not chips[normalizeName(model.Name)] and not skippedNames[model.Name] then
				if isPickable(model) then
					addChip(model.Name, 1000 + added)
					added += 1
				else
					skippedNames[model.Name] = true
					skipped += 1
				end
			end
		end

		refreshChips()
		statusLabel.Text = string.format("Scan: %d pickable added, %d skipped.", added, skipped)

		if skipped > 0 then
			local names = {}
			for name in pairs(skippedNames) do
				table.insert(names, name)
			end

			log("info", "Skipped non-pickable: " .. table.concat(names, ", "))
		end
	end, UDim2.fromOffset(80, 22))

	local card = createFrame(page, UDim2.new(1, -28, 0, 46), UDim2.new(0, 14, 0, 200), PANEL)
	createLabel(card, "  Enable Infinite Items", UDim2.new(1, -70, 1, 0), UDim2.new(0, 0, 0, 0), 14).Font =
		Enum.Font.GothamBold

	local switch = createFrame(card, UDim2.fromOffset(44, 22), UDim2.new(1, -56, 0.5, -11), Color3.fromRGB(60, 60, 75))
	switch.ClipsDescendants = true
	local knob = createFrame(switch, UDim2.fromOffset(18, 18), UDim2.new(0, 2, 0, 2), Color3.new(1, 1, 1))

	local function setSwitch(enabled)
		tweenService:Create(switch, TweenInfo.new(0.15), {
			BackgroundColor3 = enabled and ACCENT or Color3.fromRGB(60, 60, 75),
		}):Play()
		tweenService:Create(knob, TweenInfo.new(0.15), {
			Position = enabled and UDim2.new(0, 24, 0, 2) or UDim2.new(0, 2, 0, 2),
		}):Play()
	end

	local hitbox = Instance.new("TextButton")
	hitbox.Size = UDim2.new(1, 0, 1, 0)
	hitbox.BackgroundTransparency = 1
	hitbox.Text = ""
	hitbox.Parent = card

	hitbox.MouseButton1Click:Connect(function()
		if not infinite.enabled then
			PickupLogger.remote = PickupLogger.remote or findPath(replicatedStorage, PICKUP_PATH)

			if not PickupLogger.remote or not hookInfiniteFolder() then
				statusLabel.Text = "Pickup remote or " .. MODEL_FOLDER_NAME .. " not found."
				return
			end
		end

		infinite.enabled = not infinite.enabled
		setSwitch(infinite.enabled)
		log("info", "Infinite items " .. (infinite.enabled and "enabled." or "disabled."))
	end)
end

local function createDropPage(page)
	local drop = PickupLogger.drop

	local title = createLabel(page, "Auto Drop", UDim2.new(1, -28, 0, 22), UDim2.new(0, 14, 0, 10), 16)
	title.Font = Enum.Font.GothamBold

	local description = createLabel(
		page,
		"Press Learn Drop, then drop an item normally. The captured remote call is replayed on a timer.",
		UDim2.new(1, -28, 0, 32),
		UDim2.new(0, 14, 0, 34),
		12
	)
	description.TextColor3 = KIND_COLORS.info
	description.TextWrapped = true
	description.TextYAlignment = Enum.TextYAlignment.Top

	local learnedLabel = createLabel(page, "Learned: none", UDim2.new(1, -28, 0, 40), UDim2.new(0, 14, 0, 112), 12)
	learnedLabel.TextColor3 = KIND_COLORS.info
	learnedLabel.TextWrapped = true
	learnedLabel.TextYAlignment = Enum.TextYAlignment.Top
	gui.dropLearned = learnedLabel

	createButton(page, "Learn Drop", UDim2.new(0, 14, 0, 76), function()
		drop.learned = nil
		drop.reported = false
		drop.learning = true
		learnedLabel.Text = "Waiting... drop an item now (8s)."

		task.delay(8, function()
			if drop.learning then
				drop.learning = false
				learnedLabel.Text = "Nothing captured."
			end
		end)
	end, UDim2.fromOffset(100, 26))

	local intervalBox = Instance.new("TextBox")
	intervalBox.Size = UDim2.fromOffset(70, 26)
	intervalBox.Position = UDim2.new(0, 124, 0, 76)
	intervalBox.BackgroundColor3 = PANEL
	intervalBox.BorderSizePixel = 0
	intervalBox.Text = tostring(drop.interval)
	intervalBox.TextColor3 = Color3.new(1, 1, 1)
	intervalBox.TextSize = 12
	intervalBox.Font = Enum.Font.GothamBold
	intervalBox.ClearTextOnFocus = false
	intervalBox.Parent = page

	local intervalCorner = Instance.new("UICorner")
	intervalCorner.CornerRadius = UDim.new(0, 6)
	intervalCorner.Parent = intervalBox

	createLabel(page, "seconds between drops", UDim2.fromOffset(160, 26), UDim2.new(0, 202, 0, 76), 12).TextColor3 =
		KIND_COLORS.info

	intervalBox.FocusLost:Connect(function()
		local value = tonumber(intervalBox.Text)
		if value then
			drop.interval = math.max(0.05, value)
		end

		intervalBox.Text = tostring(drop.interval)
	end)

	local card = createFrame(page, UDim2.new(1, -28, 0, 46), UDim2.new(0, 14, 0, 160), PANEL)
	createLabel(card, "  Enable Auto Drop", UDim2.new(1, -70, 1, 0), UDim2.new(0, 0, 0, 0), 14).Font =
		Enum.Font.GothamBold

	local switch = createFrame(card, UDim2.fromOffset(44, 22), UDim2.new(1, -56, 0.5, -11), Color3.fromRGB(60, 60, 75))
	switch.ClipsDescendants = true
	local knob = createFrame(switch, UDim2.fromOffset(18, 18), UDim2.new(0, 2, 0, 2), Color3.new(1, 1, 1))

	local function setSwitch(enabled)
		tweenService:Create(switch, TweenInfo.new(0.15), {
			BackgroundColor3 = enabled and ACCENT or Color3.fromRGB(60, 60, 75),
		}):Play()
		tweenService:Create(knob, TweenInfo.new(0.15), {
			Position = enabled and UDim2.new(0, 24, 0, 2) or UDim2.new(0, 2, 0, 2),
		}):Play()
	end

	local hitbox = Instance.new("TextButton")
	hitbox.Size = UDim2.new(1, 0, 1, 0)
	hitbox.BackgroundTransparency = 1
	hitbox.Text = ""
	hitbox.Parent = card

	hitbox.MouseButton1Click:Connect(function()
		if not drop.enabled and not drop.learned then
			learnedLabel.Text = "Learn a drop first."
			return
		end

		drop.enabled = not drop.enabled
		drop.elapsed = 0
		setSwitch(drop.enabled)
		log("info", "Auto drop " .. (drop.enabled and "enabled." or "disabled."))
	end)
end

local function createGui()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "PickupLoggerGui"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = (gethui and gethui()) or game:GetService("CoreGui")

	local main = createFrame(screenGui, UDim2.fromOffset(460, 340), UDim2.new(0.5, -230, 0.5, -170), BACKGROUND)
	local mainStroke = Instance.new("UIStroke")
	mainStroke.Color = ACCENT
	mainStroke.Thickness = 1.5
	mainStroke.Parent = main

	main.Active = true

	local titleBar = createFrame(main, UDim2.new(1, 0, 0, 34), UDim2.new(0, 0, 0, 0), PANEL)

	local dragHandle = Instance.new("TextButton")
	dragHandle.Size = UDim2.new(1, 0, 1, 0)
	dragHandle.BackgroundTransparency = 1
	dragHandle.Text = ""
	dragHandle.AutoButtonColor = false
	dragHandle.Parent = titleBar
	createLabel(titleBar, "  Potent", UDim2.fromOffset(90, 34), UDim2.new(0, 0, 0, 0), 15).Font = Enum.Font.GothamBold

	local status = createLabel(titleBar, "LIVE", UDim2.fromOffset(60, 34), UDim2.new(1, -70, 0, 0), 12)
	status.TextColor3 = KIND_COLORS.spawn
	status.Font = Enum.Font.GothamBold
	gui.status = status

	makeDraggable(dragHandle, main)

	gui.main = main
	gui.screenGui = screenGui

	local logPage = Instance.new("Frame")
	logPage.BackgroundTransparency = 1
	logPage.Size = UDim2.new(1, 0, 1, -34)
	logPage.Position = UDim2.new(0, 0, 0, 34)
	logPage.Parent = main

	local infinitePage = Instance.new("Frame")
	infinitePage.BackgroundTransparency = 1
	infinitePage.Size = UDim2.new(1, 0, 1, -34)
	infinitePage.Position = UDim2.new(0, 0, 0, 34)
	infinitePage.Visible = false
	infinitePage.Parent = main

	local dropPage = Instance.new("Frame")
	dropPage.BackgroundTransparency = 1
	dropPage.Size = UDim2.new(1, 0, 1, -34)
	dropPage.Position = UDim2.new(0, 0, 0, 34)
	dropPage.Visible = false
	dropPage.Parent = main

	local function showPage(page)
		logPage.Visible = page == logPage
		infinitePage.Visible = page == infinitePage
		dropPage.Visible = page == dropPage
	end

	createButton(titleBar, "Logger", UDim2.new(0, 96, 0, 4), function()
		showPage(logPage)
	end, UDim2.fromOffset(80, 26))

	createButton(titleBar, "Infinite", UDim2.new(0, 182, 0, 4), function()
		showPage(infinitePage)
	end, UDim2.fromOffset(80, 26))

	createButton(titleBar, "Drop", UDim2.new(0, 268, 0, 4), function()
		showPage(dropPage)
	end, UDim2.fromOffset(80, 26))

	createInfinitePage(infinitePage)
	createDropPage(dropPage)

	local stats = createLabel(logPage, "", UDim2.new(1, -20, 0, 20), UDim2.new(0, 10, 0, 6), 12)
	stats.TextColor3 = KIND_COLORS.info
	gui.stats = stats

	local list = Instance.new("ScrollingFrame")
	list.Size = UDim2.new(1, -20, 1, -84)
	list.Position = UDim2.new(0, 10, 0, 30)
	list.BackgroundColor3 = PANEL
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = ACCENT
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = logPage

	local listCorner = Instance.new("UICorner")
	listCorner.CornerRadius = UDim.new(0, 8)
	listCorner.Parent = list

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingTop = UDim.new(0, 4)
	padding.Parent = list

	gui.list = list

	createButton(logPage, "Pause", UDim2.new(0, 10, 1, -40), function()
		PickupLogger.paused = not PickupLogger.paused
		gui.status.Text = PickupLogger.paused and "PAUSED" or "LIVE"
		gui.status.TextColor3 = PickupLogger.paused and KIND_COLORS.remove or KIND_COLORS.spawn
	end)

	createButton(logPage, "Clear", UDim2.new(0, 100, 1, -40), function()
		for _, child in ipairs(gui.list:GetChildren()) do
			if child:IsA("TextLabel") then
				child:Destroy()
			end
		end

		table.clear(PickupLogger.history)
		table.clear(PickupLogger.rows)
		table.clear(PickupLogger.counts)
		PickupLogger.totalFires, PickupLogger.spawns, PickupLogger.removes, PickupLogger.uniqueIds = 0, 0, 0, 0
		refreshStats()
	end)

	createButton(logPage, "Copy", UDim2.new(0, 190, 1, -40), function()
		if setclipboard then
			setclipboard(table.concat(PickupLogger.history, "\n"))
		end
	end)

	createLabel(logPage, "RightCtrl: hide", UDim2.fromOffset(120, 26), UDim2.new(1, -130, 1, -40), 11).TextColor3 =
		KIND_COLORS.info

	refreshStats()
end

local function onModelAdded(model, retried)
	local entityId = getEntityId(model)
	if not entityId then
		if not retried then
			task.delay(0.4, function()
				if model.Parent then
					onModelAdded(model, true)
				end
			end)
		end
		return
	end

	PickupLogger.names[entityId] = model.Name
	PickupLogger.modelIds[model] = entityId
	PickupLogger.spawns += 1

	if not PickupLogger.paused then
		log("spawn", string.format("id=%d  %s", entityId, model.Name))
	end
end

local function onModelRemoved(model)
	local entityId = PickupLogger.modelIds[model]
	if not entityId then
		return
	end

	PickupLogger.modelIds[model] = nil
	PickupLogger.removes += 1

	if not PickupLogger.paused then
		log("remove", string.format("id=%d  %s", entityId, model.Name))
	end
end

local function processQueue()
	local queue = PickupLogger.queue
	PickupLogger.queue = {}

	for _, args in ipairs(queue) do
		local entityId = args[1]
		PickupLogger.totalFires += 1

		local count = (PickupLogger.counts[entityId] or 0) + 1
		PickupLogger.counts[entityId] = count

		if count == 1 then
			PickupLogger.uniqueIds += 1
		end

		local learnedName = PickupLogger.names[entityId]
		local learnedKey = learnedName and normalizeName(learnedName)
		if learnedKey and not PickupLogger.pickableNames[learnedKey] and not EXCLUDED_ITEMS[learnedKey] then
			PickupLogger.pickableNames[learnedKey] = true

			if gui.addChip then
				gui.addChip(learnedName, 2000 + PickupLogger.uniqueIds)
				gui.refreshChips()
			end
		end

		if not PickupLogger.paused then
			local itemName = PickupLogger.names[entityId] or "?"
			local extra = args.n > 1 and ("  extra=" .. serialize({ select(2, table.unpack(args, 1, args.n)) })) or ""
			local text = string.format("id=%s  %s%s", tostring(entityId), itemName, extra)
			local row = PickupLogger.rows[entityId]

			if count == 1 or not row or not row.Parent then
				PickupLogger.rows[entityId] = log("pickup", text .. "  x" .. count)
			else
				PickupLogger.dirty[entityId] = text
			end
		end
	end

	for entityId, text in pairs(PickupLogger.dirty) do
		local row = PickupLogger.rows[entityId]
		if row and row.Parent then
			row.Text = string.format("[%s] [PICKUP] %s  x%d", stamp(), text, PickupLogger.counts[entityId])
		end
		PickupLogger.dirty[entityId] = nil
	end

	local drop = PickupLogger.drop
	if drop.learned and not drop.reported then
		drop.reported = true
		local argsText = serialize({ table.unpack(drop.learned.args, 1, drop.learned.args.n) })
		log("info", string.format("Learned drop: %s args=%s", drop.learned.remote.Name, argsText))

		if gui.dropLearned then
			gui.dropLearned.Text = "Learned: " .. drop.learned.remote.Name .. " " .. argsText
		end
	end

	refreshStats()

	if gui.infiniteStatus and PickupLogger.infinite.enabled then
		gui.infiniteStatus.Text = string.format("Tracking %d items", countInfinite())
	end
end

local function installHook()
	if shared.PickupLoggerHooked then
		return
	end

	shared.PickupLoggerHooked = true

	local oldNamecall
	oldNamecall = hookmetamethod(
		game,
		"__namecall",
		newcclosure(function(self, ...)
			local logger = shared.PickupLogger
			if logger and logger.active then
				if self == logger.remote and getnamecallmethod() == "FireServer" then
					table.insert(logger.queue, table.pack(...))
				elseif logger.drop and logger.drop.learning and getnamecallmethod() == "FireServer" then
					if typeof(self) == "Instance" and self.Parent == logger.networkFolder then
						logger.drop.learned = { remote = self, args = table.pack(...) }
						logger.drop.learning = false
					end
				end
			end

			return oldNamecall(self, ...)
		end)
	)
end

function PickupLogger.detach()
	PickupLogger.active = false

	for _, connection in ipairs(PickupLogger.connections) do
		connection:Disconnect()
	end

	table.clear(PickupLogger.connections)

	if gui.screenGui then
		gui.screenGui:Destroy()
	end
end

function PickupLogger.init()
	local serializerError
	serializer, serializerError = loadSerializer()
	createGui()

	log("info", serializer and "Data2Code loaded." or ("Data2Code unavailable: " .. tostring(serializerError)))

	PickupLogger.remote = findPath(replicatedStorage, PICKUP_PATH)
	PickupLogger.networkFolder = findPath(replicatedStorage, { "Shared", "Universe", "Network", "RemoteEvent" })
	if not PickupLogger.remote then
		log("info", "Pickup remote not found.")
	end

	local modelFolder = workspace:FindFirstChild(MODEL_FOLDER_NAME)
	if modelFolder then
		for _, model in ipairs(modelFolder:GetChildren()) do
			local entityId = getEntityId(model)
			if entityId then
				PickupLogger.names[entityId] = model.Name
				PickupLogger.modelIds[model] = entityId
			end
		end

		table.insert(PickupLogger.connections, modelFolder.ChildAdded:Connect(onModelAdded))
		table.insert(PickupLogger.connections, modelFolder.ChildRemoved:Connect(onModelRemoved))
	else
		log("info", MODEL_FOLDER_NAME .. " not found.")
	end

	table.insert(PickupLogger.connections, runService.Heartbeat:Connect(processQueue))
	table.insert(PickupLogger.connections, runService.RenderStepped:Connect(onInfiniteStep))

	table.insert(
		PickupLogger.connections,
		runService.Heartbeat:Connect(function(deltaTime)
			local drop = PickupLogger.drop
			if not drop.enabled or not drop.learned then
				return
			end

			drop.elapsed += deltaTime
			if drop.elapsed < drop.interval then
				return
			end

			drop.elapsed = 0
			local learned = drop.learned

			pcall(function()
				learned.remote:FireServer(table.unpack(learned.args, 1, learned.args.n))
			end)
		end)
	)

	table.insert(
		PickupLogger.connections,
		userInputService.InputBegan:Connect(function(input, processed)
			if not processed and input.KeyCode == HIDE_KEY then
				gui.main.Visible = not gui.main.Visible
			end
		end)
	)

	installHook()
	log("info", "Hooked Pickup. Use the Infinite tab to start.")
end

if shared.PickupLogger then
	shared.PickupLogger.detach()
end

shared.PickupLogger = PickupLogger
shared.PickupLogger.init()
