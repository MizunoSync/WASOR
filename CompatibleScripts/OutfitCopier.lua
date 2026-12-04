local Players = game:GetService("Players")
local AvatarEditorService = game:GetService("AvatarEditorService")
local MarketplaceService = game:GetService("MarketplaceService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local FILE_NAME = "saved_outfit_data.json"
local MAP_LINK = "https://www.roblox.com/games/12104187655/Untitled-Catalog-Avatar-Creator"

local VH = _G.VoidHub or (getgenv and getgenv().VoidHub) or (shared and shared.VoidHub)
local OUI = {
	running = true,
	targets = {},
	accentButtons = {},
	accentTexts = {},
	accentStrokes = {},
	assetCache = nil,
	currentRenderedIDs = {},
	minimized = false,
	expandedSize = UDim2.new(0, 444, 0, 616),
	CARBON_URL = "https://i.imgur.com/y7SdbnI.png",
	CARBON_PATHS = {
		"WASOR_Assets/carbon_bg.png",
		"WASOR/WASOR_Assets/carbon_bg.png",
		"WASORCLASSIC/WASOR_Assets/carbon_bg.png",
		"carbon_bg.png",
	},
	ICONS = {
		crown = "rbxassetid://10709791437",
		search = "rbxassetid://10734943674",
		globe = "rbxassetid://10723404337",
		users = "rbxassetid://10747373426",
		copy = "rbxassetid://10709812159",
		save = "rbxassetid://10734941499",
		link = "rbxassetid://10723434711",
		sparkles = "rbxassetid://10734965702",
	},
}

local isClassic = false
if VH and VH.UI then
	if (VH.UI.themeColors and VH.UI.themeColors["Studio Classic"]) or (_G.WASOR_ScreenGui and _G.WASOR_ScreenGui:FindFirstChild("StudioTopRibbon")) then
		isClassic = true
	end
end

local Theme
if not isClassic then
	local curAccent = (VH and VH.State and VH.State.currentThemeColor)
		or (VH and VH.UI and VH.UI.themeColors and (VH.UI.themeColors["Red"] or VH.UI.themeColors["Galaxy"]))
		or Color3.fromRGB(218, 38, 38)
	Theme = {
		isModern     = true,
		windowBg     = Color3.fromRGB(8, 9, 13),
		headerBg     = Color3.fromRGB(13, 14, 21),
		surfaceBg    = Color3.fromRGB(14, 15, 22),
		inputBg      = Color3.fromRGB(10, 11, 16),
		listBg       = Color3.fromRGB(9, 10, 14),
		cardBg       = Color3.fromRGB(17, 18, 26),
		cardHover    = Color3.fromRGB(25, 27, 38),
		border       = Color3.fromRGB(40, 42, 56),
		gold         = Color3.fromRGB(232, 194, 102),
		goldDark     = Color3.fromRGB(178, 138, 56),
		accent       = curAccent,
		purple       = Color3.fromRGB(141, 47, 196),
		green        = Color3.fromRGB(46, 204, 113),
		greenDark    = Color3.fromRGB(28, 155, 86),
		red          = Color3.fromRGB(218, 58, 68),
		btnBg        = Color3.fromRGB(24, 26, 36),
		text         = Color3.fromRGB(244, 246, 252),
		textMuted    = Color3.fromRGB(162, 168, 184),
		textDim      = Color3.fromRGB(115, 120, 136),
		font         = Enum.Font.Gotham,
		fontBold     = Enum.Font.GothamBold,
		fontSemibold = Enum.Font.GothamMedium,
	}
else
	Theme = {
		isModern     = false,
		windowBg     = Color3.fromRGB(37, 37, 38),
		headerBg     = Color3.fromRGB(45, 45, 48),
		surfaceBg    = Color3.fromRGB(42, 42, 46),
		inputBg      = Color3.fromRGB(26, 26, 28),
		listBg       = Color3.fromRGB(32, 32, 34),
		cardBg       = Color3.fromRGB(44, 44, 48),
		cardHover    = Color3.fromRGB(56, 56, 62),
		border       = Color3.fromRGB(20, 20, 22),
		gold         = Color3.fromRGB(230, 190, 90),
		goldDark     = Color3.fromRGB(180, 140, 50),
		accent       = Color3.fromRGB(0, 122, 204),
		purple       = Color3.fromRGB(160, 120, 220),
		green        = Color3.fromRGB(76, 175, 80),
		greenDark    = Color3.fromRGB(56, 142, 60),
		red          = Color3.fromRGB(215, 60, 60),
		btnBg        = Color3.fromRGB(50, 50, 54),
		text         = Color3.fromRGB(228, 228, 232),
		textMuted    = Color3.fromRGB(160, 160, 165),
		textDim      = Color3.fromRGB(115, 115, 120),
		font         = Enum.Font.SourceSans,
		fontBold     = Enum.Font.SourceSansBold,
		fontSemibold = Enum.Font.SourceSansSemibold,
	}
end

local guiParent = (gethui and gethui()) or (pcall(function() return CoreGui.Name end) and CoreGui) or LocalPlayer:WaitForChild("PlayerGui")
for _, staleName in ipairs({ "AvatarItemsHUD", "WASOR_OutfitAtelierHUD" }) do
	local old = guiParent:FindFirstChild(staleName)
	if old then pcall(function() old:Destroy() end) end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "WASOR_OutfitAtelierHUD"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = guiParent

function OUI.getCarbonAsset()
	if OUI.assetCache then return OUI.assetCache end
	if getcustomasset and isfile and readfile then
		for _, p in ipairs(OUI.CARBON_PATHS) do
			local ok, ex = pcall(isfile, p)
			if ok and ex then
				local okA, uri = pcall(getcustomasset, p)
				if okA and uri then OUI.assetCache = uri; return uri end
			end
		end
	end
	if writefile and getcustomasset and game.HttpGet then
		local ok, raw = pcall(function() return game:HttpGet(OUI.CARBON_URL, true) end)
		if ok and raw and #raw > 200 then
			pcall(function() if makefolder and not isfolder("WASOR_Assets") then makefolder("WASOR_Assets") end end)
			pcall(writefile, "WASOR_Assets/carbon_bg.png", raw)
			local okA, uri = pcall(getcustomasset, "WASOR_Assets/carbon_bg.png")
			if okA and uri then OUI.assetCache = uri; return uri end
		end
	end
	return nil
end

function OUI.applyOutline(obj)
	if not Theme.isModern or not obj or (not obj:IsA("TextLabel") and not obj:IsA("TextButton")) then return end
	local curS = VH and VH.State and VH.State.S
	local mode = (curS and curS.UITextOutlineMode) or "Black Outline"
	pcall(function()
		if mode == "None" or mode == "None (No Outline)" then
			obj.TextStrokeTransparency = 1
		elseif mode == "Match Theme" or mode == "Match Menu Theme" then
			obj.TextStrokeColor3 = Theme.accent
			obj.TextStrokeTransparency = 0.45
		else
			obj.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			obj.TextStrokeTransparency = 0.28
		end
	end)
end

if Theme.isModern then
	ScreenGui.DescendantAdded:Connect(OUI.applyOutline)
end

local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = OUI.expandedSize
MainFrame.Position = UDim2.new(0.5, -222, 0.5, -308)
MainFrame.BackgroundColor3 = Theme.windowBg
MainFrame.BorderSizePixel = Theme.isModern and 0 or 1
MainFrame.BorderColor3 = Theme.border
MainFrame.Active = true
MainFrame.ClipsDescendants = true
MainFrame.Parent = ScreenGui

if Theme.isModern then
	Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 10)
	local outerStroke = Instance.new("UIStroke", MainFrame)
	outerStroke.Color = Theme.gold
	outerStroke.Thickness = 1.4
	outerStroke.Transparency = 0.25
	local sGrad = Instance.new("UIGradient", outerStroke)
	sGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.gold),
		ColorSequenceKeypoint.new(0.5, Theme.accent),
		ColorSequenceKeypoint.new(1, Theme.goldDark),
	})
	sGrad.Rotation = 35
	table.insert(OUI.accentStrokes, sGrad)

	local carbonImg = Instance.new("ImageLabel")
	carbonImg.Name = "CarbonBg"
	carbonImg.Size = UDim2.new(1, 0, 1, -48)
	carbonImg.Position = UDim2.new(0, 0, 0, 48)
	carbonImg.BackgroundTransparency = 1
	carbonImg.BorderSizePixel = 0
	carbonImg.ScaleType = Enum.ScaleType.Crop
	carbonImg.ImageColor3 = Color3.fromRGB(255, 255, 255)
	carbonImg.ImageTransparency = 0.04
	carbonImg.Visible = false
	carbonImg.ZIndex = 1
	carbonImg.Parent = MainFrame
	Instance.new("UICorner", carbonImg).CornerRadius = UDim.new(0, 10)
	table.insert(OUI.targets, { img = carbonImg, classic = 0.04, glass = 0.24 })
	task.spawn(function()
		local uri = OUI.getCarbonAsset()
		if uri and carbonImg and carbonImg.Parent then
			carbonImg.Image = uri
			local sNow = VH and VH.State and VH.State.S
			local isGlass = sNow and sNow.UITransparencyMode == "See-Through"
			carbonImg.Visible = (not sNow) or (sNow.PanelCarbonBg ~= false)
			carbonImg.ImageTransparency = isGlass and 0.24 or 0.04
		end
	end)
