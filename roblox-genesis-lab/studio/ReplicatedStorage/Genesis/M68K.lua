-- Motorola 68000 interpreter: initial instruction subset for homebrew tests.
-- Not cycle-accurate and not yet compatible with commercial Genesis games.
local CPU = {}
CPU.__index = CPU
local function sx8(v) return v >= 128 and v - 256 or v end
local function sx16(v) return v >= 32768 and v - 65536 or v end
function CPU.new(bus)
    local self=setmetatable({Bus=bus,D=table.create(8,0),A=table.create(8,0),USP=0,PC=0,SR=0x2700,Stopped=false,Cycles=0,Instructions=0},CPU)
    self:Reset()
    return self
end
function CPU:Read16(a) return self.Bus:Read16(bit32.band(a,0xFFFFFF)) end
function CPU:Read32(a) return self.Bus:Read32(bit32.band(a,0xFFFFFF)) end
function CPU:Write32(a,v) return self.Bus:Write32(bit32.band(a,0xFFFFFF),v) end
function CPU:Fetch16() local v=self:Read16(self.PC); self.PC=bit32.band(self.PC+2,0xFFFFFF); return v end
function CPU:Fetch32() return self:Fetch16()*65536+self:Fetch16() end
function CPU:Reset()
    for i=1,8 do self.D[i]=0; self.A[i]=0 end
    self.SR=0x2700; self.A[8]=self:Read32(0); self.PC=self:Read32(4)
    self.Stopped=false; self.Cycles=0; self.Instructions=0
end
function CPU:SetNZ(v,bits)
    local m=bits==8 and 255 or bits==16 and 65535 or 0xFFFFFFFF
    local sign=bits==8 and 128 or bits==16 and 32768 or 0x80000000
    v=bit32.band(v,m); self.SR=bit32.band(self.SR,bit32.bnot(0x0C))
    if v==0 then self.SR=bit32.bor(self.SR,4) end
    if bit32.band(v,sign)~=0 then self.SR=bit32.bor(self.SR,8) end
end
local function maskFor(bits) return bits==8 and 0xFF or bits==16 and 0xFFFF or 0xFFFFFFFF end
function CPU:Read8(a) return self.Bus:Read8(bit32.band(a,0xFFFFFF)) end
function CPU:Write8(a,v) return self.Bus:Write8(bit32.band(a,0xFFFFFF),bit32.band(v,0xFF)) end
function CPU:Write16(a,v) return self.Bus:Write16(bit32.band(a,0xFFFFFF),bit32.band(v,0xFFFF)) end
local function signExtend(v,bits)
    if bits==8 then return v>=128 and v-256 or v end
    if bits==16 then return v>=32768 and v-65536 or v end
    return v
end
function CPU:DecodeEA(mode,reg,bits,allowImmediate)
    local step=bits==8 and 1 or bits/8
    if mode==0 then return {kind="D",reg=reg+1,bits=bits}
    elseif mode==1 then return {kind="A",reg=reg+1,bits=bits}
    elseif mode==2 then return {kind="M",addr=self.A[reg+1],bits=bits}
    elseif mode==3 then
        local a=self.A[reg+1]; self.A[reg+1]=bit32.band(a+((reg==7 and bits==8) and 2 or step),0xFFFFFFFF)
        return {kind="M",addr=a,bits=bits}
    elseif mode==4 then
        local n=(reg==7 and bits==8) and 2 or step
        self.A[reg+1]=bit32.band(self.A[reg+1]-n,0xFFFFFFFF)
        return {kind="M",addr=self.A[reg+1],bits=bits}
    elseif mode==5 then
        local d=signExtend(self:Fetch16(),16)
        return {kind="M",addr=bit32.band(self.A[reg+1]+d,0xFFFFFFFF),bits=bits}
    elseif mode==6 then
        local ext=self:Fetch16()
        local xr=bit32.band(bit32.rshift(ext,12),7)+1
        local isA=bit32.band(ext,0x8000)~=0
        local long=bit32.band(ext,0x0800)~=0
        local idx=isA and self.A[xr] or self.D[xr]
        if not long then idx=signExtend(bit32.band(idx,0xFFFF),16) end
        local d=signExtend(bit32.band(ext,0xFF),8)
        return {kind="M",addr=bit32.band(self.A[reg+1]+idx+d,0xFFFFFFFF),bits=bits}
    elseif mode==7 then
        if reg==0 then return {kind="M",addr=bit32.band(signExtend(self:Fetch16(),16),0xFFFFFFFF),bits=bits}
        elseif reg==1 then return {kind="M",addr=self:Fetch32(),bits=bits}
        elseif reg==2 then
            local base=self.PC; local d=signExtend(self:Fetch16(),16)
            return {kind="M",addr=bit32.band(base+d,0xFFFFFFFF),bits=bits}
        elseif reg==3 then
            local base=self.PC; local ext=self:Fetch16()
            local xr=bit32.band(bit32.rshift(ext,12),7)+1
            local idx=bit32.band(ext,0x8000)~=0 and self.A[xr] or self.D[xr]
            if bit32.band(ext,0x0800)==0 then idx=signExtend(bit32.band(idx,0xFFFF),16) end
            return {kind="M",addr=bit32.band(base+idx+signExtend(bit32.band(ext,255),8),0xFFFFFFFF),bits=bits}
        elseif reg==4 and allowImmediate then
            local v
            if bits==32 then v=self:Fetch32() else v=self:Fetch16() end
            if bits==8 then v=bit32.band(v,255) end
            return {kind="I",value=v,bits=bits}
        end
    end
    error("Unsupported 68000 effective address mode "..mode..":"..reg)
