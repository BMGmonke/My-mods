-- Loads a locally converted cartridge stored as numbered ModuleScripts.
-- Each child ModuleScript must return a Lua string containing a binary chunk.
-- Keep ROM chunks in ReplicatedStorage; this loader never uploads or transmits them.
local Cartridge = {}

local function chunkName(index)
    return string.format("ROM_%04d", index)
end

function Cartridge.Load(bus, chunkFolder, byteLength, chunkSize)
    assert(bus and type(bus.MountCartridge) == "function", "Genesis bus required")
    assert(chunkFolder and type(chunkFolder.FindFirstChild) == "function", "ROM chunk folder required")
    assert(type(byteLength) == "number" and byteLength > 0, "invalid ROM byte length")
    chunkSize = chunkSize or 48000
    assert(type(chunkSize) == "number" and chunkSize > 0, "invalid chunk size")

    local chunks = {}
    local count = math.ceil(byteLength / chunkSize)
    for i = 1, count do
        local module = chunkFolder:FindFirstChild(chunkName(i))
        assert(module and module:IsA("ModuleScript"), "Missing ROM chunk " .. chunkName(i))
        local data = require(module)
        assert(type(data) == "string", chunkName(i) .. " must return a binary string")
        local expected = math.min(chunkSize, byteLength - ((i - 1) * chunkSize))
        assert(#data == expected, chunkName(i) .. " has an unexpected byte length")
        chunks[i] = data
    end

    local function readByte(address)
        if address < 0 or address >= byteLength then return 0 end
        local zeroIndex = math.floor(address)
        local chunkIndex = math.floor(zeroIndex / chunkSize) + 1
        local offset = (zeroIndex % chunkSize) + 1
        return string.byte(chunks[chunkIndex], offset) or 0
    end

    bus:MountCartridge(readByte, byteLength)
    return { Size = byteLength, ChunkCount = count, Read8 = readByte }
end

function Cartridge.LoadManifest(bus, chunkFolder)
    local manifestModule = chunkFolder:FindFirstChild("ROM_Manifest")
    assert(manifestModule and manifestModule:IsA("ModuleScript"), "Missing ROM_Manifest ModuleScript")
    local manifest = require(manifestModule)
    assert(type(manifest) == "table", "ROM_Manifest must return a table")
    return Cartridge.Load(bus, chunkFolder, manifest.ByteLength, manifest.ChunkSize)
end

return Cartridge