end

-- Header bar (draggable)
local HeaderBar = Instance.new("Frame")
HeaderBar.Name = "HeaderBar"
HeaderBar.Size = UDim2.new(1, 0, 0, 48)
HeaderBar.BackgroundColor3 = Theme.headerBg
HeaderBar.BorderSizePixel = Theme.isModern and 0 or 1
HeaderBar.BorderColor3 = Theme.border
HeaderBar.ZIndex = 3
HeaderBar.Parent = MainFrame
if Theme.isModern then
	Instance.new("UICorner", HeaderBar).CornerRadius = UDim.new(0, 10)
	local hbFill = Instance.new("Frame")
	hbFill.Size = UDim2.new(1, 0, 0, 10); hbFill.Position = UDim2.new(0, 0, 1, -10)
	hbFill.BackgroundColor3 = Theme.headerBg; hbFill.BorderSizePixel = 0; hbFill.ZIndex = 3; hbFill.Parent = HeaderBar
	local hbDivider = Instance.new("Frame")
	hbDivider.Size = UDim2.new(1, 0, 0, 1); hbDivider.Position = UDim2.new(0, 0, 1, -1)
	hbDivider.BackgroundColor3 = Theme.border; hbDivider.BorderSizePixel = 0; hbDivider.ZIndex = 4; hbDivider.Parent = HeaderBar
end

do
	local dragging, dragStart, startPos = false, nil, nil
	HeaderBar.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = true; dragStart = inp.Position; startPos = MainFrame.Position
		end
	end)
	HeaderBar.InputEnded:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			local delta = inp.Position - dragStart
			MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)
