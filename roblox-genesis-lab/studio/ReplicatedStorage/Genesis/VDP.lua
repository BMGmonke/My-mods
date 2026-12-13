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
        VInterruptPending = false,
    }, VDP)
    return self
end

function VDP:SetDMAReader(reader)
    self.DMAReader = reader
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

local function writeDestination(self, code, address, value)
    local hi,lo=bit32.rshift(value,8),bit32.band(value,0xFF)
    if code==1 then
        self.VRAM[bit32.band(address,0xFFFF)+1]=hi
        self.VRAM[bit32.band(address+1,0xFFFF)+1]=lo
    elseif code==3 then
        local i=bit32.band(address,0x7E)+1
        self.CRAM[i],self.CRAM[i+1]=hi,lo
    elseif code==5 then
        local i=bit32.band(address,0x4E)+1
        self.VSRAM[i],self.VSRAM[i+1]=hi,lo
    end
end

function VDP:Run68KDMA()
    if not self.DMAReader or bit32.band(self.Registers[2] or 0,0x10)==0 then return false end
    local reg23=self.Registers[24] or 0
    local mode=bit32.band(bit32.rshift(reg23,6),3)
    if mode~=0 then return false end
    local length=(self.Registers[20] or 0)+bit32.lshift(self.Registers[21] or 0,8)
    if length==0 then length=65536 end
    local source=(self.Registers[22] or 0)+bit32.lshift(self.Registers[23] or 0,8)+bit32.lshift(bit32.band(reg23,0x7F),16)
    local code=bit32.band(self.Code,0x1F)
    if code~=1 and code~=3 and code~=5 then return false end
    local address=self.Address
    for _=1,length do
        local value=self.DMAReader(source*2)
        writeDestination(self,code,address,value)
        source+=1
        address=bit32.band(address+self.AutoIncrement,0xFFFF)
    end
    self.Address=address
    self.Registers[20]=0
    self.Registers[21]=0
    self.Registers[22]=bit32.band(source,0xFF)
    self.Registers[23]=bit32.band(bit32.rshift(source,8),0xFF)
    self.Registers[24]=bit32.bor(bit32.band(reg23,0xC0),bit32.band(bit32.rshift(source,16),0x7F))
    return true
end

function VDP:RunFillDMA(value)
    local reg23=self.Registers[24] or 0
    if bit32.band(self.Code,0x1F)~=1 or bit32.band(self.Registers[2] or 0,0x10)==0 or bit32.band(bit32.rshift(reg23,6),3)~=2 then return false end
    local length=(self.Registers[20] or 0)+bit32.lshift(self.Registers[21] or 0,8)
    if length==0 then length=65536 end
    local fill=bit32.band(value,0xFF)
    local address=self.Address
    for _=1,length do
        self.VRAM[bit32.band(address,0xFFFF)+1]=fill
        address=bit32.band(address+self.AutoIncrement,0xFFFF)
    end
    self.Address=address
    self.Registers[20]=0
    self.Registers[21]=0
    return true
end

function VDP:RunCopyDMA()
    local reg23=self.Registers[24] or 0
    if bit32.band(self.Code,0x1F)~=1 or bit32.band(self.Registers[2] or 0,0x10)==0 or bit32.band(bit32.rshift(reg23,6),3)~=3 then return false end
    local length=(self.Registers[20] or 0)+bit32.lshift(self.Registers[21] or 0,8)
    if length==0 then length=65536 end
    local source=(self.Registers[22] or 0)+bit32.lshift(self.Registers[23] or 0,8)
    local address=self.Address
    for _=1,length do
        local value=self.VRAM[bit32.band(source,0xFFFF)+1] or 0
        self.VRAM[bit32.band(address,0xFFFF)+1]=value
        source=bit32.band(source+1,0xFFFF)
        address=bit32.band(address+self.AutoIncrement,0xFFFF)
    end
    self.Address=address
    self.Registers[20]=0
    self.Registers[21]=0
    self.Registers[22]=bit32.band(source,0xFF)
    self.Registers[23]=bit32.band(bit32.rshift(source,8),0xFF)
    return true
end

function VDP:WriteData(value)
    value=bit32.band(value,0xFFFF)
    if bit32.band(self.Code,0x20)~=0 then
        if self:Run68KDMA() or self:RunFillDMA(value) or self:RunCopyDMA() then return end
    end
    writeDestination(self,bit32.band(self.Code,0x1F),self.Address,value)
    self.Address=bit32.band(self.Address+self.AutoIncrement,0xFFFF)
end

function VDP:SetVBlank(active)
    active=active==true
    if active and not self.VBlank and bit32.band(self.Registers[2] or 0,0x20)~=0 then
        self.VInterruptPending=true
    end
    self.VBlank=active
end

function VDP:InterruptLevel()
    return self.VInterruptPending and 6 or 0
end

function VDP:ReadStatus()
    local value=self.Status
    if self.VBlank then value=bit32.bor(value,0x0008)
    else value=bit32.band(value,bit32.bnot(0x0008)) end
    if self.VInterruptPending then value=bit32.bor(value,0x0080) end
    self.VInterruptPending=false
    return value
end

return VDP
