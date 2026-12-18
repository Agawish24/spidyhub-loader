-- SpidyHub public loader
local ok, result = pcall(function()
    local source = game:HttpGet("https://raw.githubusercontent.com/Agawish24/spidyhub-loader/main/releases/d63a3f3873b9bf1b3bd2be5de73c878ba4fde5fc1401cad8e08758890378e4b1/SpidyHub.lua")
    assert(type(source) == "string" and #source > 0)
    local run = assert(loadstring(source, "@SpidyHub"))
    if type(writefile) == "function" and type(makefolder) == "function" then
        pcall(function()
            pcall(makefolder, "SpidyHub")
            pcall(makefolder, "SpidyHub/dist")
            writefile("SpidyHub/dist/SpidyHub.lua", source)
        end)
    end
    return run()
end)
if not ok then error("SpidyHub could not start. Reload once the game is ready (S005).", 0)end
return result