end

local CrestBadge = Instance.new("Frame")
CrestBadge.Size = UDim2.new(0, 30, 0, 30)
CrestBadge.Position = UDim2.new(0, 12, 0.5, -15)
CrestBadge.BackgroundColor3 = Theme.surfaceBg
CrestBadge.BorderSizePixel = 0
CrestBadge.ZIndex = 4
CrestBadge.Parent = HeaderBar
Instance.new("UICorner", CrestBadge).CornerRadius = UDim.new(0, 7)
do
	local cs = Instance.new("UIStroke", CrestBadge)
	cs.Color = Theme.gold
	cs.Thickness = 1.1
	cs.Transparency = 0.25
end
local CrestIcon = Instance.new("ImageLabel")
CrestIcon.Size = UDim2.new(0, 16, 0, 16)
CrestIcon.Position = UDim2.new(0.5, -8, 0.5, -8)
CrestIcon.BackgroundTransparency = 1
CrestIcon.Image = OUI.ICONS.crown
CrestIcon.ImageColor3 = Theme.gold
CrestIcon.ScaleType = Enum.ScaleType.Fit
CrestIcon.ZIndex = 5
CrestIcon.Parent = CrestBadge

local HeaderTitle = Instance.new("TextLabel")
HeaderTitle.Size = UDim2.new(1, -120, 0, 18)
HeaderTitle.Position = UDim2.new(0, 50, 0, 7)
HeaderTitle.BackgroundTransparency = 1
HeaderTitle.Text = "ATELIER  //  OUTFIT INSPECTOR"
HeaderTitle.TextColor3 = Theme.gold
HeaderTitle.Font = Theme.fontBold
HeaderTitle.TextSize = 13
HeaderTitle.TextXAlignment = Enum.TextXAlignment.Left
HeaderTitle.ZIndex = 4
HeaderTitle.Parent = HeaderBar

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -120, 0, 14)
Title.Position = UDim2.new(0, 50, 0, 25)
Title.BackgroundTransparency = 1
Title.Text = "Viewing: Initializing archive..."
Title.TextColor3 = Theme.textMuted
Title.Font = Theme.fontSemibold
Title.TextSize = 10.5
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.TextTruncate = Enum.TextTruncate.AtEnd
Title.ZIndex = 4
Title.Parent = HeaderBar

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 26, 0, 24)
MinBtn.Position = UDim2.new(1, -64, 0.5, -12)
MinBtn.BackgroundColor3 = Theme.btnBg
MinBtn.BorderSizePixel = 0
MinBtn.Text = "-"
MinBtn.TextColor3 = Theme.textMuted
MinBtn.TextSize = 12
MinBtn.Font = Theme.fontBold
MinBtn.AutoButtonColor = false
MinBtn.ZIndex = 5
MinBtn.Parent = HeaderBar
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 6)

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 26, 0, 24)
CloseBtn.Position = UDim2.new(1, -32, 0.5, -12)
CloseBtn.BackgroundColor3 = Theme.btnBg
CloseBtn.BorderSizePixel = 0
CloseBtn.Text = "X"
CloseBtn.TextColor3 = Theme.red
CloseBtn.TextSize = 12
CloseBtn.Font = Theme.fontBold
CloseBtn.AutoButtonColor = false
CloseBtn.ZIndex = 5
CloseBtn.Parent = HeaderBar
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 6)
CloseBtn.MouseEnter:Connect(function() CloseBtn.BackgroundColor3 = Theme.red; CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255) end)
CloseBtn.MouseLeave:Connect(function() CloseBtn.BackgroundColor3 = Theme.btnBg; CloseBtn.TextColor3 = Theme.red end)

local BodyWrap = Instance.new("Frame")
BodyWrap.Size = UDim2.new(1, 0, 1, -48)
BodyWrap.Position = UDim2.new(0, 0, 0, 48)
BodyWrap.BackgroundTransparency = 1
BodyWrap.ZIndex = 2
BodyWrap.Parent = MainFrame

-- Hero portrait & valuation summary card
local SummaryCard = Instance.new("Frame")
SummaryCard.Size = UDim2.new(1, -24, 0, 74)
SummaryCard.Position = UDim2.new(0, 12, 0, 10)
SummaryCard.BackgroundColor3 = Theme.surfaceBg
SummaryCard.BackgroundTransparency = Theme.isModern and 0.24 or 0
SummaryCard.BorderSizePixel = 0
SummaryCard.ZIndex = 3
SummaryCard.Parent = BodyWrap
Instance.new("UICorner", SummaryCard).CornerRadius = UDim.new(0, 8)
do
	local st = Instance.new("UIStroke", SummaryCard)
	st.Color = Theme.border
	st.Thickness = 1
end

local PortraitRing = Instance.new("Frame")
PortraitRing.Size = UDim2.new(0, 54, 0, 54)
PortraitRing.Position = UDim2.new(0, 10, 0.5, -27)
PortraitRing.BackgroundColor3 = Theme.inputBg
PortraitRing.BorderSizePixel = 0
PortraitRing.ZIndex = 4
PortraitRing.Parent = SummaryCard
Instance.new("UICorner", PortraitRing).CornerRadius = UDim.new(1, 0)
do
	local rs = Instance.new("UIStroke", PortraitRing)
	rs.Color = Theme.gold
	rs.Thickness = 1.4
	rs.Transparency = 0.2
end

