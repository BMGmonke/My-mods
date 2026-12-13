-- Run this Script in Studio after placing M68K.lua as ReplicatedStorage.Genesis.M68K.
-- Minimal deterministic smoke test for reset vectors, MOVEQ, ADDQ, MOVE.L immediate, SUBQ.
local CPU=require(game:GetService("ReplicatedStorage"):WaitForChild("Genesis"):WaitForChild("M68K"))
local mem={}
local function put8(a,v) mem[a]=bit32.band(v,255) end
local function put16(a,v) put8(a,bit32.rshift(v,8)); put8(a+1,v) end
local function put32(a,v) put16(a,bit32.rshift(v,16)); put16(a+2,v) end
local bus={}
function bus:Read8(a) return mem[a] or 0 end
function bus:Write8(a,v) put8(a,v) end
function bus:Read16(a) return self:Read8(a)*256+self:Read8(a+1) end
function bus:Write16(a,v) put16(a,v) end
function bus:Read32(a) return self:Read16(a)*65536+self:Read16(a+2) end
function bus:Write32(a,v) put32(a,v) end
bus.irq=0
function bus:GetInterruptLevel()
    local level=self.irq
    self.irq=0
    return level
end

put32(0,0x00FF0000)
put32(4,0x00000100)
local pc=0x100
put16(pc,0x7005); pc+=2                 -- MOVEQ #5,D0
put16(pc,0x5280); pc+=2                 -- ADDQ.L #1,D0
put16(pc,0x223C); pc+=2                 -- MOVE.L #imm,D1
put32(pc,0x12345678); pc+=4
put16(pc,0x5380); pc+=2                 -- SUBQ.L #1,D0

local cpu=CPU.new(bus)
cpu:Step()
assert(cpu.D[1]==5,"MOVEQ failed")
cpu:Step()
assert(cpu.D[1]==6,"ADDQ.L failed")
cpu:Step()
assert(cpu.D[2]==0x12345678,"MOVE.L immediate failed")
cpu:Step()
assert(cpu.D[1]==5,"SUBQ.L failed")
assert(cpu.PC==pc,"program counter mismatch")

put16(pc,0x46FC); put16(pc+2,0x2000) -- MOVE #$2000,SR
cpu:Step()
assert(cpu.SR==0x2000,"MOVE to SR failed")
put16(pc+4,0x4E72); put16(pc+6,0x2000) -- STOP #$2000
cpu:Step()
assert(cpu.Stopped,"STOP did not stop the CPU")
put32(0x78,0x00000200) -- level-6 autovector
put16(0x200,0x4E73) -- RTE
bus.irq=6
cpu:Run(2)
assert(not cpu.Stopped,"level-6 interrupt did not wake STOP")
assert(cpu.PC==pc+8,"RTE did not restore the interrupted PC")
assert(cpu.SR==0x2000,"RTE did not restore SR")
print("M68K smoke tests passed")
