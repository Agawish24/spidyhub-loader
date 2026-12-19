-- SpidyHub public loader
local ok, result = pcall(function()
    local source = game:HttpGet("https://raw.githubusercontent.com/Agawish24/spidyhub-loader/main/releases/666f769c2224bc6e575eb3749b02ff1364f55620bac3012f55366b7dff035132/SpidyHub.lua")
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
