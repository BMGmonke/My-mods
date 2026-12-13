-- GUI-only framebuffer output. No MeshPart, SurfaceAppearance, or mesh APIs.
local Video = {}
Video.__index = Video

function Video.new(parent, width, height, scale)
    local gui = parent:FindFirstChild("GenesisDisplay")
    if not gui then
        gui = Instance.new("ScreenGui")
        gui.Name = "GenesisDisplay"
        gui.IgnoreGuiInset = true
        gui.ResetOnSpawn = false
        gui.Parent = parent
    end

    local root = Instance.new("Frame")
    root.Name = "Viewport"
    root.AnchorPoint = Vector2.new(0.5, 0.5)
    root.Position = UDim2.fromScale(0.5, 0.44)
    root.Size = UDim2.fromScale(0.96, 0.72)
    root.BackgroundColor3 = Color3.fromRGB(8, 12, 24)
    root.BorderSizePixel = 0
    root.Parent = gui

    local grid = Instance.new("UIGridLayout")
    grid.CellSize = UDim2.fromOffset(scale, scale)
    grid.CellPadding = UDim2.fromOffset(0, 0)
    grid.SortOrder = Enum.SortOrder.LayoutOrder
    grid.Parent = root

    local pixels = table.create(width * height)
    for i = 1, width * height do
        local p = Instance.new("Frame")
        p.Name = "P" .. i
        p.BorderSizePixel = 0
        p.BackgroundColor3 = Color3.new(0, 0, 0)
        p.LayoutOrder = i
        p.Parent = root
        pixels[i] = p
    end

    return setmetatable({Gui=gui, Root=root, Pixels=pixels, Width=width, Height=height}, Video)
end

function Video:SetPixel(x, y, color)
    if x < 0 or y < 0 or x >= self.Width or y >= self.Height then return end
    self.Pixels[y * self.Width + x + 1].BackgroundColor3 = color
end

function Video:Clear(color)
    for _, pixel in ipairs(self.Pixels) do pixel.BackgroundColor3 = color end
end

-- Applies a flat framebuffer returned by Renderer.Render. Only changed pixels
-- are assigned, avoiding redundant property writes on every emulated frame.
function Video:SetFrame(frame)
    assert(type(frame) == "table" and #frame == self.Width * self.Height,
        "framebuffer dimensions do not match Video")
    for i = 1, #frame do
        local color = frame[i]
        local pixel = self.Pixels[i]
        if color and pixel.BackgroundColor3 ~= color then
            pixel.BackgroundColor3 = color
        end
    end
end

return Video
