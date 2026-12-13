-- Genesis VDP memory and port core.
-- Implements VRAM/CRAM/VSRAM storage, register writes, address setup,
-- data-port access, and auto-increment. Rendering/DMA/interrupts are separate.
local VDP = {}
VDP.__index = VDP

local function word(hi, lo) return (hi * 256 + lo) % 65536 end

function VDP.new()
    local self = setmetatable({
        VRAM = table.create(65536, 0),
        CRAM = table.create(128, 0),
        VSRAM = table.create(80, 0),
        Registers = table.create(24, 0),
        Address = 0,
        Code = 0,
        PendingControl = nil,
        AutoIncrement = 2,
        Status = 0x3400,
        VBlank = false,
    }, VDP)
    return self
end

function VDP:WriteRegister(value)
    local index = bit32.band(bit32.rshift(value, 8), 0x1F)
    local data = bit32.band(value, 0xFF)
    if index < 24 then self.Registers[index + 1] = data end
    if index == 15 then self.AutoIncrement = data end
end

function VDP:WriteControl(value)
    value = bit32.band(value, 0xFFFF)
    if bit32.band(value, 0xC000) == 0x8000 then
        self:WriteRegister(value)
        self.PendingControl = nil
        return
    end
    if not self.PendingControl then
        self.PendingControl = value
        return
    end
    local first = self.PendingControl
    self.PendingControl = nil
    self.Address = bit32.band(bit32.bor(bit32.band(first, 0x3FFF), bit32.lshift(bit32.band(value, 3), 14)), 0xFFFF)
    self.Code = bit32.band(bit32.rshift(first, 14), 3) + bit32.band(bit32.rshift(value, 2), 0x3C)
end

function VDP:ReadData()
    local a = self.Address
    local value
    if self.Code == 0 then
        value = word(self.VRAM[a + 1] or 0, self.VRAM[bit32.band(a + 1, 0xFFFF) + 1] or 0)
    elseif self.Code == 8 or self.Code == 9 then
        local i = bit32.band(a, 0x7E) + 1
        value = word(self.CRAM[i] or 0, self.CRAM[i + 1] or 0)
    elseif self.Code == 4 or self.Code == 5 then
        local i = bit32.band(a, 0x4E) + 1
        value = word(self.VSRAM[i] or 0, self.VSRAM[i + 1] or 0)
    else
        value = 0
    end
    self.Address = bit32.band(self.Address + self.AutoIncrement, 0xFFFF)
    return value
end

function VDP:WriteData(value)
    value = bit32.band(value, 0xFFFF)
    local hi, lo = bit32.rshift(value, 8), bit32.band(value, 0xFF)
    local a = self.Address
    if self.Code == 1 then
        self.VRAM[a + 1] = hi
        self.VRAM[bit32.band(a + 1, 0xFFFF) + 1] = lo
    elseif self.Code == 3 then
        local i = bit32.band(a, 0x7E) + 1
        self.CRAM[i], self.CRAM[i + 1] = hi, lo
    elseif self.Code == 5 then
        local i = bit32.band(a, 0x4E) + 1
        self.VSRAM[i], self.VSRAM[i + 1] = hi, lo
    end
    self.Address = bit32.band(self.Address + self.AutoIncrement, 0xFFFF)
end

function VDP:SetVBlank(active)
    self.VBlank = active == true
end

function VDP:ReadStatus()
    local value = self.Status
    if self.VBlank then value = bit32.bor(value, 0x0008)
    else value = bit32.band(value, bit32.bnot(0x0008)) end
    return value
end

return VDP
