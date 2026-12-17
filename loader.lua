-- SpidyHub public loader
local ok, result = pcall(function()
    local source = game:HttpGet("https://raw.githubusercontent.com/Agawish24/spidyhub-loader/main/releases/459fd13840b051a36eb4a737f38ff0e46aa79c0ae6c2c3d95d35eb87a6c1718f/SpidyHub.lua")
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
