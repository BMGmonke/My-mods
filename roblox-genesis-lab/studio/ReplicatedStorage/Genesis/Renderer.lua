-- Genesis VDP renderer for 4bpp tile planes and linked sprites.
-- Includes full-screen plane scrolling and CRAM palettes; window/line/cell modes remain absent.
local Renderer = {}

local function readWord(bytes, address)
    local i = bit32.band(address, 0xFFFF) + 1
    local j = bit32.band(address + 1, 0xFFFF) + 1
    return (bytes[i] or 0) * 256 + (bytes[j] or 0)
end

local function planeDimensions(vdp)
    local mode = bit32.band(vdp.Registers[17] or 0, 3)
    local sizes = {32, 64, 32, 128}
    local w = sizes[mode + 1]
    mode = bit32.band(bit32.rshift(vdp.Registers[17] or 0, 4), 3)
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

local function signed(value,bits)
    local limit=2^(bits-1)
    local modulus=2^bits
    value=bit32.band(value,modulus-1)
    return value>=limit and value-modulus or value
end

local function drawPlane(vdp, frame, width, height, base, planeWidth, planeHeight, priority, hscroll, vscroll)
    local worldWidth,worldHeight=planeWidth*8,planeHeight*8
    local tileCache={}
    for y=0,height-1 do
        local hValue=type(hscroll)=="table" and hscroll[y+1] or hscroll
        for x=0,width-1 do
            local vValue=type(vscroll)=="table" and vscroll[math.floor(x/16)+1] or vscroll
            local worldY=(y+vValue)%worldHeight
            local mapY=math.floor(worldY/8)
            local py=worldY%8
            local worldX=(x+hValue)%worldWidth
            local mapX=math.floor(worldX/8)
            local px=worldX%8
            local entryAddress=base+((mapY*planeWidth+mapX)*2)
            local entry=readWord(vdp.VRAM,entryAddress)
            if (bit32.band(entry,0x8000)~=0)==priority then
                local palette=bit32.band(bit32.rshift(entry,13),3)
                local vflip=bit32.band(entry,0x1000)~=0
                local hflip=bit32.band(entry,0x0800)~=0
                local tile=bit32.band(entry,0x07FF)
                local sx=hflip and (7-px) or px
                local sy=vflip and (7-py) or py
                local packed=vdp.VRAM[tile*32+sy*4+math.floor(sx/2)+1] or 0
                local pixel=(sx%2==0) and bit32.rshift(packed,4) or bit32.band(packed,15)
                if pixel~=0 then
                    frame[y*width+x+1]=colorFromCRAM(vdp,palette,pixel)
                end
            end
        end
    end
end

local function drawSprites(vdp, frame, width, height, priority)
    local base=bit32.band(vdp.Registers[6] or 0,0x7F)*0x200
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
    local bg = bit32.band(vdp.Registers[8] or 0, 0x3F)
    local bgColor = colorFromCRAM(vdp, 0, bg, true)
    for i = 1, width * height do frame[i] = bgColor or Color3.new(0, 0, 0) end

    local planeWidth, planeHeight = planeDimensions(vdp)
    local aBase = bit32.band(vdp.Registers[3] or 0, 0x38) * 0x400
    local bBase = bit32.band(vdp.Registers[5] or 0x07, 0x07) * 0x2000
    local hBase=bit32.band(vdp.Registers[14] or 0,0x3F)*0x400
    local scrollMode=bit32.band(vdp.Registers[12] or 0,3)
    local hA,hB={},{}
    for y=0,height-1 do
        local row=scrollMode==0 and 0 or scrollMode==1 and math.floor(y/8) or y
        hA[y+1]=signed(readWord(vdp.VRAM,hBase+row*4),11)
        hB[y+1]=signed(readWord(vdp.VRAM,hBase+row*4+2),11)
    end
    local vA,vB={},{}
    local columnScroll=bit32.band(vdp.Registers[12] or 0,4)~=0
    for x=0,width-1 do
        local screenColumn=math.floor(x/16)
        local sourceColumn=columnScroll and screenColumn or 0
        vA[screenColumn+1]=signed(readWord(vdp.VSRAM,sourceColumn*4),10)
        vB[screenColumn+1]=signed(readWord(vdp.VSRAM,sourceColumn*4+2),10)
    end
    drawPlane(vdp, frame, width, height, bBase, planeWidth, planeHeight, false, hB, vB)
    drawPlane(vdp, frame, width, height, aBase, planeWidth, planeHeight, false, hA, vA)
    drawSprites(vdp, frame, width, height, false)
    drawPlane(vdp, frame, width, height, bBase, planeWidth, planeHeight, true, hB, vB)
    drawPlane(vdp, frame, width, height, aBase, planeWidth, planeHeight, true, hA, vA)
    drawSprites(vdp, frame, width, height, true)
    return frame
end

return Renderer