local PortraitImg = Instance.new("ImageLabel")
PortraitImg.Size = UDim2.new(1, -4, 1, -4)
PortraitImg.Position = UDim2.new(0, 2, 0, 2)
PortraitImg.BackgroundTransparency = 1
PortraitImg.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(LocalPlayer.UserId) .. "&w=150&h=150"
PortraitImg.ZIndex = 5
PortraitImg.Parent = PortraitRing
Instance.new("UICorner", PortraitImg).CornerRadius = UDim.new(1, 0)

local SubjectLabel = Instance.new("TextLabel")
SubjectLabel.Size = UDim2.new(1, -86, 0, 20)
SubjectLabel.Position = UDim2.new(0, 74, 0, 12)
SubjectLabel.BackgroundTransparency = 1
SubjectLabel.Text = LocalPlayer.DisplayName .. "  [@" .. LocalPlayer.Name .. "]"
SubjectLabel.TextColor3 = Theme.text
SubjectLabel.Font = Theme.fontBold
SubjectLabel.TextSize = 13.5
SubjectLabel.TextXAlignment = Enum.TextXAlignment.Left
SubjectLabel.TextTruncate = Enum.TextTruncate.AtEnd
SubjectLabel.ZIndex = 4
SubjectLabel.Parent = SummaryCard

local TotalLabel = Instance.new("TextLabel")
TotalLabel.Size = UDim2.new(1, -166, 0, 18)
TotalLabel.Position = UDim2.new(0, 74, 0, 36)
TotalLabel.BackgroundTransparency = 1
TotalLabel.Text = "Valuation: Initializing..."
TotalLabel.TextColor3 = Theme.gold
TotalLabel.TextSize = 12
TotalLabel.Font = Theme.fontBold
TotalLabel.TextXAlignment = Enum.TextXAlignment.Left
TotalLabel.TextTruncate = Enum.TextTruncate.AtEnd
TotalLabel.ZIndex = 4
TotalLabel.Parent = SummaryCard

local AssetCountPill = Instance.new("TextLabel")
AssetCountPill.Size = UDim2.new(0, 78, 0, 20)
AssetCountPill.Position = UDim2.new(1, -88, 0, 35)
AssetCountPill.BackgroundColor3 = Theme.btnBg
AssetCountPill.BackgroundTransparency = 0.15
AssetCountPill.Text = "0 Assets"
AssetCountPill.TextColor3 = Theme.textMuted
AssetCountPill.TextSize = 10.5
AssetCountPill.Font = Theme.fontSemibold
AssetCountPill.ZIndex = 4
AssetCountPill.Parent = SummaryCard
Instance.new("UICorner", AssetCountPill).CornerRadius = UDim.new(1, 0)

-- Search bar + Server / Global lookup controls
local SearchFrame = Instance.new("Frame")
SearchFrame.Size = UDim2.new(1, -24, 0, 34)
SearchFrame.Position = UDim2.new(0, 12, 0, 92)
SearchFrame.BackgroundTransparency = 1
SearchFrame.ZIndex = 3
SearchFrame.Parent = BodyWrap

local SearchWrap = Instance.new("Frame")
SearchWrap.Size = UDim2.new(0.54, -4, 1, 0)
SearchWrap.BackgroundColor3 = Theme.inputBg
SearchWrap.BackgroundTransparency = Theme.isModern and 0.16 or 0
SearchWrap.BorderSizePixel = 0
SearchWrap.ZIndex = 3
SearchWrap.Parent = SearchFrame
Instance.new("UICorner", SearchWrap).CornerRadius = UDim.new(0, 6)
local SearchStroke = Instance.new("UIStroke", SearchWrap)
SearchStroke.Color = Theme.border
SearchStroke.Thickness = 1

local SearchIcon = Instance.new("ImageLabel")
SearchIcon.Size = UDim2.new(0, 13, 0, 13)
SearchIcon.Position = UDim2.new(0, 9, 0.5, -6.5)
SearchIcon.BackgroundTransparency = 1
SearchIcon.Image = OUI.ICONS.search
SearchIcon.ImageColor3 = Theme.textDim
SearchIcon.ScaleType = Enum.ScaleType.Fit
SearchIcon.ZIndex = 4
SearchIcon.Parent = SearchWrap

local PlayerInput = Instance.new("TextBox")
PlayerInput.Size = UDim2.new(1, -32, 1, 0)
PlayerInput.Position = UDim2.new(0, 27, 0, 0)
PlayerInput.BackgroundTransparency = 1
PlayerInput.TextColor3 = Theme.text
PlayerInput.PlaceholderColor3 = Theme.textDim
PlayerInput.PlaceholderText = "Player name (blank = Self)..."
PlayerInput.Text = ""
PlayerInput.Font = Theme.font
PlayerInput.TextSize = 11.5
PlayerInput.TextXAlignment = Enum.TextXAlignment.Left
PlayerInput.ClearTextOnFocus = false
PlayerInput.ZIndex = 4
PlayerInput.Parent = SearchWrap
PlayerInput.Focused:Connect(function() SearchStroke.Color = Theme.gold end)
PlayerInput.FocusLost:Connect(function() SearchStroke.Color = Theme.border end)

local SearchBtn = Instance.new("TextButton")
SearchBtn.Size = UDim2.new(0.23, -3, 1, 0)
SearchBtn.Position = UDim2.new(0.54, 4, 0, 0)
SearchBtn.BackgroundColor3 = Theme.accent
SearchBtn.Text = "Server"
SearchBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
SearchBtn.Font = Theme.fontBold
SearchBtn.TextSize = 11.5
SearchBtn.BorderSizePixel = 0
SearchBtn.AutoButtonColor = false
SearchBtn.ZIndex = 4
SearchBtn.Parent = SearchFrame
Instance.new("UICorner", SearchBtn).CornerRadius = UDim.new(0, 6)
table.insert(OUI.accentButtons, SearchBtn)

