-- Luau · loader.lua · SpidyHub public distribution · Potassium
local source = game:HttpGet("https://raw.githubusercontent.com/Agawish24/spidyhub-loader/main/releases/ec8bff2ffbca50f5b7507a89b1a0a01f57f8d2385f2566bddcf7004aecce263e/SpidyHub.lua")
assert(type(source) == "string" and #source > 0, "SpidyHub download was empty")
local run, problem = loadstring(source, "@SpidyHub")
assert(run, problem)
-- Preserve the existing opt-in continuation cache when file APIs are available.
if type(writefile) == "function" and type(makefolder) == "function" then
    local ok, err = pcall(function()
        pcall(makefolder, "SpidyHub")
        pcall(makefolder, "SpidyHub/dist")
        writefile("SpidyHub/dist/SpidyHub.lua", source)
    end)
    if not ok then warn("[SpidyHub] Continuation cache unavailable: " .. tostring(err)) end
end
return run()
