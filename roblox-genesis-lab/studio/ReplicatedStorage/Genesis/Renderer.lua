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


local function drawSprites(vdp, frame, width, height, priority)
    local base=bit32.band(vdp.Registers[5] or 0,0x7F)*0x200
    local sprites={}
    local link=0
    for _=1,80 do
        local y=readWord(vdp.VRAM,base+link*8)
        local sizeLink=readWord(vdp.VRAM,base+link*8+2)
        local attr=readWord(vdp.VRAM,base+link*8+4)
        local x=readWord(vdp.VRAM,base+link*8+6)
        local nextLink=bit32.band(sizeLink,0x7F)
        if x~=0 then
            local w=bit32.band(bit32.rshift(sizeLink,10),3)+1
            local h=bit32.band(bit32.rshift(sizeLink,8),3)+1
            local sx=bit32.band(x,0x1FF)-128
            local sy=bit32.band(y,0x3FF)-128
            if (bit32.band(attr,0x8000)~=0)==priority then
                table.insert(sprites,{x=sx,y=sy,w=w,h=h,attr=attr})
            end
        end
        if nextLink==0 then break end
        link=nextLink
    end
    -- Later entries are drawn first so lower-numbered linked sprites win overlaps.
    for si=#sprites,1,-1 do
        local s=sprites[si]
        local palette=bit32.band(bit32.rshift(s.attr,13),3)
        local vflip=bit32.band(s.attr,0x1000)~=0
        local hflip=bit32.band(s.attr,0x0800)~=0
        local pattern=bit32.band(s.attr,0x07FF)
        for py=0,s.h*8-1 do
            for px=0,s.w*8-1 do
                local sx=hflip and (s.w*8-1-px) or px
                local sy=vflip and (s.h*8-1-py) or py
                local tile=pattern+math.floor(sy/8)*s.w+math.floor(sx/8)
                local tx,ty=s.x+px,s.y+py
                if tx>=0 and ty>=0 and tx<width and ty<height then
                    local packed=vdp.VRAM[tile*32+(sy%8)*4+math.floor((sx%8)/2)+1] or 0
                    local pixel=(sx%2==0) and bit32.rshift(packed,4) or bit32.band(packed,15)
                    if pixel~=0 then frame[ty*width+tx+1]=colorFromCRAM(vdp,palette,pixel) end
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
    drawSprites(vdp, frame, width, height, false)
    drawPlane(vdp, frame, width, height, bBase, planeWidth, planeHeight, true)
    drawPlane(vdp, frame, width, height, aBase, planeWidth, planeHeight, true)
    drawSprites(vdp, frame, width, height, true)
    return frame
end

return Renderer
