-- Genesis VDP tile-plane renderer (background planes A/B).
-- Decodes 4bpp 8x8 patterns, name-table attributes, flips, and CRAM.
-- Sprite composition, window plane, scrolling modes, and DMA are not implemented.
local Renderer = {}

local function readWord(bytes, address)
    local i = bit32.band(address, 0xFFFF) + 1
    local j = bit32.band(address + 1, 0xFFFF) + 1
    return (bytes[i] or 0) * 256 + (bytes[j] or 0)
end

local function planeDimensions(vdp)
    local mode = bit32.band(vdp.Registers[16] or 0, 3)
    local sizes = {32, 64, 128, 128}
    local w = sizes[mode + 1]
    mode = bit32.band(bit32.rshift(vdp.Registers[16] or 0, 4), 3)
    local h = sizes[mode + 1]
    return w, h
end

local function colorFromCRAM(vdp, palette, pixel, allowZero)
    if pixel == 0 and not allowZero then return nil end
    local index = palette * 16 + pixel
    local value = readWord(vdp.CRAM, index * 2)
    local r = bit32.band(bit32.rshift(value, 1), 7) * 36
    local g = bit32.band(bit32.rshift(value, 5), 7) * 36
    local b = bit32.band(bit32.rshift(value, 9), 7) * 36
    return Color3.fromRGB(r, g, b)
end

local function drawPlane(vdp, frame, width, height, base, planeWidth, planeHeight, priority)
    local tileColumns = math.ceil(width / 8)
    local tileRows = math.ceil(height / 8)
    for ty = 0, tileRows - 1 do
        for tx = 0, tileColumns - 1 do
            local mapX = tx % planeWidth
            local mapY = ty % planeHeight
            local entry = readWord(vdp.VRAM, base + ((mapY * planeWidth + mapX) * 2))
            local isHigh = bit32.band(entry, 0x8000) ~= 0
            if isHigh == priority then
                local palette = bit32.band(bit32.rshift(entry, 13), 3)
                local vflip = bit32.band(entry, 0x1000) ~= 0
                local hflip = bit32.band(entry, 0x0800) ~= 0
                local tile = bit32.band(entry, 0x07FF)
                local tileBase = tile * 32
                for py = 0, 7 do
                    for px = 0, 7 do
                        local sx = hflip and (7 - px) or px
                        local sy = vflip and (7 - py) or py
                        local packed = vdp.VRAM[tileBase + sy * 4 + math.floor(sx / 2) + 1] or 0
                        local pixel = (sx % 2 == 0) and bit32.rshift(packed, 4) or bit32.band(packed, 15)
                        if pixel ~= 0 then
                            local x, y = tx * 8 + px, ty * 8 + py
                            if x < width and y < height then
                                local color = colorFromCRAM(vdp, palette, pixel)
                                frame[y * width + x + 1] = color
                            end
                        end
                    end
                end
            end
        end
    end
end

function Renderer.Render(vdp, width, height)
    width, height = width or 320, height or 224
    local frame = table.create(width * height)
    local bg = bit32.band(vdp.Registers[7] or 0, 0x3F)
    local bgColor = colorFromCRAM(vdp, 0, bg, true)
    for i = 1, width * height do frame[i] = bgColor or Color3.new(0, 0, 0) end

    local planeWidth, planeHeight = planeDimensions(vdp)
    local aBase = bit32.band(vdp.Registers[2] or 0, 0x38) * 0x400
    local bBase = bit32.band(vdp.Registers[4] or 0x07, 0x07) * 0x2000
    drawPlane(vdp, frame, width, height, bBase, planeWidth, planeHeight, false)
    drawPlane(vdp, frame, width, height, aBase, planeWidth, planeHeight, false)
    drawPlane(vdp, frame, width, height, bBase, planeWidth, planeHeight, true)
    drawPlane(vdp, frame, width, height, aBase, planeWidth, planeHeight, true)
    return frame
end

return Renderer