local GlobalBtn = Instance.new("TextButton")
GlobalBtn.Size = UDim2.new(0.23, -3, 1, 0)
GlobalBtn.Position = UDim2.new(0.77, 4, 0, 0)
GlobalBtn.BackgroundColor3 = Theme.purple
GlobalBtn.Text = "Global"
GlobalBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
GlobalBtn.Font = Theme.fontBold
GlobalBtn.TextSize = 11.5
GlobalBtn.BorderSizePixel = 0
GlobalBtn.AutoButtonColor = false
GlobalBtn.ZIndex = 4
GlobalBtn.Parent = SearchFrame
Instance.new("UICorner", GlobalBtn).CornerRadius = UDim.new(0, 6)
do
	local gg = Instance.new("UIGradient", GlobalBtn)
	gg.Color = ColorSequence.new(Color3.fromRGB(154, 68, 224), Color3.fromRGB(106, 36, 165))
	gg.Rotation = 90
end

-- Scrolling Catalog Container
local ListShell = Instance.new("Frame")
ListShell.Size = UDim2.new(1, -24, 1, -226)
ListShell.Position = UDim2.new(0, 12, 0, 134)
ListShell.BackgroundColor3 = Theme.listBg
ListShell.BackgroundTransparency = Theme.isModern and 0.36 or 0
ListShell.BorderSizePixel = 0
ListShell.ClipsDescendants = true
ListShell.ZIndex = 3
ListShell.Parent = BodyWrap
Instance.new("UICorner", ListShell).CornerRadius = UDim.new(0, 8)
do
	local ls = Instance.new("UIStroke", ListShell)
	ls.Color = Theme.border
	ls.Thickness = 1
end

local ScrollingList = Instance.new("ScrollingFrame")
ScrollingList.Size = UDim2.new(1, -4, 1, -4)
ScrollingList.Position = UDim2.new(0, 2, 0, 2)
ScrollingList.BackgroundTransparency = 1
ScrollingList.BorderSizePixel = 0
ScrollingList.ScrollBarThickness = 4
ScrollingList.ScrollBarImageColor3 = Theme.gold
ScrollingList.CanvasSize = UDim2.new(0, 0, 0, 0)
ScrollingList.AutomaticCanvasSize = Enum.AutomaticSize.Y
ScrollingList.ClipsDescendants = true
ScrollingList.ZIndex = 4
ScrollingList.Parent = ListShell

local ListLayout = Instance.new("UIListLayout")
ListLayout.SortOrder = Enum.SortOrder.LayoutOrder
ListLayout.Padding = UDim.new(0, 6)
ListLayout.Parent = ScrollingList

local ListPadding = Instance.new("UIPadding")
ListPadding.PaddingTop = UDim.new(0, 6)
ListPadding.PaddingBottom = UDim.new(0, 6)
ListPadding.PaddingLeft = UDim.new(0, 6)
ListPadding.PaddingRight = UDim.new(0, 8)
ListPadding.Parent = ScrollingList

-- Noble Bottom Dock
local BottomFrame = Instance.new("Frame")
BottomFrame.Size = UDim2.new(1, -24, 0, 78)
BottomFrame.Position = UDim2.new(0, 12, 1, -86)
BottomFrame.BackgroundTransparency = 1
BottomFrame.ZIndex = 3
BottomFrame.Parent = BodyWrap

local function createNobleButton(text, bgCol, size, pos, parent, strokeCol)
	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = bgCol
	btn.BackgroundTransparency = 0.08
	btn.Text = text
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.TextSize = 11.5
	btn.Font = Theme.fontBold
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.ZIndex = 4
	btn.Parent = parent
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
	local st = Instance.new("UIStroke", btn)
	st.Color = strokeCol or Theme.border
	st.Thickness = 1
	st.Transparency = 0.3
	btn.MouseEnter:Connect(function() btn.BackgroundTransparency = 0; st.Transparency = 0.05 end)
	btn.MouseLeave:Connect(function() btn.BackgroundTransparency = 0.08; st.Transparency = 0.3 end)
	return btn
end

local CopyBtn = createNobleButton("Copy All IDs", Theme.btnBg, UDim2.new(0.5, -4, 0, 34), UDim2.new(0, 0, 0, 0), BottomFrame)
local UpdateBtn = createNobleButton("Save Outfit JSON", Theme.btnBg, UDim2.new(0.5, -4, 0, 34), UDim2.new(0.5, 4, 0, 0), BottomFrame)
local CopyMapBtn = createNobleButton("Copy Catalog Avatar Map Link", Theme.accent, UDim2.new(1, 0, 0, 34), UDim2.new(0, 0, 0, 40), BottomFrame, Theme.gold)
table.insert(OUI.accentButtons, CopyMapBtn)

local function setPortraitUserId(uid)
	if uid and tonumber(uid) then
		PortraitImg.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(uid) .. "&w=150&h=150"
	else
		PortraitImg.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(LocalPlayer.UserId) .. "&w=150&h=150"
	end
end

