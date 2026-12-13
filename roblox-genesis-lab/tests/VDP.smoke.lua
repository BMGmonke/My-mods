-- Run this Script in Studio after placing VDP.lua as ReplicatedStorage.Genesis.VDP.
local VDP=require(game:GetService("ReplicatedStorage"):WaitForChild("Genesis"):WaitForChild("VDP"))
local vdp=VDP.new()

vdp:WriteRegister(0x8F02) -- auto increment = 2
vdp:WriteControl(0x4000)
vdp:WriteControl(0x0000) -- VRAM write, address 0
vdp:WriteData(0x1234)
assert(vdp.VRAM[1]==0x12 and vdp.VRAM[2]==0x34,"VRAM write failed")
assert(vdp.Address==2,"VRAM auto-increment failed")

vdp:WriteControl(0xC000)
vdp:WriteControl(0x0000) -- CRAM write, address 0
vdp:WriteData(0x0EEE)
assert(vdp.CRAM[1]==0x0E and vdp.CRAM[2]==0xEE,"CRAM write failed")

vdp:WriteControl(0x4000)
vdp:WriteControl(0x0010) -- VSRAM write, address 0
vdp:WriteData(0x5678)
assert(vdp.VSRAM[1]==0x56 and vdp.VSRAM[2]==0x78,"VSRAM write failed")

vdp:WriteRegister(0x8110) -- enable DMA
vdp:WriteRegister(0x9301) -- DMA length low = 1 word
vdp:WriteRegister(0x9400)
vdp:WriteRegister(0x9580) -- source word address 0x80 -> byte address 0x100
vdp:WriteRegister(0x9600)
vdp:WriteRegister(0x9700)
vdp:SetDMAReader(function(address)
    assert(address==0x100,"DMA source address mismatch")
    return 0xABCD
end)
vdp:WriteControl(0x4000)
vdp:WriteControl(0x0080) -- VRAM write + DMA command
vdp:WriteData(0)
assert(vdp.VRAM[1]==0xAB and vdp.VRAM[2]==0xCD,"68K-to-VRAM DMA failed")

vdp:WriteRegister(0x8120) -- enable V interrupt
vdp:SetVBlank(false)
vdp:SetVBlank(true)
assert(vdp:InterruptLevel()==6,"VBlank interrupt request missing")
local status=vdp:ReadStatus()
assert(bit32.band(status,0x0008)~=0,"VBlank status bit missing")
assert(bit32.band(status,0x0080)~=0,"VBlank pending status bit missing")
assert(vdp:InterruptLevel()==0,"status read did not acknowledge V interrupt")
print("VDP smoke tests passed")
