-- Local Genesis emulator runner. Place ROM_Manifest and ROM_0001... in ReplicatedStorage.GenesisROM.
-- This wires the current partial CPU/VDP core into the GUI and mobile pad.
local Players=game:GetService("Players")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local RunService=game:GetService("RunService")
local player=Players.LocalPlayer

local function statusGui(message,isError)
    local playerGui=player:WaitForChild("PlayerGui")
    local gui=playerGui:FindFirstChild("GenesisDisplay")
    if not gui then
        gui=Instance.new("ScreenGui")
        gui.Name="GenesisDisplay"
        gui.IgnoreGuiInset=true
        gui.ResetOnSpawn=false
        gui.Parent=playerGui
    end
    local label=gui:FindFirstChild("Status")
    if not label then
        label=Instance.new("TextLabel")
        label.Name="Status"
        label.AnchorPoint=Vector2.new(0.5,0)
        label.Position=UDim2.fromScale(0.5,0.02)
        label.Size=UDim2.fromScale(0.94,0.07)
        label.BackgroundColor3=Color3.fromRGB(15,18,28)
        label.BackgroundTransparency=0.15
        label.TextColor3=isError and Color3.fromRGB(255,120,120) or Color3.new(1,1,1)
        label.TextScaled=true
        label.TextWrapped=true
        label.Parent=gui
    end
    label.Text=message
    label.Visible=true
end

statusGui("GENESIS EMULATOR: starting client runtime…",false)

local ok,err=pcall(function()
    local root=ReplicatedStorage:WaitForChild("Genesis",10)
    local romFolder=ReplicatedStorage:WaitForChild("GenesisROM",10)
    if not root or not romFolder then
        local package=ReplicatedStorage:FindFirstChild("SONIC1Rom")
        if package then
            root=root or package:WaitForChild("Genesis",10)
            romFolder=romFolder or package:WaitForChild("GenesisROM",10)
        end
    end
    assert(root and romFolder,"Missing Genesis / GenesisROM folders in ReplicatedStorage")
    local Bus=require(root:WaitForChild("Bus"))
    local VDP=require(root:WaitForChild("VDP"))
    local Cartridge=require(root:WaitForChild("Cartridge"))
    local CPU=require(root:WaitForChild("M68K"))
    local Machine=require(root:WaitForChild("Machine"))
    local Renderer=require(root:WaitForChild("Renderer"))
    local Video=require(root:WaitForChild("Video"))
    local video=Video.new(player:WaitForChild("PlayerGui"),160,112,2)

    local bus=Bus.new()
    local vdp=VDP.new()
    bus:AttachVDP(vdp)
    vdp:SetDMAReader(function(address) return bus:Read16(address) end)
    bus:SetInputReader(function() return _G.GenesisInput or {} end)
    local cart=Cartridge.LoadManifest(bus,romFolder)

    local cpu=CPU.new(bus)
    local machine=Machine.new(cpu)
    machine:PowerOn()
    statusGui(string.format("GENESIS CORE STARTED | ROM %d bytes | %d chunks",cart.Size,cart.ChunkCount),false)

    local elapsed=0
    local stopReported=false
    while true do
        local dt=RunService.Heartbeat:Wait()
        elapsed+=dt
        -- Approximate a frame as ten CPU slices; VBlank is active for one slice.
        for slice=1,10 do
            vdp:SetVBlank(slice==1)
            if machine.Running then machine:RunInstructions(400) end
        end
        vdp:SetVBlank(false)
        if elapsed>=1/20 then
            elapsed=0
            video:SetFrame(Renderer.Render(vdp,160,112))
        end
        if cpu.Stopped and not stopReported then
            stopReported=true
            statusGui("CPU is waiting for an enabled hardware interrupt.",false)
        elseif not cpu.Stopped then
            stopReported=false
        end
    end
end)

if not ok then
    warn("[Genesis] "..tostring(err))
    statusGui("GENESIS ERROR: "..tostring(err),true)
end