end
function CPU:ReadEA(e)
    local m=maskFor(e.bits)
    if e.kind=="D" then return bit32.band(self.D[e.reg],m)
    elseif e.kind=="A" then return bit32.band(self.A[e.reg],m)
    elseif e.kind=="I" then return e.value
    elseif e.bits==8 then return self:Read8(e.addr)
    elseif e.bits==16 then return self:Read16(e.addr)
    else return self:Read32(e.addr) end
end
function CPU:WriteEA(e,v)
    local m=maskFor(e.bits); v=bit32.band(v,m)
    if e.kind=="D" then
        self.D[e.reg]=bit32.bor(bit32.band(self.D[e.reg],bit32.bnot(m)),v)
    elseif e.kind=="A" then
        self.A[e.reg]=e.bits==16 and bit32.band(signExtend(v,16),0xFFFFFFFF) or v
    elseif e.kind=="M" then
        if e.bits==8 then self:Write8(e.addr,v)
        elseif e.bits==16 then self:Write16(e.addr,v)
        else self:Write32(e.addr,v) end
    else error("Cannot write immediate effective address") end
end
local function updateLogicFlags(self,value,bits)
    local m=maskFor(bits); local sign=bits==8 and 0x80 or bits==16 and 0x8000 or 0x80000000
    local v=bit32.band(value,m)
    self.SR=bit32.band(self.SR,bit32.bnot(0x0F))
    if v==0 then self.SR=bit32.bor(self.SR,4) end
    if bit32.band(v,sign)~=0 then self.SR=bit32.bor(self.SR,8) end
end
local function updateArithmeticFlags(self,a,b,result,bits,subtract,affectX)
    local m=maskFor(bits); local sign=bits==8 and 0x80 or bits==16 and 0x8000 or 0x80000000
    local aa,bb,rr=bit32.band(a,m),bit32.band(b,m),bit32.band(result,m)
    local carry,overflow
    if subtract then
        carry=bb>aa
        overflow=bit32.band(bit32.bxor(aa,bb),bit32.bxor(aa,rr),sign)~=0
    else
        carry=(a+b)>m
        overflow=bit32.band(bit32.bnot(bit32.bxor(aa,bb)),bit32.bxor(aa,rr),sign)~=0
    end
    local clearMask=0x0F+(affectX and 0x10 or 0)
    self.SR=bit32.band(self.SR,bit32.bnot(clearMask))
    if rr==0 then self.SR=bit32.bor(self.SR,4) end
    if bit32.band(rr,sign)~=0 then self.SR=bit32.bor(self.SR,8) end
    if overflow then self.SR=bit32.bor(self.SR,2) end
    if carry then self.SR=bit32.bor(self.SR,1); if affectX then self.SR=bit32.bor(self.SR,0x10) end end
end
function CPU:CheckInterrupt()
    local level=self.Bus.GetInterruptLevel and self.Bus:GetInterruptLevel() or 0
    local mask=bit32.band(bit32.rshift(self.SR,8),7)
    if level<=mask then return 0 end
    local oldSR=self.SR
    self.A[8]=bit32.band(self.A[8]-6,0xFFFFFFFF)
    self:Write16(self.A[8],oldSR)
    self:Write32(self.A[8]+2,self.PC)
    self.SR=bit32.bor(bit32.band(self.SR,0xF8FF),0x2000,bit32.lshift(level,8))
    self.PC=bit32.band(self:Read32((24+level)*4),0xFFFFFF)
    self.Stopped=false
    return 44
end

