-- Genesis 24-bit bus: cartridge ROM, work RAM, and initial VDP port mapping.
local Bus={}
Bus.__index=Bus
function Bus.new()
    return setmetatable({Cartridge=nil,CartridgeSize=0,RAM=table.create(65536,0),VDP=nil},Bus)
end
function Bus:AttachVDP(vdp) self.VDP=vdp end
function Bus:MountCartridge(byteReader,size)
    assert(type(byteReader)=="function","byteReader must be a function")
    assert(type(size)=="number" and size>0,"invalid cartridge size")
    self.Cartridge,self.CartridgeSize=byteReader,size
end
function Bus:Read8(address)
    address=bit32.band(address,0xFFFFFF)
    if address<0x400000 and self.Cartridge and self.CartridgeSize>0 then
        return bit32.band(self.Cartridge(address%self.CartridgeSize) or 0,255)
    end
    if address>=0xFF0000 then return self.RAM[address-0xFF0000+1] or 0 end
    return 0
end
function Bus:Write8(address,value)
    address=bit32.band(address,0xFFFFFF)
    if address>=0xFF0000 then self.RAM[address-0xFF0000+1]=bit32.band(value,255) end
end
function Bus:Read16(address)
    address=bit32.band(address,0xFFFFFF)
    if self.VDP and address>=0xC00000 and address<=0xC0001E then
        local port=bit32.band(address,0x1C)
        if port==0 then return self.VDP:ReadData()
        elseif port==4 then return self.VDP:ReadStatus()
        elseif port==8 then if self.VDP.ReadHVCounter then return self.VDP:ReadHVCounter() end; return 0 end
        return 0
    end
    return self:Read8(address)*256+self:Read8(address+1)
end
function Bus:Read32(address)
    return self:Read16(address)*65536+self:Read16(address+2)
end
function Bus:Write16(address,value)
    address=bit32.band(address,0xFFFFFF)
    value=bit32.band(value,0xFFFF)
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