local function extractIDs(description)
	local ids = {}
	local properties = {
		"HatAccessory", "HairAccessory", "FaceAccessory", "NeckAccessory",
		"ShouldersAccessory", "FrontAccessory", "BackAccessory", "WaistAccessory",
		"Shirt", "Pants", "GraphicTShirt", "Face", "Head", "Torso", "LeftArm",
		"RightArm", "LeftLeg", "RightLeg", "RunAnimation", "WalkAnimation",
		"FallAnimation", "JumpAnimation", "IdleAnimation", "SwimAnimation", "ClimbAnimation",
	}
	for _, prop in ipairs(properties) do
		local success, val = pcall(function() return description[prop] end)
		if success then
			if type(val) == "string" and val ~= "" and val ~= "0" then
				for id in string.gmatch(val, "%d+") do
					table.insert(ids, tonumber(id))
				end
			elseif type(val) == "number" and val > 0 then
				table.insert(ids, val)
			end
		end
	end
	return ids
end

local function getAvatarIDsFromPlayer(p)
	if not p or not p.Character then return {} end
	local humanoid = p.Character:FindFirstChild("Humanoid")
	if not humanoid then return {} end
	return extractIDs(humanoid:GetAppliedDescription())
end

local function getPlayerFromString(str)
	if not str or str == "" then return nil end
	str = string.lower(str)
	for _, p in ipairs(Players:GetPlayers()) do
		if string.lower(string.sub(p.Name, 1, #str)) == str or string.lower(string.sub(p.DisplayName, 1, #str)) == str then
			return p
		end
	end
	return nil
end

local function getSavedIDs()
	if isfile and isfile(FILE_NAME) then
		local success, content = pcall(readfile, FILE_NAME)
		if success then
			local s2, decoded = pcall(HttpService.JSONDecode, HttpService, content)
			if s2 and type(decoded) == "table" then return decoded end
		end
	end
	return nil
end

local function saveIDs(ids)
	if writefile then
		local success, encoded = pcall(HttpService.JSONEncode, HttpService, ids)
		if success then pcall(writefile, FILE_NAME, encoded) end
	end
end

local function formatCommas(n)
	local s = tostring(math.floor(tonumber(n) or 0))
	return s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

local function renderItems(itemIDs)
	OUI.currentRenderedIDs = itemIDs
	for _, child in ipairs(ScrollingList:GetChildren()) do
		if child:IsA("Frame") or child:IsA("TextLabel") then child:Destroy() end
	end
	AssetCountPill.Text = string.format("%d %s", #itemIDs, (#itemIDs == 1) and "Asset" or "Assets")

	if #itemIDs == 0 then
		TotalLabel.Text = "No equippable items found."
		TotalLabel.TextColor3 = Theme.red
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 48)
		empty.BackgroundTransparency = 1
		empty.Text = "No outfit items detected in this record."
		empty.TextColor3 = Theme.textDim
		empty.Font = Theme.fontSemibold
		empty.TextSize = 11.5
		empty.Parent = ScrollingList
		return
	end

	TotalLabel.Text = "Appraising via AvatarEditorService..."
	TotalLabel.TextColor3 = Theme.gold
	local totalValue = 0

	task.spawn(function()
		local success, details = pcall(function()
			return AvatarEditorService:GetBatchItemDetails(itemIDs, Enum.AvatarItemType.Asset)
		end)

		if success and details then
			for _, info in ipairs(details) do
				local price = info.Price or 0
				local name = info.Name or "Unknown Asset"
				local id = info.Id
				totalValue = totalValue + price

				local card = Instance.new("Frame")
				card.Size = UDim2.new(1, 0, 0, 56)
				card.BackgroundColor3 = Theme.cardBg
				card.BackgroundTransparency = Theme.isModern and 0.20 or 0
				card.BorderSizePixel = 0
				card.ZIndex = 5
				card.Parent = ScrollingList
				Instance.new("UICorner", card).CornerRadius = UDim.new(0, 7)
				local cardStroke = Instance.new("UIStroke", card)
				cardStroke.Color = Theme.border
				cardStroke.Thickness = 1

				card.MouseEnter:Connect(function()
					card.BackgroundColor3 = Theme.cardHover
					cardStroke.Color = Theme.gold
				end)
				card.MouseLeave:Connect(function()
					card.BackgroundColor3 = Theme.cardBg
					cardStroke.Color = Theme.border
				end)

				local thumbBg = Instance.new("Frame")
				thumbBg.Size = UDim2.new(0, 44, 0, 44)
				thumbBg.Position = UDim2.new(0, 6, 0.5, -22)
				thumbBg.BackgroundColor3 = Theme.inputBg
				thumbBg.BorderSizePixel = 0
				thumbBg.ZIndex = 6
				thumbBg.Parent = card
				Instance.new("UICorner", thumbBg).CornerRadius = UDim.new(0, 6)

				local icon = Instance.new("ImageLabel")
				icon.Size = UDim2.new(1, -4, 1, -4)
				icon.Position = UDim2.new(0, 2, 0, 2)
				icon.BackgroundTransparency = 1
				icon.Image = "rbxthumb://type=Asset&id=" .. tostring(id) .. "&w=150&h=150"
				icon.ZIndex = 7
				icon.Parent = thumbBg
				Instance.new("UICorner", icon).CornerRadius = UDim.new(0, 5)

				local nameLabel = Instance.new("TextLabel")
				nameLabel.Size = UDim2.new(1, -206, 0, 20)
				nameLabel.Position = UDim2.new(0, 58, 0, 8)
				nameLabel.BackgroundTransparency = 1
				nameLabel.Text = name
				nameLabel.TextColor3 = Theme.text
				nameLabel.TextSize = 12
				nameLabel.Font = Theme.fontBold
				nameLabel.TextXAlignment = Enum.TextXAlignment.Left
				nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
				nameLabel.ZIndex = 6
				nameLabel.Parent = card

				local idBtn = Instance.new("TextButton")
				idBtn.Size = UDim2.new(0, 120, 0, 16)
				idBtn.Position = UDim2.new(0, 58, 0, 30)
				idBtn.BackgroundTransparency = 1
				idBtn.Text = "ID: " .. tostring(id) .. "  [Copy]"
				idBtn.TextColor3 = Theme.textMuted
				idBtn.TextSize = 10
				idBtn.Font = Theme.font
				idBtn.TextXAlignment = Enum.TextXAlignment.Left
				idBtn.ZIndex = 6
				idBtn.Parent = card
				idBtn.MouseButton1Click:Connect(function()
					if setclipboard then
						setclipboard(tostring(id))
						idBtn.Text = "Copied ID!"
						idBtn.TextColor3 = Theme.green
						task.delay(1, function()
							if idBtn and idBtn.Parent then
								idBtn.Text = "ID: " .. tostring(id) .. "  [Copy]"
								idBtn.TextColor3 = Theme.textMuted
							end
						end)
					end
				end)

				local priceLabel = Instance.new("TextLabel")
				priceLabel.Size = UDim2.new(0, 74, 1, 0)
				priceLabel.Position = UDim2.new(1, -142, 0, 0)
				priceLabel.BackgroundTransparency = 1
				priceLabel.Text = price > 0 and ("R$ " .. formatCommas(price)) or "Off-sale"
				priceLabel.TextColor3 = price > 0 and Theme.gold or Theme.textDim
				priceLabel.TextSize = 11.5
				priceLabel.Font = Theme.fontBold
				priceLabel.TextXAlignment = Enum.TextXAlignment.Right
				priceLabel.ZIndex = 6
				priceLabel.Parent = card

				local singleBuyBtn = Instance.new("TextButton")
				singleBuyBtn.Size = UDim2.new(0, 56, 0, 26)
				singleBuyBtn.Position = UDim2.new(1, -62, 0.5, -13)
				singleBuyBtn.BackgroundColor3 = price > 0 and Theme.green or Theme.btnBg
				singleBuyBtn.Text = price > 0 and "Buy" or "N/A"
				singleBuyBtn.TextColor3 = price > 0 and Color3.fromRGB(255, 255, 255) or Theme.textDim
				singleBuyBtn.Font = Theme.fontBold
				singleBuyBtn.TextSize = 11
				singleBuyBtn.BorderSizePixel = 0
				singleBuyBtn.AutoButtonColor = false
				singleBuyBtn.ZIndex = 6
				singleBuyBtn.Parent = card
				Instance.new("UICorner", singleBuyBtn).CornerRadius = UDim.new(0, 5)
				if price > 0 then
					local bg = Instance.new("UIGradient", singleBuyBtn)
					bg.Color = ColorSequence.new(Theme.green, Theme.greenDark)
					bg.Rotation = 90
				end

				singleBuyBtn.MouseButton1Click:Connect(function()
					if price > 0 then
						pcall(function() MarketplaceService:PromptPurchase(LocalPlayer, id) end)
					end
				end)
			end

			TotalLabel.Text = "Total Appraisal: R$ " .. formatCommas(totalValue)
			TotalLabel.TextColor3 = Theme.gold
		else
			TotalLabel.Text = "Failed to load via AvatarEditorService."
			TotalLabel.TextColor3 = Theme.red
		end
	end)
end

CloseBtn.MouseButton1Click:Connect(function()
	OUI.running = false
	ScreenGui:Destroy()
end)

MinBtn.MouseButton1Click:Connect(function()
	OUI.minimized = not OUI.minimized
	MinBtn.Text = OUI.minimized and "+" or "-"
	BodyWrap.Visible = not OUI.minimized
	local targetSize = OUI.minimized and UDim2.new(0, 444, 0, 48) or OUI.expandedSize
	TweenService:Create(MainFrame, TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = targetSize }):Play()
end)

CopyMapBtn.MouseButton1Click:Connect(function()
	if setclipboard then
		setclipboard(MAP_LINK)
		CopyMapBtn.Text = "Catalog Map Link Copied!"
		CopyMapBtn.BackgroundColor3 = Theme.green
		task.wait(1.5)
		if CopyMapBtn and CopyMapBtn.Parent then
			CopyMapBtn.Text = "Copy Catalog Avatar Map Link"
			CopyMapBtn.BackgroundColor3 = Theme.accent
		end
	end
end)

SearchBtn.MouseButton1Click:Connect(function()
	local query = PlayerInput.Text
	if query == "" then
		Title.Text = "Viewing: Your Active Outfit"
		SubjectLabel.Text = LocalPlayer.DisplayName .. "  [@" .. LocalPlayer.Name .. "]"
		setPortraitUserId(LocalPlayer.UserId)
		renderItems(getAvatarIDsFromPlayer(LocalPlayer) or {})
		return
	end

	local target = getPlayerFromString(query)
	if target then
		Title.Text = "Viewing (Server): " .. target.DisplayName
		SubjectLabel.Text = target.DisplayName .. "  [@" .. target.Name .. "]"
		setPortraitUserId(target.UserId)
		local ids = getAvatarIDsFromPlayer(target)
		if #ids > 0 then
			renderItems(ids)
		else
			TotalLabel.Text = "Character not loaded for " .. target.Name
			TotalLabel.TextColor3 = Theme.red
			renderItems({})
		end
	else
		TotalLabel.Text = "Player not found in server!"
		TotalLabel.TextColor3 = Theme.red
	end
end)

GlobalBtn.MouseButton1Click:Connect(function()
	local query = PlayerInput.Text
	if query == "" then
		Title.Text = "Viewing: Your Active Outfit"
		SubjectLabel.Text = LocalPlayer.DisplayName .. "  [@" .. LocalPlayer.Name .. "]"
		setPortraitUserId(LocalPlayer.UserId)
		renderItems(getAvatarIDsFromPlayer(LocalPlayer) or {})
		return
	end

	TotalLabel.Text = "Querying Roblox Global Registry..."
	TotalLabel.TextColor3 = Theme.gold

	task.spawn(function()
		local success, userId = pcall(function() return Players:GetUserIdFromNameAsync(query) end)
		if success and userId then
			setPortraitUserId(userId)
			local s2, desc = pcall(function() return Players:GetHumanoidDescriptionFromUserId(userId) end)
			if s2 and desc then
				Title.Text = "Viewing (Global Archive): " .. query
				SubjectLabel.Text = query .. "  [ID: " .. tostring(userId) .. "]"
				local ids = extractIDs(desc)
				if #ids > 0 then
					renderItems(ids)
				else
					TotalLabel.Text = "User has no items equipped."
					TotalLabel.TextColor3 = Theme.red
					renderItems({})
				end
			else
				TotalLabel.Text = "Failed to load global avatar."
				TotalLabel.TextColor3 = Theme.red
			end
		else
			TotalLabel.Text = "User not found!"
			TotalLabel.TextColor3 = Theme.red
		end
	end)
end)

CopyBtn.MouseButton1Click:Connect(function()
	if setclipboard then
		setclipboard(table.concat(OUI.currentRenderedIDs, "\n"))
		CopyBtn.Text = "Copied All IDs!"
		CopyBtn.BackgroundColor3 = Theme.green
		task.wait(1.5)
		if CopyBtn and CopyBtn.Parent then
			CopyBtn.Text = "Copy All IDs"
			CopyBtn.BackgroundColor3 = Theme.btnBg
		end
	end
end)

UpdateBtn.MouseButton1Click:Connect(function()
	UpdateBtn.Text = "Saving Archive..."
	saveIDs(OUI.currentRenderedIDs)
	Title.Text = "Viewing: JSON Saved Outfit"
	task.wait(0.6)
	if UpdateBtn and UpdateBtn.Parent then
		UpdateBtn.Text = "Save Outfit JSON"
	end
end)

if Theme.isModern then
	for _, d in ipairs(ScreenGui:GetDescendants()) do OUI.applyOutline(d) end
	task.spawn(function()
		local lastSig = ""
		while OUI.running and ScreenGui and ScreenGui.Parent do
			task.wait(0.3)
			local st = VH and VH.State
			local curS = st and st.S
			local c = st and st.currentThemeColor
			local carbTint = (VH and VH.UI and VH.UI.getCarbonTintColor) and VH.UI.getCarbonTintColor() or Color3.fromRGB(255, 255, 255)
			local sig = tostring(c) .. "|" .. tostring(carbTint) .. "|" .. tostring((not curS) or (curS.PanelCarbonBg ~= false)) .. "|" .. tostring(curS and curS.UITransparencyMode or "Classic") .. "|" .. tostring(curS and curS.UITextOutlineMode or "Black Outline")
			if sig ~= lastSig then
				lastSig = sig
				if c and (c.R > 0 or c.G > 0 or c.B > 0) then Theme.accent = c end
				local showCarb = (not curS) or (curS.PanelCarbonBg ~= false)
				local isGlass = curS and curS.UITransparencyMode == "See-Through"
				if MainFrame and MainFrame.Parent then
					MainFrame.BackgroundTransparency = isGlass and (showCarb and 0.14 or 0.24) or 0
				end
				for _, t in ipairs(OUI.targets) do
					if t.img and t.img.Parent then
						t.img.Visible = showCarb and (t.img.Image ~= "")
						t.img.ImageTransparency = isGlass and t.glass or t.classic
						t.img.ImageColor3 = carbTint
					end
				end
				for _, b in ipairs(OUI.accentButtons) do
					if b and b.Parent and b.BackgroundColor3 ~= Theme.green then
						b.BackgroundColor3 = Theme.accent
					end
				end
				for _, sg in ipairs(OUI.accentStrokes) do
					if sg and sg.Parent then
						sg.Color = ColorSequence.new({
							ColorSequenceKeypoint.new(0, Theme.gold),
							ColorSequenceKeypoint.new(0.5, Theme.accent),
							ColorSequenceKeypoint.new(1, Theme.goldDark),
						})
					end
				end
				if ScreenGui then
					for _, d in ipairs(ScreenGui:GetDescendants()) do OUI.applyOutline(d) end
				end
			end
		end
	end)
end

local function init()
	local ids = getSavedIDs()
	if ids then
		Title.Text = "Viewing: JSON Saved Outfit"
		SubjectLabel.Text = "Local Outfit JSON  [" .. tostring(#ids) .. " IDs]"
		setPortraitUserId(LocalPlayer.UserId)
		renderItems(ids)
	else
		Title.Text = "Viewing: Your Active Outfit"
		SubjectLabel.Text = LocalPlayer.DisplayName .. "  [@" .. LocalPlayer.Name .. "]"
		setPortraitUserId(LocalPlayer.UserId)
		local current = getAvatarIDsFromPlayer(LocalPlayer) or {}
		saveIDs(current)
		renderItems(current)
	end
end

init()