function CPU:Step()
    local interruptCycles=self:CheckInterrupt()
    if interruptCycles>0 then
        self.Cycles=self.Cycles+interruptCycles
        self.Instructions=self.Instructions+1
        return interruptCycles
    end
    if self.Stopped then return 0 end
    local at=self.PC
    local op=self:Fetch16()
    local top=bit32.rshift(op,12)
    local cycles=4

    if top==0 and bit32.band(op,0xF138)==0x0108 then
        local opmode=bit32.band(bit32.rshift(op,6),3)
        local bits=(opmode==0 or opmode==2) and 16 or 32
        local reg=bit32.band(bit32.rshift(op,9),7)+1
        local address=bit32.band(self.A[bit32.band(op,7)+1]+sx16(self:Fetch16()),0xFFFFFFFF)
        if opmode<2 then
            local value=0
            if bits==16 then value=self:Read8(address)*256+self:Read8(address+2)
            else
                value=self:Read8(address)*16777216+self:Read8(address+2)*65536+self:Read8(address+4)*256+self:Read8(address+6)
            end
            self.D[reg]=bit32.bor(bit32.band(self.D[reg],bits==16 and 0xFFFF0000 or 0),value)
        else
            local value=self.D[reg]
            if bits==16 then
                self:Write8(address,bit32.band(bit32.rshift(value,8),255))
                self:Write8(address+2,bit32.band(value,255))
            else
                self:Write8(address,bit32.band(bit32.rshift(value,24),255))
                self:Write8(address+2,bit32.band(bit32.rshift(value,16),255))
                self:Write8(address+4,bit32.band(bit32.rshift(value,8),255))
                self:Write8(address+6,bit32.band(value,255))
            end
        end
        cycles=bits==32 and 24 or 16

    elseif top==0 and (bit32.band(op,0xF100)==0x0100 or bit32.band(op,0xFF00)==0x0800) and bit32.band(bit32.rshift(op,3),7)~=1 then
        local dynamic=bit32.band(op,0x0100)~=0
        local bitNumber
        if dynamic then bitNumber=bit32.band(self.D[bit32.band(bit32.rshift(op,9),7)+1],0xFFFFFFFF)
        else bitNumber=self:Fetch16() end
        local mode,reg=bit32.band(bit32.rshift(op,3),7),bit32.band(op,7)
        local bits=mode==0 and 32 or 8
        local ea=self:DecodeEA(mode,reg,bits,false)
        local old=self:ReadEA(ea)
        local index=bitNumber%(bits)
        local mask=bit32.lshift(1,index)
        local set=bit32.band(old,mask)~=0
        self.SR=bit32.band(self.SR,bit32.bnot(4))
        if not set then self.SR=bit32.bor(self.SR,4) end
        local operation=bit32.band(bit32.rshift(op,6),3)
        local value=old
        if operation==1 then value=bit32.bxor(old,mask)
        elseif operation==2 then value=bit32.band(old,bit32.bnot(mask))
        elseif operation==3 then value=bit32.bor(old,mask) end
        if operation~=0 then self:WriteEA(ea,value) end
        cycles=8

    elseif top==0 and bit32.band(op,0x0F00)<=0x0C00 and bit32.band(op,0x003F)~=0x003C and bit32.band(op,0x003F)~=0x007C then
        local operation=bit32.band(bit32.rshift(op,8),0x0F)
        local sizeCode=bit32.band(bit32.rshift(op,6),3)
        if sizeCode>2 then error(string.format("Illegal immediate size at %06X",at)) end
        local bits=sizeCode==0 and 8 or sizeCode==1 and 16 or 32
        local immediate
        if bits==32 then immediate=self:Fetch32() else immediate=self:Fetch16() end
        if bits==8 then immediate=bit32.band(immediate,0xFF) end
        local mode,reg=bit32.band(bit32.rshift(op,3),7),bit32.band(op,7)
        local ea=self:DecodeEA(mode,reg,bits,false)
        local old=self:ReadEA(ea)
        local result
        if operation==0 then result=bit32.bor(old,immediate); updateLogicFlags(self,result,bits)
        elseif operation==2 then result=bit32.band(old,immediate); updateLogicFlags(self,result,bits)
        elseif operation==4 then result=old-immediate; updateArithmeticFlags(self,old,immediate,result,bits,true,true)
        elseif operation==6 then result=old+immediate; updateArithmeticFlags(self,old,immediate,result,bits,false,true)
        elseif operation==10 then result=bit32.bxor(old,immediate); updateLogicFlags(self,result,bits)
        elseif operation==12 then result=old-immediate; updateArithmeticFlags(self,old,immediate,result,bits,true,false)
        else error(string.format("Unsupported immediate opcode %04X at %06X",op,at)) end
        if operation~=12 then self:WriteEA(ea,result) end
        cycles=bits==32 and 16 or 8

    elseif top==1 or top==2 or top==3 then
        local bits=top==1 and 8 or top==3 and 16 or 32
        local src=self:DecodeEA(bit32.band(bit32.rshift(op,3),7),bit32.band(op,7),bits,true)
        local value=self:ReadEA(src)
        local dstMode=bit32.band(bit32.rshift(op,6),7)
        local dstReg=bit32.band(bit32.rshift(op,9),7)
        if dstMode==1 and bits~=8 then
            self.A[dstReg+1]=bits==16 and bit32.band(signExtend(value,16),0xFFFFFFFF) or value
        else
            local dst=self:DecodeEA(dstMode,dstReg,bits,false)
            self:WriteEA(dst,value)
            updateLogicFlags(self,value,bits)
        end
        cycles=bits==32 and 12 or 8

    elseif op==0x003C or op==0x007C or op==0x023C or op==0x027C or op==0x0A3C or op==0x0A7C then
        local immediate=self:Fetch16()
        local kind=bit32.band(op,0x0F00)
        local mask=bit32.band(op,0x0040)~=0 and 0xFFFF or 0x001F
        immediate=bit32.band(immediate,mask)
        if kind==0x0000 then self.SR=bit32.bor(self.SR,immediate)
        elseif kind==0x0200 then self.SR=bit32.band(self.SR,immediate)
        else self.SR=bit32.bxor(self.SR,immediate) end
        cycles=20

    elseif top==4 and bit32.band(op,0xFFC0)==0x40C0 then
        local ea=self:DecodeEA(bit32.band(bit32.rshift(op,3),7),bit32.band(op,7),16,false)
        self:WriteEA(ea,self.SR)
        cycles=8

    elseif top==4 and bit32.band(op,0xFFC0)==0x44C0 then
        local ea=self:DecodeEA(bit32.band(bit32.rshift(op,3),7),bit32.band(op,7),16,true)
        self.SR=bit32.bor(bit32.band(self.SR,0xFF00),bit32.band(self:ReadEA(ea),0x00FF))
        cycles=8

    elseif top==4 and bit32.band(op,0xFFC0)==0x46C0 then
        local ea=self:DecodeEA(bit32.band(bit32.rshift(op,3),7),bit32.band(op,7),16,true)
        self.SR=self:ReadEA(ea)
        cycles=12

    elseif top==4 and bit32.band(op,0xFFC0)==0x4800 then
        local ea=self:DecodeEA(bit32.band(bit32.rshift(op,3),7),bit32.band(op,7),8,false)
        local old=self:ReadEA(ea)
        local extend=bit32.band(self.SR,0x10)~=0 and 1 or 0
        local low=(old%16)+extend
        local result=0-old-extend
        if low>0 then result=result-6 end
        local carry=(old+extend)>0
        if carry then result=result-0x60 end
        result=bit32.band(result,0xFF)
        local oldZero=bit32.band(self.SR,4)~=0
        updateLogicFlags(self,result,8)
        self.SR=bit32.band(self.SR,bit32.bnot(0x11))
        if carry then self.SR=bit32.bor(self.SR,0x11) end
        if oldZero and result==0 then self.SR=bit32.bor(self.SR,4) end
        self:WriteEA(ea,result)
        cycles=8

    elseif top==4 and bit32.band(op,0xFFC0)==0x4AC0 then
        local ea=self:DecodeEA(bit32.band(bit32.rshift(op,3),7),bit32.band(op,7),8,false)
        local value=self:ReadEA(ea)
        updateLogicFlags(self,value,8)
        self:WriteEA(ea,bit32.bor(value,0x80))
        cycles=10

    elseif top==4 and bit32.band(op,0xFFF0)==0x4E60 then
        local r=bit32.band(op,7)+1
        if bit32.band(op,8)==0 then self.USP=self.A[r] else self.A[r]=self.USP end
        cycles=4

    elseif top==4 and bit32.band(op,0xFB80)==0x4880 and bit32.band(bit32.rshift(op,3),7)>=2 then
        local load=bit32.band(op,0x0400)~=0
        local bits=bit32.band(op,0x0040)~=0 and 32 or 16
        local bytes=bits/8
        local mask=self:Fetch16()
        local mode,reg=bit32.band(bit32.rshift(op,3),7),bit32.band(op,7)
        local address
        if not load and mode==4 then
            address=self.A[reg+1]
            for bit=0,15 do
                if bit32.band(mask,bit32.lshift(1,bit))~=0 then
                    local ri=15-bit
                    address=bit32.band(address-bytes,0xFFFFFFFF)
                    local value=ri<8 and self.D[ri+1] or self.A[ri-7]
                    if bits==16 then self:Write16(address,value) else self:Write32(address,value) end
                end
            end
            self.A[reg+1]=address
        else
            if mode==3 and load then
                address=self.A[reg+1]
            else
                local ea=self:DecodeEA(mode,reg,32,false)
                assert(ea.kind=="M","MOVEM requires memory effective address")
                address=ea.addr
            end
            for ri=0,15 do
                if bit32.band(mask,bit32.lshift(1,ri))~=0 then
                    if load then
                        local value
                        if bits==16 then value=signExtend(self:Read16(address),16) else value=self:Read32(address) end
                        if ri<8 then self.D[ri+1]=bit32.band(value,0xFFFFFFFF)
                        else self.A[ri-7]=bit32.band(value,0xFFFFFFFF) end
                    else
                        local value=ri<8 and self.D[ri+1] or self.A[ri-7]
                        if bits==16 then self:Write16(address,value) else self:Write32(address,value) end
                    end
                    address=address+bytes
                end
            end
            if mode==3 and load then self.A[reg+1]=address end
        end
        cycles=12

    elseif top==4 and bit32.band(op,0xFFF8)==0x4840 then
        local r=bit32.band(op,7)+1
        local value=self.D[r]
        self.D[r]=bit32.bor(bit32.lshift(bit32.band(value,0xFFFF),16),bit32.rshift(value,16))
        updateLogicFlags(self,self.D[r],32)
        cycles=4

    elseif top==4 and bit32.band(op,0xFFF8)==0x4880 then
        local r=bit32.band(op,7)+1
        local value=signExtend(bit32.band(self.D[r],0xFF),8)
        self.D[r]=bit32.bor(bit32.band(self.D[r],0xFFFF0000),bit32.band(value,0xFFFF))
        updateLogicFlags(self,value,16)
        cycles=4

    elseif top==4 and bit32.band(op,0xFFF8)==0x48C0 then
        local r=bit32.band(op,7)+1
        self.D[r]=bit32.band(signExtend(bit32.band(self.D[r],0xFFFF),16),0xFFFFFFFF)
        updateLogicFlags(self,self.D[r],32)
        cycles=4

    elseif top==4 and bit32.band(op,0xFFC0)==0x4840 then
        local ea=self:DecodeEA(bit32.band(bit32.rshift(op,3),7),bit32.band(op,7),32,false)
        assert(ea.kind=="M","PEA requires memory effective address")
        self.A[8]=bit32.band(self.A[8]-4,0xFFFFFFFF)
        self:Write32(self.A[8],ea.addr)
        cycles=12

    elseif top==4 and bit32.band(op,0xF1C0)==0x41C0 then
        local reg=bit32.band(bit32.rshift(op,9),7)+1
        local mode=bit32.band(bit32.rshift(op,3),7)
        local eaReg=bit32.band(op,7)
        local ea=self:DecodeEA(mode,eaReg,32,false)
        assert(ea.kind=="M","LEA requires memory effective address")
        self.A[reg]=ea.addr
        cycles=8

    elseif top==4 and (bit32.band(op,0xFF00)==0x4200 or bit32.band(op,0xFF00)==0x4400 or bit32.band(op,0xFF00)==0x4600 or bit32.band(op,0xFF00)==0x4A00) then
        local sizeCode=bit32.band(bit32.rshift(op,6),3)
        if sizeCode>2 then error(string.format("Illegal unary size at %06X",at)) end
        local bits=sizeCode==0 and 8 or sizeCode==1 and 16 or 32
        local ea=self:DecodeEA(bit32.band(bit32.rshift(op,3),7),bit32.band(op,7),bits,false)
        local old=self:ReadEA(ea)
        local kind=bit32.band(op,0xFF00)
        local value
        if kind==0x4200 then value=0; updateLogicFlags(self,value,bits)
        elseif kind==0x4400 then value=-old; updateArithmeticFlags(self,0,old,value,bits,true,true)
        elseif kind==0x4600 then value=bit32.bnot(old); updateLogicFlags(self,value,bits)
        else value=old; updateLogicFlags(self,value,bits) end
        if kind~=0x4A00 then self:WriteEA(ea,value) end
        cycles=bits==32 and 12 or 8

    elseif (top==8 or top==12) and (bit32.band(op,0xF1F0)==0x8100 or bit32.band(op,0xF1F0)==0xC100) then
        local add=top==12
        local destReg=bit32.band(bit32.rshift(op,9),7)+1
        local sourceReg=bit32.band(op,7)+1
        local memory=bit32.band(op,8)~=0
        local source,dest
        if memory then
            self.A[sourceReg]=bit32.band(self.A[sourceReg]-((sourceReg==8) and 2 or 1),0xFFFFFFFF)
            local sourceAddress=self.A[sourceReg]
            self.A[destReg]=bit32.band(self.A[destReg]-((destReg==8) and 2 or 1),0xFFFFFFFF)
            local destAddress=self.A[destReg]
            source=self:Read8(sourceAddress); dest=self:Read8(destAddress)
        else
            source=bit32.band(self.D[sourceReg],0xFF)
            dest=bit32.band(self.D[destReg],0xFF)
        end
        local extend=bit32.band(self.SR,0x10)~=0 and 1 or 0
        local raw
        local carry
        if add then
            raw=dest+source+extend
            if (dest%16)+(source%16)+extend>9 then raw+=6 end
            carry=raw>0x99
            if carry then raw+=0x60 end
        else
            raw=dest-source-extend
            if (dest%16)<((source%16)+extend) then raw-=6 end
            carry=dest<(source+extend)
            if carry then raw-=0x60 end
        end
        local result=bit32.band(raw,0xFF)
        local oldZero=bit32.band(self.SR,4)~=0
        self.SR=bit32.band(self.SR,bit32.bnot(0x1F))
        if bit32.band(result,0x80)~=0 then self.SR=bit32.bor(self.SR,8) end
        if result==0 and oldZero then self.SR=bit32.bor(self.SR,4) end
        if carry then self.SR=bit32.bor(self.SR,0x11) end
        if memory then self:Write8(self.A[destReg],result)
        else self.D[destReg]=bit32.bor(bit32.band(self.D[destReg],0xFFFFFF00),result) end
        cycles=memory and 18 or 6

    elseif top==12 and (bit32.band(op,0xF1F8)==0xC140 or bit32.band(op,0xF1F8)==0xC148 or bit32.band(op,0xF1F8)==0xC188) then
        local left=bit32.band(bit32.rshift(op,9),7)+1
        local right=bit32.band(op,7)+1
        local pattern=bit32.band(op,0xF1F8)
        if pattern==0xC140 then self.D[left],self.D[right]=self.D[right],self.D[left]
        elseif pattern==0xC148 then self.A[left],self.A[right]=self.A[right],self.A[left]
        else self.D[left],self.A[right]=self.A[right],self.D[left] end
        cycles=6

    elseif top==11 and bit32.band(bit32.rshift(op,6),7)>=4 and bit32.band(bit32.rshift(op,6),7)<=6 and bit32.band(bit32.rshift(op,3),7)==1 then
        local opmode=bit32.band(bit32.rshift(op,6),7)
        local bits=opmode==4 and 8 or opmode==5 and 16 or 32
        local sourceReg=bit32.band(op,7)+1
        local destReg=bit32.band(bit32.rshift(op,9),7)+1
        local sourceAddress=self.A[sourceReg]
        local source
        if bits==8 then source=self:Read8(sourceAddress) elseif bits==16 then source=self:Read16(sourceAddress) else source=self:Read32(sourceAddress) end
        local step=bits==8 and 1 or bits/8
        self.A[sourceReg]=bit32.band(sourceAddress+((sourceReg==8 and bits==8) and 2 or step),0xFFFFFFFF)
        local destAddress=self.A[destReg]
        local dest
        if bits==8 then dest=self:Read8(destAddress) elseif bits==16 then dest=self:Read16(destAddress) else dest=self:Read32(destAddress) end
        self.A[destReg]=bit32.band(destAddress+((destReg==8 and bits==8) and 2 or step),0xFFFFFFFF)
        updateArithmeticFlags(self,dest,source,dest-source,bits,true,false)
        cycles=bits==32 and 20 or 12

    elseif (top==9 or top==13) and bit32.band(bit32.rshift(op,6),7)>=4 and bit32.band(bit32.rshift(op,6),7)<=6 and (bit32.band(bit32.rshift(op,3),7)==0 or bit32.band(bit32.rshift(op,3),7)==4) then
        local opmode=bit32.band(bit32.rshift(op,6),7)
        local bits=opmode==4 and 8 or opmode==5 and 16 or 32
        local sourceReg=bit32.band(op,7)+1
        local destReg=bit32.band(bit32.rshift(op,9),7)+1
        local source,dest
        if bit32.band(bit32.rshift(op,3),7)==4 then
            local sourceStep=(sourceReg==8 and bits==8) and 2 or bits/8
            local destStep=(destReg==8 and bits==8) and 2 or bits/8
            self.A[sourceReg]=bit32.band(self.A[sourceReg]-sourceStep,0xFFFFFFFF)
            local sourceAddress=self.A[sourceReg]
            self.A[destReg]=bit32.band(self.A[destReg]-destStep,0xFFFFFFFF)
            local destAddress=self.A[destReg]
            if bits==8 then source=self:Read8(sourceAddress); dest=self:Read8(destAddress)
            elseif bits==16 then source=self:Read16(sourceAddress); dest=self:Read16(destAddress)
            else source=self:Read32(sourceAddress); dest=self:Read32(destAddress) end
        else
            source=bit32.band(self.D[sourceReg],maskFor(bits))
            dest=bit32.band(self.D[destReg],maskFor(bits))
        end
        local extend=bit32.band(self.SR,0x10)~=0 and 1 or 0
        local subtract=top==9
        local result=subtract and (dest-source-extend) or (dest+source+extend)
        local oldZero=bit32.band(self.SR,4)~=0
        updateArithmeticFlags(self,dest,source+extend,result,bits,subtract,true)
        if oldZero and bit32.band(result,maskFor(bits))==0 then self.SR=bit32.bor(self.SR,4)
        else self.SR=bit32.band(self.SR,bit32.bnot(4)) end
        if bit32.band(bit32.rshift(op,3),7)==4 then
            if bits==8 then self:Write8(self.A[destReg],result)
            elseif bits==16 then self:Write16(self.A[destReg],result)
            else self:Write32(self.A[destReg],result) end
        else
            self.D[destReg]=bit32.bor(bit32.band(self.D[destReg],bit32.bnot(maskFor(bits))),bit32.band(result,maskFor(bits)))
        end
        cycles=bits==32 and 18 or 8

    elseif top==8 or top==9 or top==11 or top==12 or top==13 then
        local opmode=bit32.band(bit32.rshift(op,6),7)
        local eaMode,eaReg=bit32.band(bit32.rshift(op,3),7),bit32.band(op,7)
        local reg=bit32.band(bit32.rshift(op,9),7)+1
        if (top==12 and opmode==3) then
            local ea=self:DecodeEA(eaMode,eaReg,16,false)
            local source=signExtend(self:ReadEA(ea),16)
            local signed=bit32.band(op,0x0100)~=0
            local dest=bit32.band(self.D[reg],0xFFFF)
            local product=signed and (signExtend(dest,16)*source) or (dest*bit32.band(source,0xFFFF))
            self.D[reg]=bit32.band(product,0xFFFFFFFF)
            updateLogicFlags(self,self.D[reg],32)
            cycles=70
        elseif top==8 and opmode==3 then
            local ea=self:DecodeEA(eaMode,eaReg,16,false)
            local divisorRaw=self:ReadEA(ea)
            local signed=bit32.band(op,0x0100)~=0
            local dividend=signed and signExtend(self.D[reg],32) or bit32.band(self.D[reg],0xFFFFFFFF)
            local divisor=signed and signExtend(divisorRaw,16) or bit32.band(divisorRaw,0xFFFF)
            if divisor==0 then error(string.format("68000 divide by zero at %06X",at)) end
            local quotient=math.floor(math.abs(dividend/divisor))
            if (dividend<0)~=(divisor<0) then quotient=-quotient end
            local remainder=dividend-quotient*divisor
            if (signed and (quotient < -32768 or quotient > 32767)) or (not signed and (quotient < 0 or quotient > 65535)) then
                self.SR=bit32.bor(self.SR,2)
            else
                self.SR=bit32.band(self.SR,bit32.bnot(0x0F))
                local q=bit32.band(quotient,0xFFFF)
                local rem=bit32.band(remainder,0xFFFF)
                self.D[reg]=bit32.bor(bit32.lshift(rem,16),q)
                updateLogicFlags(self,q,16)
            end
            cycles=140
        elseif (top==9 or top==13) and (opmode==3 or opmode==7) then
            local bits=opmode==3 and 16 or 32
            local ea=self:DecodeEA(eaMode,eaReg,bits,false)
            local value=self:ReadEA(ea)
            if bits==16 then value=signExtend(value,16) end
            local old=self.A[reg]
            local result=top==9 and old-value or old+value
            self.A[reg]=bit32.band(result,0xFFFFFFFF)
            cycles=bits==32 and 8 or 8
        elseif top==11 and (opmode==3 or opmode==7) then
            local bits=opmode==3 and 16 or 32
            local ea=self:DecodeEA(eaMode,eaReg,bits,false)
            local value=self:ReadEA(ea)
            if bits==16 then value=signExtend(value,16) end
            local result=self.A[reg]-value
            updateArithmeticFlags(self,self.A[reg],value,result,32,true,false)
            cycles=8
        elseif opmode<=2 then
            local bits=opmode==0 and 8 or opmode==1 and 16 or 32
            local ea=self:DecodeEA(eaMode,eaReg,bits,false)
            local src=self:ReadEA(ea)
            local dst=bit32.band(self.D[reg],maskFor(bits))
            local result
            if top==8 then result=bit32.bor(dst,src); updateLogicFlags(self,result,bits)
            elseif top==12 then result=bit32.band(dst,src); updateLogicFlags(self,result,bits)
            elseif top==11 then result=dst-src; updateArithmeticFlags(self,dst,src,result,bits,true,false)
            elseif top==9 then result=dst-src; updateArithmeticFlags(self,dst,src,result,bits,true,true)
            else result=dst+src; updateArithmeticFlags(self,dst,src,result,bits,false,true) end
            if top~=11 then
                self.D[reg]=bit32.bor(bit32.band(self.D[reg],bit32.bnot(maskFor(bits))),bit32.band(result,maskFor(bits)))
            end
            cycles=bits==32 and 12 or 8
        elseif opmode>=4 and opmode<=6 then
            local bits=(opmode-4)==0 and 8 or (opmode-4)==1 and 16 or 32
            local ea=self:DecodeEA(eaMode,eaReg,bits,false)
            local src=bit32.band(self.D[reg],maskFor(bits))
            local dst=self:ReadEA(ea)
            local result
            if top==8 then result=bit32.bor(dst,src); updateLogicFlags(self,result,bits)
            elseif top==12 then result=bit32.band(dst,src); updateLogicFlags(self,result,bits)
            elseif top==11 then result=bit32.bxor(dst,src); updateLogicFlags(self,result,bits)
            elseif top==9 then result=dst-src; updateArithmeticFlags(self,dst,src,result,bits,true,true)
            else result=dst+src; updateArithmeticFlags(self,dst,src,result,bits,false,true) end
            self:WriteEA(ea,result)
            cycles=bits==32 and 12 or 8
        else
            error(string.format("Unsupported ALU opmode %04X at %06X",op,at))
        end

    elseif top==14 then
        local sizeCode=bit32.band(bit32.rshift(op,6),3)
        if sizeCode==3 then
            local ea=self:DecodeEA(bit32.band(bit32.rshift(op,3),7),bit32.band(op,7),16,false)
            local value=self:ReadEA(ea)
            local left=bit32.band(op,0x0100)~=0
            local kind=bit32.band(bit32.rshift(op,9),3)
            local carry
            if left then
                carry=bit32.band(value,0x8000)~=0
                value=bit32.band(bit32.lshift(value,1),0xFFFF)
                if kind==0 then value=bit32.bor(value,bit32.band(self.SR,0x10)~=0 and 1 or 0) end
            else
                carry=bit32.band(value,1)~=0
                if kind==0 then value=bit32.bor(bit32.rshift(value,1),bit32.band(value,0x8000))
                else value=bit32.rshift(value,1) end
                if kind==2 and bit32.band(self.SR,0x10)~=0 then value=bit32.bor(value,0x8000) end
            end
            self:WriteEA(ea,value)
            updateLogicFlags(self,value,16)
            self.SR=bit32.band(self.SR,bit32.bnot(3))
            if carry then self.SR=bit32.bor(self.SR,1) end
            cycles=12
        else
            local bits=sizeCode==0 and 8 or sizeCode==1 and 16 or 32
            local mask=maskFor(bits)
            local sign=bits==8 and 0x80 or bits==16 and 0x8000 or 0x80000000
            local reg=bit32.band(op,7)+1
            local count
            if bit32.band(op,0x0020)~=0 then count=bit32.band(self.D[bit32.band(bit32.rshift(op,9),7)+1],63)
            else count=bit32.band(bit32.rshift(op,9),7); if count==0 then count=8 end end
            local left=bit32.band(op,0x0100)~=0
            local kind=bit32.band(bit32.rshift(op,3),3)
            local value=bit32.band(self.D[reg],mask)
            local x=bit32.band(self.SR,0x10)~=0
            local carry=false
            local overflow=false
            for _=1,count do
                local oldSign=bit32.band(value,sign)~=0
                if left then
                    carry=oldSign
                    value=bit32.band(bit32.lshift(value,1),mask)
                    if kind==0 or kind==1 then
                        if kind==0 and oldSign~=(bit32.band(value,sign)~=0) then overflow=true end
                    elseif kind==2 then
                        if x then value=bit32.bor(value,1) end
                    elseif carry then value=bit32.bor(value,1) end
                else
                    carry=bit32.band(value,1)~=0
                    if kind==0 then
                        value=bit32.rshift(value,1)
                        if oldSign then value=bit32.bor(value,sign) end
                    elseif kind==1 then value=bit32.rshift(value,1)
                    elseif kind==2 then
                        value=bit32.rshift(value,1)
                        if x then value=bit32.bor(value,sign) end
                    else
                        value=bit32.rshift(value,1)
                        if carry then value=bit32.bor(value,sign) end
                    end
                end
                if kind==0 or kind==1 then x=carry
                elseif kind==2 then x=carry end
            end
            self.D[reg]=bit32.bor(bit32.band(self.D[reg],bit32.bnot(mask)),value)
            updateLogicFlags(self,value,bits)
            self.SR=bit32.band(self.SR,bit32.bnot(3))
            if carry then self.SR=bit32.bor(self.SR,1) end
            if overflow then self.SR=bit32.bor(self.SR,2) end
            if kind~=3 then
                self.SR=bit32.band(self.SR,bit32.bnot(0x10))
                if x then self.SR=bit32.bor(self.SR,0x10) end
            end
            cycles=6+count*2
        end

    elseif top==5 then
        local sz=bit32.band(bit32.rshift(op,6),3)
        local mode,reg=bit32.band(bit32.rshift(op,3),7),bit32.band(op,7)
        local condition=bit32.band(bit32.rshift(op,8),15)
        local c=bit32.band(self.SR,1)~=0; local z=bit32.band(self.SR,4)~=0
        local n=bit32.band(self.SR,8)~=0; local v=bit32.band(self.SR,2)~=0
        local pass=condition==0 or (condition==2 and not c and not z) or (condition==3 and (c or z)) or (condition==4 and not c) or (condition==5 and c) or (condition==6 and not z) or (condition==7 and z) or (condition==8 and not v) or (condition==9 and v) or (condition==10 and not n) or (condition==11 and n) or (condition==12 and n==v) or (condition==13 and n~=v) or (condition==14 and not z and n==v) or (condition==15 and (z or n~=v))
        if sz==3 then
            if mode==1 then
                local displacement=sx16(self:Fetch16())
                local r=reg+1
                if not pass then
                    local count=bit32.band(self.D[r]-1,0xFFFF)
                    self.D[r]=bit32.bor(bit32.band(self.D[r],0xFFFF0000),count)
                    if count~=0xFFFF then self.PC=bit32.band(self.PC+displacement,0xFFFFFF) end
                end
                cycles=12
            else
                local ea=self:DecodeEA(mode,reg,8,false)
                self:WriteEA(ea,pass and 0xFF or 0)
                cycles=8
            end
        else
            local q=bit32.band(bit32.rshift(op,9),7); if q==0 then q=8 end
            local bits=sz==0 and 8 or sz==1 and 16 or 32
            local sub=bit32.band(op,0x0100)~=0
            local ea=self:DecodeEA(mode,reg,bits,false)
            if ea.kind=="A" then
                assert(bits~=8,"ADDQ/SUBQ byte size is illegal for address registers")
                self.A[ea.reg]=bit32.band(self.A[ea.reg]+(sub and -q or q),0xFFFFFFFF)
            else
                local old=self:ReadEA(ea)
                local value=sub and old-q or old+q
                updateArithmeticFlags(self,old,q,value,bits,sub,true)
                self:WriteEA(ea,value)
            end
            cycles=bits==32 and 8 or 4
        end

    elseif op==0x4E70 then
        cycles=132
    elseif op==0x4E74 then
        local displacement=sx16(self:Fetch16())
        self.PC=self:Read32(self.A[8])
        self.A[8]=bit32.band(self.A[8]+4+displacement,0xFFFFFFFF)
        cycles=20
    elseif op==0x4E75 then self.PC=self:Read32(self.A[8]); self.A[8]=self.A[8]+4; cycles=16
    elseif op==0x4E77 then
        self.SR=bit32.bor(bit32.band(self.SR,0xFF00),bit32.band(self:Read16(self.A[8]),0x00FF))
        self.PC=self:Read32(self.A[8]+2)
        self.A[8]=bit32.band(self.A[8]+6,0xFFFFFFFF)
        cycles=20
    elseif bit32.band(op,0xFFF0)==0x4E40 then
        local vector=32+bit32.band(op,15)
        local oldSR=self.SR
        self.A[8]=bit32.band(self.A[8]-6,0xFFFFFFFF)
        self:Write16(self.A[8],oldSR)
        self:Write32(self.A[8]+2,self.PC)
        self.SR=bit32.bor(self.SR,0x2000)
        self.PC=bit32.band(self:Read32(vector*4),0xFFFFFF)
        cycles=34
    elseif op==0x4E71 then
    elseif op==0x4E72 then self.SR=self:Fetch16(); self.Stopped=true
    elseif op==0x4E75 then self.PC=self:Read32(self.A[8]); self.A[8]=self.A[8]+4; cycles=16
    elseif op==0x4E73 then self.SR=self:Read16(self.A[8]); self.PC=self:Read32(self.A[8]+2); self.A[8]=self.A[8]+6; cycles=20
    elseif top==7 then
        local r=bit32.band(bit32.rshift(op,9),7)+1
        self.D[r]=sx8(bit32.band(op,255)); updateLogicFlags(self,self.D[r],32)
    elseif top==6 then
        local cond=bit32.band(bit32.rshift(op,8),15); local d=bit32.band(op,255)
        d=d==0 and sx16(self:Fetch16()) or sx8(d)
        local c=bit32.band(self.SR,1)~=0; local z=bit32.band(self.SR,4)~=0
        local n=bit32.band(self.SR,8)~=0; local v=bit32.band(self.SR,2)~=0
        local take=cond==0 or cond==1 or (cond==2 and not c and not z) or (cond==3 and (c or z)) or (cond==4 and not c) or (cond==5 and c) or (cond==6 and not z) or (cond==7 and z) or (cond==8 and not v) or (cond==9 and v) or (cond==10 and not n) or (cond==11 and n) or (cond==12 and n==v) or (cond==13 and n~=v) or (cond==14 and not z and n==v) or (cond==15 and (z or n~=v))
        if take then
            if cond==1 then self.A[8]=self.A[8]-4; self:Write32(self.A[8],self.PC) end
            self.PC=bit32.band(self.PC+d,0xFFFFFF); cycles=cond==1 and 18 or 10
        else cycles=8 end
    elseif top==4 and bit32.band(op,0xFFC0)==0x4E80 then
        local ea=self:DecodeEA(bit32.band(bit32.rshift(op,3),7),bit32.band(op,7),32,false)
        assert(ea.kind=="M","JSR requires control effective address")
        self.A[8]=bit32.band(self.A[8]-4,0xFFFFFFFF)
        self:Write32(self.A[8],self.PC)
        self.PC=bit32.band(ea.addr,0xFFFFFF)
        cycles=16
    elseif top==4 and bit32.band(op,0xFFC0)==0x4EC0 then
        local ea=self:DecodeEA(bit32.band(bit32.rshift(op,3),7),bit32.band(op,7),32,false)
        assert(ea.kind=="M","JMP requires control effective address")
        self.PC=bit32.band(ea.addr,0xFFFFFF)
        cycles=8
    elseif top==4 and bit32.band(op,0xFFF8)==0x4E50 then
        local r=bit32.band(op,7)+1; local d=sx16(self:Fetch16()); self.A[8]=self.A[8]-4; self:Write32(self.A[8],self.A[r]); self.A[r]=self.A[8]; self.A[8]=self.A[8]+d; cycles=16
    elseif top==4 and bit32.band(op,0xFFF8)==0x4E58 then
        local r=bit32.band(op,7)+1; self.A[8]=self.A[r]; self.A[r]=self:Read32(self.A[8]); self.A[8]=self.A[8]+4; cycles=12
    else
        error(string.format("Unsupported 68000 opcode %04X at %06X",op,at))
    end
    self.Cycles=self.Cycles+cycles
    self.Instructions=self.Instructions+1
    return cycles
end
function CPU:Run(limit)
    local n=0; limit=limit or 1000
    while n<limit do
        local cycles=self:Step()
        if self.Stopped and cycles==0 then break end
        n=n+1
    end
    return n
end
return CPU
