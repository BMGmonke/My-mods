-- Genesis 24-bit bus: cartridge, mirrored work RAM, VDP ports, and pad 1.
local Bus={}
Bus.__index=Bus
function Bus.new()
    return setmetatable({Cartridge=nil,CartridgeSize=0,RAM=table.create(65536,0),Z80RAM=table.create(8192,0),Z80BusRequested=false,Z80ResetReleased=false,VDP=nil,InputReader=nil,Pad1TH=true,Pad1Control=0},Bus)
end
function Bus:AttachVDP(vdp) self.VDP=vdp end
function Bus:GetInterruptLevel() return self.VDP and self.VDP:InterruptLevel() or 0 end
function Bus:SetInputReader(reader) self.InputReader=reader end
function Bus:MountCartridge(byteReader,size)
    assert(type(byteReader)=="function","byteReader must be a function")
    assert(type(size)=="number" and size>0,"invalid cartridge size")
    self.Cartridge,self.CartridgeSize=byteReader,size
end
function Bus:ReadPad1()
    local input=self.InputReader and self.InputReader() or {}
    local value=0xC0
    local function released(key) return not (input[key]==true) end
    if released("Up") then value=bit32.bor(value,0x01) end
    if released("Down") then value=bit32.bor(value,0x02) end
    if released("Left") then value=bit32.bor(value,0x04) end
    if released("Right") then value=bit32.bor(value,0x08) end
    if self.Pad1TH then
        if released("B") then value=bit32.bor(value,0x10) end
        if released("C") then value=bit32.bor(value,0x20) end
    else
        if released("A") then value=bit32.bor(value,0x10) end
        if released("Start") then value=bit32.bor(value,0x20) end
    end
    return value
end
function Bus:Read8(address)
    address=bit32.band(address,0xFFFFFF)
    if address<0x400000 and self.Cartridge and self.CartridgeSize>0 then
        return bit32.band(self.Cartridge(address%self.CartridgeSize) or 0,255)
    end
    if address==0xA11100 then return self.Z80BusRequested and 1 or 0 end
    if address==0xA11101 then return 0 end
    if address==0xA11200 then return self.Z80ResetReleased and 1 or 0 end
    if address==0xA11201 then return 0 end
    if address>=0xA00000 and address<=0xA01FFF then
        if self.Z80BusRequested then return self.Z80RAM[address-0xA00000+1] or 0 end
        return 0xFF
    end
    if address>=0xA04000 and address<=0xA04003 then return 0 end
    if address>=0xA10000 and address<=0xA1001F then
        if address==0xA10001 then return 0xA0 end
        if address==0xA10003 then return self:ReadPad1() end
        if address==0xA10009 then return self.Pad1Control end
        return 0
    end
    if address>=0xE00000 then return self.RAM[bit32.band(address,0xFFFF)+1] or 0 end
    return 0
end
function Bus:Write8(address,value)
    address=bit32.band(address,0xFFFFFF); value=bit32.band(value,255)
    if address==0xA11100 then self.Z80BusRequested=bit32.band(value,1)~=0; return end
    if address==0xA11200 then self.Z80ResetReleased=bit32.band(value,1)~=0; return end
    if address>=0xA00000 and address<=0xA01FFF then
        if self.Z80BusRequested then self.Z80RAM[address-0xA00000+1]=value end
        return
    end
    if address>=0xA04000 and address<=0xA04003 then return end
    if address==0xA10003 then self.Pad1TH=bit32.band(value,0x40)~=0; return end
    if address==0xA10009 then self.Pad1Control=value; return end
    if address>=0xE00000 then self.RAM[bit32.band(address,0xFFFF)+1]=value end
end
function Bus:Read16(address)
    address=bit32.band(address,0xFFFFFF)
    if address==0xA11100 then return self.Z80BusRequested and 0x0100 or 0 end
    if address==0xA11200 then return self.Z80ResetReleased and 0x0100 or 0 end
    if self.VDP and address>=0xC00000 and address<=0xC0001E then
        local port=bit32.band(address,0x1C)
        if port==0 then return self.VDP:ReadData()
        elseif port==4 then return self.VDP:ReadStatus()
        elseif port==8 then
            if self.VDP.ReadHVCounter then return self.VDP:ReadHVCounter() end
            return 0
        end
        return 0
    end
    return self:Read8(address)*256+self:Read8(address+1)
end
function Bus:Read32(address)
    return self:Read16(address)*65536+self:Read16(address+2)
end
function Bus:Write16(address,value)
    address=bit32.band(address,0xFFFFFF); value=bit32.band(value,0xFFFF)
    if address==0xA11100 then self.Z80BusRequested=bit32.band(value,0x0100)~=0; return end
    if address==0xA11200 then self.Z80ResetReleased=bit32.band(value,0x0100)~=0; return end
    if self.VDP and address>=0xC00000 and address<=0xC0001E then
        local port=bit32.band(address,0x1C)
        if port==0 then self.VDP:WriteData(value)
        elseif port==4 then self.VDP:WriteControl(value) end
        return
    end
    self:Write8(address,bit32.rshift(value,8))
    self:Write8(address+1,bit32.band(value,255))
end
function Bus:Write32(address,value)
    self:Write16(address,bit32.band(bit32.rshift(value,16),65535))
    self:Write16(address+2,bit32.band(value,65535))
end
return Bus
