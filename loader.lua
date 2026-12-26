-- SpidyHub public loader: immutable release cache; HTTPS on a cache miss.
local cachePath = "SpidyHub/dist/536712081536a387cc242768cd9bbd98550f406e0be8bb8757c44acdd40511f9.lua"
local expectedBytes = 5033860
local panel, caption
local stage = "Checking release cache"
local function progress(value)
    stage = value
    if caption then caption.Text = "SPIDY HUB · " .. stage end
end
pcall(function()
    local player = game:GetService("Players").LocalPlayer
    local parent = player and player:FindFirstChildOfClass("PlayerGui")
    if not parent then return end
    panel = Instance.new("ScreenGui")
    panel.Name = "SpidyDownload"; panel.ResetOnSpawn = false; panel.IgnoreGuiInset = true; panel.DisplayOrder = 10050
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1,0,1,0); frame.BackgroundColor3 = Color3.fromRGB(7,11,15); frame.BorderSizePixel = 0; frame.Parent = panel
    local title = Instance.new("TextLabel")
    title.BackgroundTransparency = 1; title.Size = UDim2.new(1,-32,0,90); title.Position = UDim2.new(0,16,.5,-70)
    title.Text = "in spiderman we trust ♾️"; title.TextColor3 = Color3.fromRGB(230,244,248)
    title.Font = Enum.Font.GothamBold; title.TextSize = 24; title.TextWrapped = true; title.Parent = frame
    caption = title:Clone(); caption.TextSize = 14; caption.Position = UDim2.new(0,16,.5,20); caption.Parent = frame
    panel.Parent = parent
    progress(stage)
end)
local function yieldFrame()
    if task and task.wait then task.wait() end
end
yieldFrame()
local ok, result = pcall(function()
    local run, source
    if type(readfile) == "function" then
        local readOK, cached = pcall(readfile, cachePath)
        if readOK and type(cached) == "string" and #cached == expectedBytes then
            progress("Compiling cached release")
            yieldFrame()
            local compileOK, compiled = pcall(loadstring, cached, "@SpidyHub")
            if compileOK and type(compiled) == "function" then run = compiled; source = cached end
        end
    end
    if not run then
        progress("Downloading release · please wait")
        yieldFrame()
        local fetched, body = pcall(function() return game:HttpGet("https://cdn.jsdelivr.net/gh/Agawish24/spidyhub-loader@ff018641a2e0e29a4d9df29c616b979580933739/releases/536712081536a387cc242768cd9bbd98550f406e0be8bb8757c44acdd40511f9/SpidyHub.lua") end)
        if fetched and type(body) == "string" and #body == expectedBytes then
            source = body
        else
            progress("Downloading release · GitHub fallback")
            yieldFrame()
            source = game:HttpGet("https://raw.githubusercontent.com/Agawish24/spidyhub-loader/ff018641a2e0e29a4d9df29c616b979580933739/releases/536712081536a387cc242768cd9bbd98550f406e0be8bb8757c44acdd40511f9/SpidyHub.lua")
        end
        assert(type(source) == "string" and #source == expectedBytes)
        progress("Compiling release")
        yieldFrame()
        run = assert(loadstring(source, "@SpidyHub"))
        if type(writefile) == "function" and type(makefolder) == "function" then
            pcall(function()
                pcall(makefolder, "SpidyHub")
                pcall(makefolder, "SpidyHub/dist")
                writefile(cachePath, source)
            end)
        end
    end
    -- Continuation/reconnect must read this release even on an exact cache hit.
    if type(writefile) == "function" and type(source) == "string" then
        pcall(writefile, "SpidyHub/dist/SpidyHub.lua", source)
    end
    progress("Initializing release")
    yieldFrame()
    return run()
end)
if not ok then
    progress("Could not start · reload to retry (S005)")
    if panel and task and task.delay then task.delay(10, function() pcall(function() panel:Destroy() end) end) end
    error("SpidyHub could not start. Reload once the game is ready (S005).", 0)
end
if panel then pcall(function() panel:Destroy() end) end
return result
