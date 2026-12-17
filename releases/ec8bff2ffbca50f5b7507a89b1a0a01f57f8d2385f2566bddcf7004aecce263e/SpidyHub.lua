-- Luau · SpidyHub.lua · generated modular client bundle
local factories = {}
factories["claim/ApexRules"] = function(requireModule)
-- Apex row IDs and next-tier eligibility from the saved native Apex screen.
local apex={Rows={"ApexInferno","ApexFrozen","ApexDunes","ApexUltimate","ApexDeadly","ApexHeaven","ApexGate","ApexRush","ApexClock","ApexCourt","ApexLimit","ApexDragon"}}
function apex.Definitions(definitions)
    local result={}
    for _,id in ipairs(apex.Rows)do
        local row=definitions[id]
        if type(row)=="table"then result[id]={Name=row.Name or id,Text=id}end
    end
    return result
end
function apex.Candidates(definitions,read,enough,settings)
    local result,seen,order={},{},{}
    local known={};for _,id in ipairs(apex.Rows)do known[id]=true end
    for _,id in ipairs(settings.Order or{})do if known[id]and not seen[id]then seen[id]=true;table.insert(order,id)end end
    for _,id in ipairs(apex.Rows)do if not seen[id]then table.insert(order,id)end end
    for _,id in ipairs(order)do
        local row=definitions[id]
        if type(row)=="table"and not(settings.Disabled or{})[id]and type(row.Levels)=="table"and type(row.GFind)=="table"and type(row.GFind[1])=="string"and type(row.GFind[2])=="string"then
            local claimed=tonumber(read("Achievements",id))or 0
            if claimed==claimed and claimed>=0 and claimed%1==0 and claimed<#row.Levels then
                local nextTier=row.Levels[claimed+1]
                local goal=type(nextTier)=="table"and tonumber(nextTier.Goal)
                if goal and goal==goal and goal>=0 and goal<math.huge then
                    local current=read(row.GFind[1],row.GFind[2])
                    if enough(current,goal)then table.insert(result,{Id=id,Name=row.Name or id,Level=claimed+1,Goal=goal,Current=current})end
                end
            end
        end
    end
    return result
end
return apex

end
factories["claim/GiftRules"] = function(requireModule)
-- Pure eligibility view of Gifts.NotClaimed; no requests are made here.
local gifts={}
function gifts.Candidates(inbox,settings)
    local result={}
    for id,gift in pairs(type(inbox)=="table"and inbox or{})do
        local validId=type(id)=="string"and #id>0 and #id<=256 or type(id)=="number"and id>=0 and id<math.huge and id%1==0
        if validId and type(gift)=="table"then
            local player=gift.Type=="Gift"
            if player and settings.Players or not player and settings.Server then
                local time=tonumber(gift.Time)or 0
                if time~=time or math.abs(time)==math.huge then time=0 end
                table.insert(result,{Id=id,Name=tostring(gift.Item or id),Time=time,Player=player})
            end
        end
    end
    table.sort(result,function(a,b)
        if a.Time~=b.Time then return a.Time>b.Time end
        if tostring(a.Id)~=tostring(b.Id)then return tostring(a.Id)<tostring(b.Id)end
        return type(a.Id)<type(b.Id)
    end)
    return result
end
function gifts.Key(id)return"claim/gift/"..type(id)..":"..tostring(id)end
return gifts

end
factories["claim/Ledger"] = function(requireModule)
-- Receipt-based duplicate suppression, shared by every claim entry point.
return function(settings, clock)
    clock = clock or os.time
    local ledger = {}
    function ledger.Prune()
        for key,sent in pairs(settings.SentAt)do
            if settings.Receipts[key]==nil and clock()-sent>=settings.Cooldown then settings.SentAt[key]=nil end
        end
    end
    function ledger.Observe(key, receipt)
        assert(type(receipt) == "string", "Claim receipt must be a string")
        if settings.Receipts[key] ~= nil and settings.Receipts[key] ~= receipt then
            settings.Receipts[key], settings.Blocked[key] = nil, nil
            return true
        end
        return false
    end
    function ledger.Try(key, read, send, cooldown)
        ledger.Prune()
        local receipt, now = read(), clock()
        ledger.Observe(key, receipt)
        local sent = settings.SentAt[key]
        if settings.Receipts[key] ~= nil then
            if now - (sent or now) >= settings.Timeout then settings.Blocked[key] = true end
            return false, settings.Blocked[key] and "Blocked: unchanged claim receipt" or "Waiting for claim acknowledgement"
        end
        if sent and now - sent < (cooldown or settings.Cooldown) then return false, "Claim cooldown" end
        -- Reserve before dispatch, including failures with an ambiguous outcome.
        settings.SentAt[key], settings.Receipts[key] = now, receipt
        local ok, err = pcall(send)
        if not ok then settings.Blocked[key] = true; error(err, 2) end
        return true
    end
    function ledger.ResetBlocked()
        local count = 0
        for key in pairs(settings.Blocked) do
            settings.SentAt[key], settings.Receipts[key], settings.Blocked[key] = nil, nil, nil
            count += 1
        end
        return count
    end
    function ledger.Count()
        ledger.Prune()
        local waiting, blocked = 0, 0
        for key in pairs(settings.Receipts) do
            if clock()-(settings.SentAt[key]or clock())>=settings.Timeout then settings.Blocked[key]=true end
            if settings.Blocked[key] then blocked += 1 else waiting += 1 end
        end
        return waiting, blocked
    end
    return ledger
end

end
factories["claim/NativeRewards"] = function(requireModule)
-- Existing native claim contracts only; no purchases or crafting.
return function(env)
    local ctx,f=env.ctx,env.f
    local clock=ctx.clock or os.clock
    local gifts=ctx.requireModule("claim/GiftRules")
    local apex=ctx.requireModule("claim/ApexRules")
    function f.GiftCandidates()
        local settings=f.Setting("claim/Gifts",{Players=true,Server=true,Limit=20})
        return gifts.Candidates(f.Data("Gifts","NotClaimed"),settings)
    end
    function f.ApexDefinitions()
        local module=f.Module("Achievements")
        return type(module)=="table"and type(module.ACHIEVEMENTS)=="table"and module.ACHIEVEMENTS or{}
    end
    function f.ApexCandidates()
        local settings=f.Setting("claim/Apex",{Order={},Disabled={},Limit=20})
        return apex.Candidates(f.ApexDefinitions(),f.Data,f.Enough,settings)
    end
    function f.Gifts()
        local settings=f.Setting("claim/Gifts",{Players=true,Server=true,Limit=20})
        return f.Register("claim/Gifts",settings,function(job)
            local gift=f.GiftCandidates()[1]
            if not gift then job.State,job.Reason,job.At="Waiting","No matching gifts in the inbox",clock()+5;return end
            local id=gift.Id
            job.ClaimKey=gifts.Key(id)
            f.Request(job,"ClaimGift",{Id=id},function()return tostring(f.Data("Gifts","NotClaimed",id)~=nil)end)
        end)
    end
    function f.Apex()
        local settings=f.Setting("claim/Apex",{Order={},Disabled={},Limit=20})
        return f.Register("claim/Apex",settings,function(job)
            if next(f.ApexDefinitions())==nil then job.State,job.Reason,job.At="Blocked","Apex achievement definitions unavailable",clock()+5;return end
            local tier=f.ApexCandidates()[1]
            if not tier then job.State,job.Reason,job.At="Waiting","No selected Apex tier is ready",clock()+5;return end
            local id=tier.Id
            job.ClaimKey="claim/apex/"..id
            f.Request(job,"AchievementsAction",{Action="Claim",Id=id},function()return tostring(f.Data("Achievements",id)or 0)end)
        end)
    end
    f.ApexRows=apex
end

end
factories["claim/Rewards"] = function(requireModule)
return function(env)
    local ctx,f,app,config=env.ctx,env.f,env.app,env.config
    local function mod(id)return f.Module(id)end
    local function request(...)return f.Request(...)end
    local settings=f.Setting("claim/coordination",{Cooldown=10,Timeout=15,SentAt={},Receipts={},Blocked={}})
    f.ClaimLedger=ctx.requireModule("claim/Ledger")(settings,ctx.wallClock)
    f.QuestClaims=ctx.questClaims or{}
    local questClock=ctx.clock or ctx.wallClock or os.clock
    local questAttempts,nextQuestAt={},0
    local function questReceipt(q)
        return f.Snapshot(type(q)=="table"and{Name=q.Name,Completed=q.Completed==true,Claimed=q.Claimed==true}or nil)
    end
    function f.ObserveQuest(category,id,q)
        local claim=f.QuestClaims[category.."/"..tostring(id)]
        if claim then
            if q==nil or q.Claimed==true then claim.Confirmed=true
            elseif q.Completed~=true or q.Name~=claim.Name then f.QuestClaims[category.."/"..tostring(id)]=nil end
        end
        local key="quest/"..category.."/"..tostring(id)
        local changed=f.ClaimLedger.Observe(key,questReceipt(q))
        if changed or type(q)=="table"and q.Completed~=true then questAttempts[key]=nil end
        return changed
    end
    function f.QuestClaimed(category,name)
        local data=f.Data("Quests",category)
        if type(data)~="table"then return false end
        -- Native base Daily/Weekly quests are mandatory (CantDelete), ungated,
        -- and removed from the outstanding board when claimed. They can be
        -- reconciled after reload from native completion plus row absence.
        local definitions=mod("QuestsInfo")or{}
        local definition=definitions[category]and definitions[category][name]
        local present=false
        for id,q in pairs(data)do
            if type(q)=="table"and(tostring(id)==name or tostring(q.Name)==name)then present=true;break end
        end
        if not present and (category=="Daily"or category=="Weekly")and type(definition)=="table"
            and definition.CantDelete==true and definition.NeedClaim==true and definition.DontShow~=true
            and definition.NeedRank==nil and definition.Release==nil and definition.Season==nil
            and type(f.Data("Quests","Current"..category))=="number"
            and f.Data("Quests","Completed",name)==true then return true end
        for _,claim in pairs(f.QuestClaims)do
            if claim.Category==category then f.ObserveQuest(category,claim.Id,data[claim.Id])end
        end
        for _,claim in pairs(f.QuestClaims)do
            if claim.Category==category and (tostring(claim.Id)==name or tostring(claim.Name)==name)and claim.Confirmed then
                local same=true
                for id,definition in pairs(claim.Board)do
                    if not f.QuestClaims[category.."/"..tostring(id)]then
                        local q=data[id];if type(q)~="table"or(q.Name or id)~=definition then same=false end
                    end
                end
                for id,q in pairs(data)do
                    if type(q)=="table"and claim.Board[id]~=(q.Name or id)then same=false end
                end
                if same then return true end
            end
        end
        return false
    end
    function f.ClearQuestClaims(category)
        local prefix="quest/"..category.."/"
        for key in pairs(settings.Receipts)do
            if key:sub(1,#prefix)==prefix then
                settings.Receipts[key],settings.SentAt[key],settings.Blocked[key]=nil,nil,nil
                questAttempts[key]=nil
            end
        end
        for key,claim in pairs(f.QuestClaims)do if claim.Category==category then f.QuestClaims[key]=nil end end
        if ctx.save then ctx.save()end
    end
    function f.SubmitQuest(category,id)
        local key="quest/"..category.."/"..tostring(id)
        local q=f.Data("Quests",category,id)
        f.ObserveQuest(category,id,q)
        if type(q)~="table"or q.Completed~=true or q.Claimed==true then return false,"Quest is not ready to claim"end
        local now=questClock()
        if now<nextQuestAt then return false,"Waiting for quest claim slot"end
        if settings.Receipts[key]~=nil and (ctx.wallClock or os.time)()-(settings.SentAt[key]or 0)>=2 then
            if (questAttempts[key]or 0)>=3 then return false,"Claim unconfirmed after 3 attempts; use Retry selected claims"end
            -- Quest claims are non-spending, state-guarded operations. Recover only
            -- this quest's expired hold; other reward/spending holds stay intact.
            settings.Receipts[key],settings.SentAt[key],settings.Blocked[key]=nil,nil,nil
        end
        local function read()return questReceipt(f.Data("Quests",category,id))end
        local sent,reason=f.ClaimLedger.Try(key,read,function()
            nextQuestAt=now+1
            questAttempts[key]=(questAttempts[key]or 0)+1
            local board={};for rowId,row in pairs(f.Data("Quests",category)or{})do if type(row)=="table"then board[rowId]=row.Name or rowId end end
            f.QuestClaims[category.."/"..tostring(id)]={Category=category,Id=id,Name=q.Name or id,Board=board}
            ctx.fire("ClaimQuest",{Id=id,Type=category});f.Requests+=1
        end,0)
        if ctx.save then ctx.save()end
        return sent,reason
    end
    function f.RetrySelectedQuests()
        local count=0
        for _,category in ipairs({"Daily","Weekly"})do
            for id,q in pairs(f.Data("Quests",category)or{})do
                if type(q)=="table"and q.Completed==true and q.Claimed~=true
                    and(config.SelectedQuests[category.."."..tostring(id)]or config.SelectedQuests[category.."."..tostring(q.Name or id)])then
                    local key="quest/"..category.."/"..tostring(id)
                    if (ctx.wallClock or os.time)()-(settings.SentAt[key]or 0)>=2 then
                        settings.Receipts[key],settings.SentAt[key],settings.Blocked[key]=nil,nil,nil
                        questAttempts[key]=nil;count+=1
                    end
                end
            end
        end
        if ctx.save then ctx.save()end
        return count
    end
    function f.ClaimCategory(category,maxCount,onSent)
        assert(({Daily=true,Weekly=true,Normal=true,PassDaily=true,PassWeekly=true})[category],"Unknown quest category")
        local count,hold=0,nil
        local definitions=mod("QuestsInfo") or {}
        for id,q in pairs(f.Data("Quests",category) or {}) do
            local info=type(q)=="table" and definitions[category] and definitions[category][q.Name or id]
            f.ObserveQuest(category,id,q)
            if type(q)=="table" and info and info.NeedClaim==true and q.Completed==true and q.Claimed~=true then
                local sent,reason=f.SubmitQuest(category,id)
                if sent then
                    count+=1
                    if onSent then onSent()end
                    if count>=(maxCount or 10) then break end
                else hold=reason end
            end
        end
        return count,hold
    end
    function f.ClaimJob(category)
        local key="claim/"..category; local s=f.Setting(key,{Limit=20})
        return f.Register(key,s,function(job)
            if category=="Achievements" then
                request(job,"AchievementsAction",{Action="ClaimAll"},function() return f.Snapshot(f.Data("Achievements")) end)
            elseif category=="Pass" then
                request(job,"BattlePass",{Action="ClaimAll"},function() return f.Snapshot(f.Data("BattlePass")) end)
            else
                if config.AutoClaim then job.State,job.Reason,job.At="Waiting","Legacy quest claiming is active; disable it first",os.clock()+2;return end
                local before=f.Snapshot(f.Data("Quests",category))
                local count,hold=f.ClaimCategory(category,math.min(10,s.Limit-job.Used),function()job.Used+=1 end)
                if count==0 then job.State,job.Reason,job.At="Waiting",hold or "No completed quests",os.clock()+.25; return end
                job.Pending={Before=before,Read=function() return f.Snapshot(f.Data("Quests",category)) end,At=os.clock()}
                job.State,job.Reason,job.At="Waiting","Claim acknowledgement",os.clock()+.25
            end
        end)
    end
    function f.Codes()
        local s=f.Setting("claim/Codes",{Text="",Limit=20,Submitted={}})
        return f.Register("claim/Codes",s,function(job)
            job.Submitted=s.Submitted
            for line in s.Text:gmatch("[^\r\n,]+") do
                local code=line:match("^%s*(.-)%s*$")
                assert(#code<200,"Code is too long")
                if code~="" and not job.Submitted[code] then
                    job.Submitted[code]=true;job.Used+=1
                    assert(not ctx.save or ctx.save(),"Could not persist submitted code; paused before dispatch")
                    f.Requests+=1
                    ctx.fire("UseCode",{Code=code})
                    job.State,job.Reason,job.At="Submitted",code.."; check the game response",os.clock()+2
                    return
                end
            end
            job.Enabled,job.State,job.Reason=false,"Complete","All entered codes submitted once"
        end)
    end
    function f.Login()
        local s=f.Setting("claim/Login",{Limit=30})
        return f.Register("claim/Login",s,function(job)
            local novice=mod("NoviceInfo")
            local reader={Get=f.Data}
            local new=novice and novice.WeekOn(reader)==true
            local returning=not new and novice and novice.ReturnOn(reader)==true
            local key=new and "NewHunter" or returning and "ReturnHunter" or "DailyReward"
            local state=f.Data(key) or {}
            local rewards=new and novice.Week.Rewards or returning and novice.Return.Rewards or (mod("DailyRewards") or {}).DailyReward or {}
            for day=1,#rewards do
                local ready
                if new then ready=novice.WeekState(reader,day)=="today"
                elseif returning then ready=novice.ReturnState(reader,day)=="today"
                else local claimed=state.Reward or {};ready=day<=(state.Streak or 0) and not claimed[day] and not claimed[tostring(day)] end
                if ready then
                    request(job,"DailyReward",{Item=day,NewHunter=new or nil,ReturnHunter=returning or nil},function() return f.Snapshot(f.Data(key)) end)
                    return
                end
            end
            job.State,job.Reason,job.At="Waiting","No login reward ready",os.clock()+30
        end)
    end

end

end
factories["core/Bootstrap"] = function(requireModule)
-- Pure bootstrap construction: no file, queue or game operation occurs here.
local bootstrap = {}
function bootstrap.Choose(read, paths, version)
    for _, path in ipairs(paths) do
        local ok, source = pcall(read, path)
        if ok and type(source) == "string" and source:find('local VERSION = "' .. version .. '"', 1, true) then return path end
    end
    error("Install the current generated bundle at " .. paths[1], 2)
end
function bootstrap.Build(preferences, source, universe, version, sourceJobId)
    return string.format([=[
        while game.GameId==0 and not game:IsLoaded()do task.wait(.05)end
        if game.GameId == %d and type(readfile) == "function" then
            local ok, err = pcall(function()
                local cfg = game:GetService("HttpService"):JSONDecode(readfile(%q))
                if cfg.AutoExecute ~= true or cfg.AutoExecuteVersion ~= %q then return end
                local env = type(getgenv) == "function" and getgenv() or _G
                local existing = env.SpidyHub
                if type(existing) == "table" and not existing.Destroyed and existing.Version == %q and existing.JobId == game.JobId then return end
                local body = readfile(%q)
                assert(body:find(%q, 1, true), "Queued bundle version changed; reload explicitly")
                local loadingKey=%q..":"..game.JobId
                if env.__SpidyTeleportLoading==loadingKey then return end
                env.__SpidyTeleportLoading=loadingKey
                env.__SpidyV2Queued = nil
                env.__SpidyTeleportArrival={Version=%q,SourceJobId=%q,HideLoading=cfg.Features and cfg.Features.interface and cfg.Features.interface.HideLoading==true}
                local loaded,result=pcall(function()return assert(loadstring(body,"@SpidyHub"))()end)
                env.__SpidyTeleportArrival=nil
                env.__SpidyTeleportLoading=nil
                assert(loaded,result)
            end)
            if not ok then warn("[SpidyHub bootstrap] " .. tostring(err)) end
        end
    ]=], universe, preferences, version, version, source, 'local VERSION = "' .. version .. '"',version,version,sourceJobId or"")
end
return bootstrap

end
factories["core/Continuation"] = function(requireModule)
-- Opt-in, identity-bound snapshots consumed before any job is enabled.
return function(ctx)
    local app,f=ctx.app,ctx.features;local cfg=app.Config
    local clock=ctx.wallClock or os.time
    local state={Status="Off",Available=ctx.available}
    local awaiting={}
    local defaults={ResumeAfterTeleport=false,Pending=false,Farm=false,Jobs={},Used={},Legacy={},ResetSpent=0,EntryMode="",
        SnapshotVersion=2,CreatedAt=0,MaxAge=300,UserId=0,UniverseId=0,SourceJobId="",DestinationPlaceId=0,PendingJobs={},EntryJobs={},CastleResets={}}
    local s=f.Setting("session/continuation",defaults)
    state.Settings=s
    local legacy={"AutoClaim","AutoParty","AutoEquip","ResetDaily","ResetWeekly"}
    local function clone(value)
        if type(value)~="table"then return value end
        local result={};for key,item in pairs(value)do result[key]=clone(item)end;return result
    end
    local function clear()
        for key,value in pairs(defaults)do if key~="ResumeAfterTeleport"and key~="MaxAge"then s[key]=clone(value)end end
    end
    local function persist()
        local ok,result=pcall(ctx.save)
        return ok and result==true
    end
    local function rollback(snapshot)
        for key in pairs(s)do s[key]=nil end
        for key,value in pairs(snapshot)do s[key]=value end
    end
    function state.Cancel()
        clear();table.clear(awaiting);s.ResumeAfterTeleport=false;state.Status="Off"
        if app.DungeonIntent then app.DungeonIntent.Clear()end
    end
    function state.Capture(destination,refresh)
        if not s.ResumeAfterTeleport or not cfg.AutoExecute then return false end
        assert(ctx.available(),"Continuation requires teleport queue and readable/writable local files")
        if s.Pending and not(refresh and s.SourceJobId==(ctx.jobId or""))then return true end
        local previous=clone(s)
        s.Farm=app.Running==true and not(app.FarmSession and app.FarmSession.Owner);s.Jobs={};s.Used={};s.Legacy={};s.PendingJobs={};s.EntryJobs={};s.CastleResets={};s.ResetSpent=app.ResetSpent or 0
        for id,job in pairs(f.Jobs)do
            if job.Enabled or(job.Used or 0)>0 then
                s.Jobs[id]=job.Enabled==true and job.Pending==nil
                s.Used[id]=job.Used or 0
                if job.PendingArrival then s.PendingJobs[id]=true;s.EntryJobs[id]=true end
                if job.Pending then
                    s.PendingJobs[id]=true;if job.Pending.Travel then s.EntryJobs[id]=true end
                    local round=job.AwaitCastleReset and job.AwaitCastleReset.Round or job.LastCastleResetRound
                    if round then s.CastleResets[id]=round end
                end
            end
        end
        for _,id in ipairs(legacy)do s.Legacy[id]=cfg[id]==true end
        local intent=f.EntryIntent
        local pendingEntry=false
        if intent then
            local mode=f.PartyMode and f.PartyMode(intent.Mode)or({infernal="castle",portal="dungeon"})[intent.Mode]or intent.Mode
            pendingEntry=s.EntryJobs["mode/"..mode]==true or s.EntryJobs["mode/"..intent.Mode]==true
        end
        s.EntryMode=intent and(pendingEntry or clock()-intent.At<=20)and intent.Mode or(ctx.inDungeon and ctx.inDungeon()and app.LastEntryMode or"")
        s.SnapshotVersion=2;s.CreatedAt=clock();s.UserId=ctx.userId or 0;s.UniverseId=ctx.universeId or 0
        s.SourceJobId=ctx.jobId or"";s.DestinationPlaceId=tonumber(destination)or 0;s.Pending=true
        if not persist()then rollback(previous);error("Could not save continuation snapshot")end
        state.Status="Saved for destination client"
        return true
    end
    local function invalid()
        if not s.ResumeAfterTeleport or not cfg.AutoExecute or not ctx.available()then return"continuation disabled/unavailable"end
        if s.SnapshotVersion~=2 then return"unsupported snapshot version"end
        local age=clock()-s.CreatedAt
        if age< -5 or age>s.MaxAge then return"snapshot expired or clock changed"end
        if s.UserId~=(ctx.userId or 0)or s.UniverseId~=(ctx.universeId or 0)then return"account/game mismatch"end
        if s.SourceJobId~=""and s.SourceJobId==ctx.jobId then return"snapshot belongs to this source session"end
        if s.DestinationPlaceId~=0 and s.DestinationPlaceId~=ctx.placeId then return"unexpected destination"end
        for _,used in pairs(s.Used)do if type(used)~="number"or used~=used or used<0 or used%1~=0 or used>1e12 then return"invalid request budget"end end
    end
    function state.Restore()
        if not s.Pending then return false end
        local snapshot=clone(s)
        local why=invalid()
        clear()
        if not persist()then rollback(snapshot);state.Status="Paused: could not consume continuation snapshot";return false end
        if why then state.Status="Snapshot discarded: "..why;return false end
        local restored,held=0,0
        for id,enabled in pairs(snapshot.Jobs)do
            local ok,job=pcall(f.RecreateJob,id)
            if ok and job and job.Settings then
                f.Enable(id,false)
                local used=snapshot.Used[id]or 0
                job.Used=used
                if snapshot.PendingJobs[id]then
                    local arrived=snapshot.EntryJobs[id]==true and snapshot.EntryMode~=""and app.DungeonCombat
                        and app.DungeonCombat.Matches(snapshot.EntryMode)
                    local mode=id:match("^mode/(.+)$")
                    local reset=mode and ctx.castleResetAcknowledged and snapshot.CastleResets[id]
                        and ctx.castleResetAcknowledged(mode,snapshot.CastleResets[id])
                    if arrived or reset then
                        if reset then job.CastleResetReady=true end
                        f.Enable(id,true);job.Used=used;restored+=1
                    elseif snapshot.EntryJobs[id]and snapshot.EntryMode~=""then
                        held+=1;awaiting[id]={Mode=snapshot.EntryMode,Used=used};job.PendingArrival=true
                        job.State,job.Reason="Waiting","Waiting for native dungeon arrival confirmation"
                    else held+=1;job.State,job.Reason="Blocked","In-flight before teleport; check outcome before re-enabling"end
                elseif enabled and(job.Unlimited or used<(tonumber(job.Settings.Limit)or 20))then
                    f.Enable(id,true);job.Used=used;restored+=1
                end
            elseif ctx.report then ctx.report("Could not restore "..tostring(id)..": "..tostring(job))end
        end
        app.ResetSpent=snapshot.ResetSpent;app.LastEntryMode=snapshot.EntryMode
        for _,id in ipairs(legacy)do cfg[id]=snapshot.Legacy[id]==true end
        if snapshot.Farm then app.SetFarm(true,"Resumed after teleport")end
        state.Status="Resumed "..restored.." jobs; "..held.." in-flight jobs remain paused"..(snapshot.Farm and"; farming resumed"or"")
        return true
    end
    function state.VerifyArrivals()
        local combat=app.DungeonCombat
        for id,entry in pairs(awaiting)do
            local job=f.Jobs[id]
            if not job or not s.ResumeAfterTeleport or not cfg.AutoExecute or not combat or not combat.Job
                or not combat.Job.Enabled or combat.Settings.Mode~=entry.Mode
                or job.State~="Waiting"or job.Reason~="Waiting for native dungeon arrival confirmation"then
                if job then job.PendingArrival=nil end;awaiting[id]=nil
            elseif combat.Matches(entry.Mode)then
                job.PendingArrival=nil;awaiting[id]=nil;f.Enable(id,true);job.Used=entry.Used
            end
        end
    end
    function state.Failed()
        if not s.Pending then return false end
        local snapshot=clone(s);clear()
        if not persist()then rollback(snapshot);state.Status="Paused: could not clear failed teleport snapshot";return false end
        if s.ResumeAfterTeleport then
            for _,id in ipairs(legacy)do cfg[id]=snapshot.Legacy[id]==true end
            if snapshot.Farm then app.SetFarm(true,"Teleport failed; farming restored")end
        end
        state.Status="Teleport failed; destination snapshot cleared"
        return true
    end
    return state
end

end
factories["core/Features"] = function(requireModule)
-- Feature adapters: stable IDs, bounded jobs, live client receipts.
return function(ctx)
    local app, config = ctx.app, ctx.app.Config
    local f = {Modules = {}, ModuleErrors={}, Jobs = {}, Cursor = 0, Requests = 0}
    config.Features = type(config.Features) == "table" and config.Features or {}
    local function mod(name)
        if f.Modules[name] ~= nil then return f.Modules[name] end
        local failure=f.ModuleErrors[name]
        if failure and os.clock()<failure.RetryAt then return nil end
        local obj = ctx.indexer:FindFirstChild(name)
        local ok, value = pcall(function() return obj and require(obj) end)
        if ok and value~=nil then f.Modules[name]=value;f.ModuleErrors[name]=nil;return value end
        f.ModuleErrors[name]={RetryAt=os.clock()+5,Reason=ok and "Module is missing" or tostring(value)}
        return nil
    end
    f.Module = mod
    function f.Data(...)
        return ctx.data.Get(...)
    end
    function f.AllData()
        return ctx.data.GetData and ctx.data.GetData() or {}
    end
    function f.ItemValue(id)
        local item = f.Data("Inventory", "Items", id)
        if item==nil then item=f.Data(id)end
        return type(item)=="table" and item.Amount or item
    end
    function f.Item(id)
        local value=f.ItemValue(id)
        local n=tonumber(value)
        if n then return n end
        if ctx.order then local e,m=ctx.order(value);if e then return e>308 and math.huge or m*10^e end end
        return 0
    end
    function f.Enough(value,need)
        if need<=0 then return true end
        if ctx.order then
            local a,b=ctx.order(value);local c,d=ctx.order(need)
            return a~=nil and c~=nil and (a>c or (a==c and b>=d))
        end
        local n=tonumber(value);return n~=nil and n==n and n>=need
    end
    function f.Keys(t)
        local keys = {}
        for k, v in pairs(type(t) == "table" and t or {}) do
            if type(v) == "table" then table.insert(keys, k) end
        end
        table.sort(keys, function(a,b) return tostring(a) < tostring(b) end)
        return keys
    end
    f.Modes={}
    for id,entry in pairs((ctx.modeCatalog and ctx.modeCatalog.MODES) or {}) do
        if type(entry)=="table" and entry.Id then f.Modes[entry.Id]=entry end
    end
    if next(f.Modes)==nil then for id,entry in pairs(ctx.partyConfig and ctx.partyConfig.MODES or {}) do f.Modes[id]=entry end end
    local env={ctx=ctx,f=f,app=app,config=config}
    for _,id in ipairs({"core/Jobs","dungeon/Modes","claim/Rewards","claim/NativeRewards","farm/Stats","misc/Settings","politicas/Scheduler","misc/Visual","misc/Keybinds"})do ctx.requireModule(id)(env)end
    return f
end

end
factories["core/Jobs"] = function(requireModule)
return function(env)
    local ctx,f,app,config=env.ctx,env.f,env.app,env.config
    local function mod(id)return f.Module(id)end
    local function request(...)return f.Request(...)end
    local request
    local clock=ctx.clock or os.clock
    function f.Setting(id, defaults)
        local s = config.Features[id]
        if type(s) ~= "table" then s = {}; config.Features[id] = s end
        for k,v in pairs(defaults or {}) do
            if type(s[k])~=type(v) then s[k]=v end
            if type(v)=="number" then
                if s[k]~=s[k] or math.abs(s[k])==math.huge then s[k]=v end
                if k=="Limit" then s[k]=math.clamp(math.floor(s[k]),1,10000)
                elseif k=="Cap" or k=="Level" then s[k]=math.clamp(math.floor(s[k]),1,100000)
                elseif k=="Reserve" then s[k]=math.clamp(s[k],0,1e12)
                elseif k=="Amount" or k=="Keep" then s[k]=math.clamp(math.floor(s[k]),1,1000)
                elseif k=="Stock" then s[k]=math.clamp(math.floor(s[k]),1,10000) end
                if k=="MinMembers" then s[k]=math.clamp(math.floor(s[k]),1,10) end
                if k=="Rank" then s[k]=math.clamp(math.floor(s[k]),1,21) end
                if k=="Delay" then s[k]=math.clamp(s[k],0,10) elseif k=="Floor" then s[k]=math.clamp(math.floor(s[k]),1,100000) end
            end
        end
        return s
    end
    function f.Job(id)
        if not f.Jobs[id] then f.Jobs[id] = {Id=id,Enabled = false, State = "Off", Reason = "", Used = 0, At = 0} end
        return f.Jobs[id]
    end
    function f.Enable(id, enabled)
        local job = f.Job(id)
        local wasEnabled=job.Enabled
        job.Enabled, job.State, job.Reason, job.At, job.Pending = enabled, enabled and "Ready" or "Off", "", 0, nil
        if enabled then job.Used = 0 end
        if not enabled and f.Policy then f.Policy.Release(id)end
        if wasEnabled and not enabled and job.OnDisable then local ok,err=pcall(job.OnDisable);if not ok then job.LastCleanupError=tostring(err);job.State,job.Reason="Error",tostring(err)end end
    end
    function f.State(id)
        local j = f.Job(id)
        return j.State .. (j.Reason ~= "" and " · " .. j.Reason or "") .. " | "..(j.CounterName or "requests").." " .. j.Used
    end
    function f.Native(id, ...)
        assert(ctx.windows and type(ctx.windows.Open) == "function", "Game window service unavailable")
        local already=ctx.windows.IsOpen and ctx.windows.IsOpen(id)
        if already and select("#",...)>0 and ctx.windows.Close then ctx.windows.Close();already=false end
        local result
        if not already then result=ctx.windows.Open(id, ...) end
        assert(result ~= false, "Window unavailable in this place: " .. id)
        if ctx.windows.GetOpen then
            local current=ctx.windows.GetOpen()
            assert(current==id or ctx.windows.IsOpen and ctx.windows.IsOpen(id)==true,"Native window did not open: "..id..". This route is unavailable in the current client context.")
        end
        if app.UI and app.UI.Frame.Visible then app.UI.Toggle() end
    end
    function f.Snapshot(value)
        local seen,nodes={},0
        local function encode(v,depth)
            nodes+=1;assert(nodes<=8192 and depth<=16,"Receipt is too large")
            local kind=type(v)
            if kind=="nil"then return "nil"
            elseif kind=="boolean"then return tostring(v)
            elseif kind=="number"then return "number:"..tostring(v)
            elseif kind=="string"then return ctx.http:JSONEncode(v)
            elseif kind~="table"then error("Unsupported receipt type: "..kind)end
            assert(not seen[v],"Cyclic receipt data");seen[v]=true
            local keys={};for key in pairs(v)do assert(type(key)=="string" or type(key)=="number","Unsupported receipt key");table.insert(keys,key)end
            table.sort(keys,function(a,b)return type(a)==type(b) and tostring(a)<tostring(b) or type(a)<type(b)end)
            local parts={};for _,key in ipairs(keys)do table.insert(parts,encode(key,depth+1).."="..encode(v[key],depth+1))end
            seen[v]=nil;return "{"..table.concat(parts,",").."}"
        end
        return encode(value,0)
    end
    request = function(job, event, payload, receipt, bridge)
        assert(job.Unlimited or job.Used < (tonumber(job.Settings.Limit) or 20), "Session request limit reached")
        local function dispatch()
            job.Pending = {Before = receipt(), Read = receipt, At = clock()}
            job.Used += 1; f.Requests += 1
            if ctx.afterRequest then ctx.afterRequest(job)end
            if bridge=="pet" then local p=table.clone(payload);p.Event=event;ctx.pet:Fire(p) else ctx.fire(event, payload) end
            job.State, job.Reason, job.At = "Waiting", "Server acknowledgement", clock() + 1
        end
        if job.Id:sub(1,6)=="claim/" and f.ClaimLedger then
            local sent,reason=f.ClaimLedger.Try(job.ClaimKey or job.Id,receipt,dispatch)
            if not sent then job.State,job.Reason,job.At="Waiting",reason,clock()+2 end
            if ctx.save then ctx.save()end
        else dispatch()end
    end
    f.Request=request
    function f.Register(id, settings, step)
        local j = f.Job(id)
        j.Settings, j.Step = settings, step
        return j
    end

end

end
factories["core/Keymap"] = function(requireModule)
-- Pure shortcut mapping. The host supplies the shared validated input schema.
return function(schema,settings)
    schema.Validate(settings)
    local keys={Settings=settings,Schema=schema}
    function keys.Resolve(name,processed,typing)
        if processed or typing or name=="None"then return nil end
        for _,field in ipairs(schema.Fields)do if settings[field]==name then return field end end
    end
    function keys.Set(field,value)
        assert(schema.Defaults[field]~=nil,"Unknown shortcut action")
        local staged=table.clone(settings);staged[field]=value
        schema.Validate(staged)
        settings[field]=value
    end
    function keys.Reset()
        for field,value in pairs(schema.Defaults)do settings[field]=value end
    end
    function keys.Options(field)
        assert(schema.Defaults[field]~=nil,"Unknown shortcut action")
        local used={}
        for action,value in pairs(settings)do if action~=field and value~="None"then used[value]=true end end
        local result={}
        for _,value in ipairs(schema.Keys)do
            if not used[value]then table.insert(result,{id=value,label=value=="None"and"Unassigned"or value})end
        end
        return result
    end
    return keys
end

end
factories["core/Loader"] = function(requireModule)
-- Luau · Loader.luau · portable cached module loader
return function(provider)
    assert(type(provider) == "function", "Expected a module provider")
    local cache, loading = {}, {}
    local function import(id)
        assert(type(id) == "string" and id:match("^[%w_/-]+$") and not id:find("//", 1, true)
            and id:sub(1, 1) ~= "/" and id:sub(-1) ~= "/", "Invalid module ID")
        if cache[id] ~= nil then return cache[id] end
        assert(not loading[id], "Circular dependency: " .. id)
        loading[id] = true
        local ok, value = pcall(function()
            local factory = provider(id)
            assert(type(factory) == "function", "Missing module: " .. id)
            local result = factory(import)
            assert(result ~= nil, "Module returned nil: " .. id)
            return result
        end)
        loading[id] = nil
        if not ok then error("Module " .. id .. ": " .. tostring(value), 2) end
        cache[id] = value
        return value
    end
    return import
end

end
factories["core/NativeCall"] = function(requireModule)
-- Keep native game callbacks in their normal LocalScript context, then restore the caller.
return function(ctx)
    local get,set=ctx.get,ctx.set
    return function(callback,...)
        if type(get)~="function"or type(set)~="function"then return callback(...)end
        local previous=get()
        if previous~=2 then set(2)end
        local result=table.pack(pcall(callback,...))
        if previous~=2 then set(previous)end
        if not result[1]then error(result[2],0)end
        return table.unpack(result,2,result.n)
    end
end

end
factories["core/Navigation"] = function(requireModule)
-- Pure UI helpers; no game services or network operations.
local navigation = {}
function navigation.RouteKey(id, params)
    local parts, keys = {tostring(id)}, {}
    for key, value in pairs(params or {}) do
        if type(key)=="string" and (type(value)=="string" or type(value)=="number" or type(value)=="boolean") then
            table.insert(keys,key)
        end
    end
    table.sort(keys)
    for _,key in ipairs(keys) do
        local value=params[key]
        local encoded=type(value)..":"..tostring(value)
        table.insert(parts,#key..":"..key..#encoded..":"..encoded)
    end
    return table.concat(parts,"|")
end
function navigation.ListWindow(count, requested)
    local pages=math.max(1,math.ceil(count/20))
    local page=tonumber(requested) or 1
    if page~=page or math.abs(page)==math.huge then page=1 end
    page=math.clamp(math.floor(page),1,pages)
    return page,pages,(page-1)*20+1,math.min(page*20,count)
end
function navigation.Refresh(bindings, errors, report)
    for index,fn in ipairs(bindings) do
        local ok,err=pcall(fn)
        if ok then errors[index]=nil else
            local message=tostring(err)
            if errors[index]~=message then
                errors[index]=message
                report("UI binding "..index..": "..message)
            end
        end
    end
end
return navigation

end
factories["core/Performance"] = function(requireModule)
-- Own hub callbacks and explicit dispatches only; never hooks game networking.
return function(clock)
    clock=clock or os.clock
    local state={StartedAt=clock(),Workers={},Network={General=0,Pet=0,Events={}}}
    function state.Run(name,callback)
        local row=state.Workers[name]
        if not row then row={Calls=0,Errors=0,TotalMs=0,MaxMs=0};state.Workers[name]=row end
        local at=clock()
        local ok,value=xpcall(callback,function(message)return debug.traceback(tostring(message),2)end)
        local elapsed=math.max(0,clock()-at)*1000
        row.Calls+=1;row.TotalMs+=elapsed;row.MaxMs=math.max(row.MaxMs,elapsed);row.LastMs=elapsed
        if not ok then row.Errors+=1 end
        return ok,value
    end
    function state.Sent(channel,event)
        assert(channel=="General"or channel=="Pet","Unknown dispatch channel")
        state.Network[channel]+=1
        local key=channel.."/"..tostring(event)
        state.Network.Events[key]=(state.Network.Events[key]or 0)+1
    end
    function state.Snapshot()
        local function copy(value)
            if type(value)~="table"then return value end
            local result={};for key,item in pairs(value)do result[key]=copy(item)end;return result
        end
        return {Uptime=math.max(0,clock()-state.StartedAt),Workers=copy(state.Workers),Network=copy(state.Network)}
    end
    return state
end

end
factories["core/Preferences"] = function(requireModule)
-- Pure, atomic preferences validation. Does not enable or dispatch any job.
local preferences={}
local input={
    Defaults={FarmKey="F1",PartyWindowKey="F3",PartyStepKey="F4",EquipTeamKey="F5",HideKey="RightControl",PanicKey="F2"},
    Fields={"FarmKey","PartyWindowKey","PartyStepKey","EquipTeamKey","HideKey","PanicKey"},
    Names={FarmKey="Toggle farming",PartyWindowKey="Open native party",PartyStepKey="Request party step",EquipTeamKey="Equip selected team",HideKey="Show / hide hub",PanicKey="Stop all automation"},
    Keys={"None","F1","F2","F3","F4","F5","F6","F7","F8","F9","F10","F11","F12","Home","Insert","Delete","PageUp","PageDown","LeftAlt","RightAlt","LeftControl","RightControl","Pause","Backquote"},
}
function input.Validate(settings)
    local seen={}
    for key in pairs(settings)do assert(input.Defaults[key]~=nil,"Unknown shortcut action: "..tostring(key))end
    for _,field in ipairs(input.Fields)do
        local value=settings[field]
        assert(type(value)=="string"and table.find(input.Keys,value),"Unsupported shortcut: "..tostring(value))
        if value~="None"then assert(not seen[value],"Shortcut already assigned to "..tostring(seen[value]));seen[value]=input.Names[field]end
    end
    return true
end
preferences.Input=input
local families={
    mode={Limit=5,Checkpoint="",Difficulty="Easy",Level=1,AllowGroup=false,MinMembers=1,Key="",AutoFarm=true,NativeFloors=true,AutoReplay=false,ExitFloor=1000},
    gacha={Reserve=0,Limit=20,StopDrop="",StopRarity=""},
    upgrade={Cap=1,Reserve=0,Limit=20,AllowAll=false},
    recipe={Limit=10,Reserve=0,ConsumeShadows=false,ConsumeGear=false},skill={Limit=1},stat={Cap=1,Limit=20},
    forge={Stage="Forged",Reserve=0,Limit=3},
    reroll={Power=0,UltDamage=0,Speed=0,AtkSpeed=0,Limit=10},
    rankup={Cap=2,Reserve=0,Limit=5},
    infusion={Targets={},Locks={},Payment="Gems",Reserve=0,ItemReserve=0,Limit=10},
    sell={Ranks={},Keep=1,Limit=10},buy={Stock=1,Reserve=3,Limit=10,Rank=1},
    exchange={Source="Generic",Amount=1,Reserve=0,Stock=10,Limit=10},
    priority={Order={}},grind={Order={}},claim={Limit=20},
    runes={Slots={},Reserve=0,Limit=90,ReplaceExisting=false},
}
local exact={
    ["session/dungeon-intent"]={Enabled=false,Mode="",Owner="manual",EntryEnabled=false,CombatEnabled=false,
        EntryPending=false,EntryTravel=false,CastleResetRound="",SourceJobId="",UserId=0,UniverseId=0},
    ["native/afk-owner"]={Active=false,Restoring=false,Saved={},Desired={}},
    ["bank/transfer"]={Limit=20},
    ["progress/rebirth"]={Cap=100,Limit=100},
    ["progress/stats"]={Order={},Targets={},AutoMax={},Limit=100},
    interface={ShowFPS=false,MaskName=false,HideLoading=false,ExtendedZoom=false,WindowWidth=1060,WindowHeight=720,SwapNavigation=false,Theme="Midnight",ShowIcons=true,IconSize=36,Compact=false,HideKey="RightControl",Layout="Horizontal"},
    ["dungeon/dashboard"]={Mode="portal",Category="world"},
    ["claim/Codes"]={Text="",Limit=20,Submitted={}},["claim/Login"]={Limit=30},
    ["claim/Gifts"]={Players=true,Server=true,Limit=20},
    ["claim/Apex"]={Order={},Disabled={},Limit=20},
    ["input/keybinds"]=input.Defaults,
    ["claim/coordination"]={Cooldown=10,Timeout=15,SentAt={},Receipts={},Blocked={}},
    ["policy/controller"]={Order={"run","mode","progress","claim","farm","utility"},ActivityOrder={},MaxWait=8},
    ["run/trialcards"]={Order={},CurseOrder={},Disabled={},DisabledCurses={},Preferred={},PreferredCurses={},AvoidCurses=false,Fallback=true,Delay=0,NPCDelay=0,Limit=100},
    ["run/gauntletcards"]={Order={},Disabled={},Fallback=true,Delay=.5,Limit=100},
    ["run/gauntletpacts"]={Allowed={},Delay=.5,Limit=20},
    ["run/replay"]={Trial="Off",Dungeon="Off",Raid="Off",Gauntlet="Off",NextLevel=false,Delay=1,Limit=20},
    ["run/exit"]={Floor=1000,Limit=1,Castle=""},
    ["run/combat"]={Mode="",Owner="",Limit=1000},
    ["farm/limitbreaker"]={Limit=1000,Daily=true,Weekly=true,AutoClaim=true,AutoTravel=true,ResetWithTickets=false,
        FixedIsland=false,Island="",Strategy="DailyFirst",ResetInterval=0,CompletionDelay=0,
        LowTickets="Wait",RefillBelow=60,RefillDifficulty="Easy",RefillTeam="",ReturnTeam=""},
    ["farm/ticket-refill"]={Active=false,Phase="Idle",StartedAt=0,ReturnAt=0,HomeWorld=0,
        HomeIsland="",OldDifficulty="",OldTrialFarm=true,OldTrialReplay="Off",OldCardsEnabled=false,OldReplayEnabled=false,EntryArmed=false},
    ["session/continuation"]={ResumeAfterTeleport=false,Pending=false,Farm=false,Jobs={},Used={},Legacy={},ResetSpent=0,EntryMode="",SnapshotVersion=2,CreatedAt=0,MaxAge=300,UserId=0,UniverseId=0,SourceJobId="",DestinationPlaceId=0,PendingJobs={},EntryJobs={},CastleResets={}},
    ["grind/controller"]={Cursor=1,Limit=100,AutoFarm=true,ClaimAchievements=true,ReturnAfterGoal=true,ActiveMode="",ManagedFarm=false,ManagedClaims=false},
}
local numeric={IconSize={24,48,true},MaxWait={2,60},Cooldown={1,120},Timeout={5,120},SnapshotVersion={1,100,true},CreatedAt={0,1e12,true},MaxAge={30,900,true},UserId={0,1e12,true},UniverseId={0,1e12,true},DestinationPlaceId={0,1e15,true},WindowWidth={440,1400,true},WindowHeight={460,1100,true},Limit={1,10000,true},Cap={1,100000,true},Level={1,100000,true},Reserve={0,1e12},ItemReserve={0,1e12},
    Amount={1,1000,true},Keep={1,1000,true},Stock={1,10000,true},Delay={0,10},NPCDelay={0,10},Floor={1,100000,true},ExitFloor={1,1000,true},
    ResetInterval={0,86400},CompletionDelay={0,3600},RefillBelow={0,100000,true},
    StartedAt={0,1e12},ReturnAt={0,1e12},HomeWorld={0,100,true},
    Power={0,12,true},UltDamage={0,12,true},Speed={0,12,true},AtkSpeed={0,12,true},MinMembers={1,10,true},Rank={1,21,true},Cursor={1,100000,true},Count={1,1e12,true},
    Distance={2,6},HighestHPRange={10,5000},IslandSeconds={10,600},StallSeconds={5,120},
    ResetBudget={0,100000,true},ResetReserve={0,100000,true},ResetSpent={0,1e12,true},ReconnectDelay={5,120},ReconnectAttempts={1,5,true}}
local maps={CastleResets=true,EntryJobs=true,Saved=true,Desired=true,SelectedQuests=true,Ranks=true,Disabled=true,DisabledCurses=true,Preferred=true,PreferredCurses=true,Allowed=true,Locks=true,Jobs=true,Used=true,Legacy=true,AutoMax=true,Submitted=true,SentAt=true,Receipts=true,Blocked=true,PendingJobs=true}
local orders={Order=true,CurseOrder=true,Slots=true,ActivityOrder=true}
local function number(value,bounds,path)
    assert(type(value)=="number" and value==value and math.abs(value)<math.huge,"Expected finite number: "..path)
    assert(bounds and value>=bounds[1] and value<=bounds[2],"Number out of range: "..path)
    assert(not bounds[3] or value%1==0,"Expected integer: "..path)
    return value
end
local function id(value,path)
    assert(type(value)=="string" and #value>0 and #value<=512,"Invalid ID: "..path)
    return value
end
local function selection(value,key,path)
    assert(type(value)=="table","Expected selection: "..path)
    local result,count={},0
    for k,v in pairs(value) do
        count=count+1;assert(count<=10000,"Too many entries: "..path)
        if orders[key] then
            assert(type(k)=="number" and k%1==0 and k>=1 and k<=10000,"Expected list index: "..path)
            result[k]=id(v,path)
        else
            -- Numeric rank keys are valid before JSON encoding too.
            assert(type(k)=="string" or type(k)=="number","Invalid selection key: "..path)
            id(tostring(k),path)
            if key=="Targets" then result[k]=number(v,{0,100000,true},path.."."..tostring(k))
            elseif key=="CastleResets"then assert(type(v)=="string"and v:match("^H?%d+$")and #v<=32,"Invalid castle reset round");result[k]=v
            elseif key=="Used"then result[k]=number(v,{0,1e12,true},path.."."..tostring(k))
            elseif key=="SentAt"then result[k]=number(v,{0,1e12,true},path.."."..tostring(k))
            elseif key=="Receipts"then assert(type(v)=="string"and #v<=200000,"Invalid claim receipt");result[k]=v
            else assert(type(v)=="boolean","Expected boolean: "..path);result[k]=v end
        end
    end
    if orders[key] then
        if key=="Slots" then assert(count<=9,"At most nine rune selections")end
        local seen={}
        for i=1,count do assert(result[i]~=nil,"Sparse list: "..path);assert(key=="Slots" or not seen[result[i]],"Duplicate list ID: "..path);seen[result[i]]=true end
    end
    return result
end
local function clone(value)
    if type(value)~="table" then return value end
    local result={};for k,v in pairs(value) do result[k]=clone(v) end;return result
end
local function field(value,default,key,path)
    assert(type(value)==type(default),"Wrong type: "..path)
    if type(value)=="table" then
        assert(maps[key] or orders[key] or key=="Targets","Unknown nested settings: "..path)
        return selection(value,key,path)
    elseif type(value)=="number" then
        if key=="SwordRate" or key=="SwingSpeed" then
            assert(value==1 or value==2 or value==4 or key=="SwingSpeed" and value==6,"Unsupported multiplier: "..path);return value
        end
        return number(value,numeric[key],path)
    elseif type(value)=="string" then
        assert(#value<=(key=="Text" and 100000 or 512),"Text too long: "..path)
        if key=="Castle"then assert(value==""or value=="infernal"or value=="heavenly","Unknown castle exit scope")end
        if key=="Payment" then assert(value=="Gems" or value=="Ticket","Invalid payment: "..path) end
        if key=="Theme"then assert(({Midnight=true,Ocean=true,Violet=true,Amber=true,["Red neon"]=true,["High contrast"]=true})[value],"Unknown theme")end
        if key=="Layout"then assert(value=="Horizontal"or value=="Compact","Unknown layout")end
        if key=="Strategy"then assert(({DailyFirst=true,WeeklyFirst=true,Interleave=true})[value],"Unknown quest strategy")end
        if key=="LowTickets"then assert(({Wait=true,Pause=true,TimeTrial=true})[value],"Unknown low-ticket action")end
        if key=="Phase"then assert(({Idle=true,Waiting=true,Entering=true,Running=true,Returning=true,Blocked=true})[value],"Unknown refill phase")end
        if key=="HideKey"and not path:find("Features.input/keybinds.",1,true)then assert(({RightControl=true,LeftAlt=true,F6=true,F7=true,F8=true,F9=true,F10=true,Home=true,Insert=true})[value],"Unsupported show/hide key")end
        if key=="Trial" or key=="Dungeon" or key=="Raid" or key=="Gauntlet" then
            assert(value=="Off" or value=="Again" or key~="Gauntlet" and value=="Leave","Invalid replay policy: "..path)
        end
    end
    return value
end
local function featureSchema(key)
    if key:match("^grind/goal/")then return {Kind="Collection",Name="",Type="Items",Count=1}end
    return exact[key] or families[key:match("^([^/]+)/.+$")]
end
function preferences.Stage(current,incoming)
    assert(type(incoming)=="table","Expected settings object")
    local result=clone(current)
    for key,value in pairs(incoming) do
        assert(type(key)=="string" and current[key]~=nil,"Unknown setting: "..tostring(key))
        if key=="Features" then
            assert(type(value)=="table","Expected Features object")
            local count=0
            for name,settings in pairs(value) do
                count=count+1;assert(count<=10000,"Too many feature settings")
                assert(type(name)=="string" and #name<=512,"Invalid feature ID")
                local schema=featureSchema(name)
                assert(schema and type(settings)=="table","Unknown feature settings: "..name)
                local staged=clone(result.Features[name] or schema)
                for k,v in pairs(settings) do
                    assert(schema[k]~=nil,"Unknown field: Features."..name.."."..tostring(k))
                    staged[k]=field(v,schema[k],k,"Features."..name.."."..tostring(k))
                end
                result.Features[name]=staged
                if name=="policy/controller"then
                    local known={run=true,mode=true,progress=true,claim=true,farm=true,utility=true}
                    assert(#staged.Order==6,"Priority order must contain all six activity families")
                    for _,family in ipairs(staged.Order)do assert(known[family],"Unknown activity family")end
                end
                if name=="input/keybinds"then input.Validate(staged)end
            end
        else result[key]=field(value,current[key],key,key) end
    end
    return result
end
function preferences.Apply(target,source)
    -- Preserve table identities held by existing views. Stage must succeed first.
    for key in pairs(target) do if source[key]==nil then target[key]=nil end end
    for key,value in pairs(source) do
        if type(value)=="table" then
            if type(target[key])~="table" then target[key]={} end
            preferences.Apply(target[key],value)
        else target[key]=value end
    end
end
return preferences

end
factories["core/Registry"] = function(requireModule)
-- Luau · Registry.luau · feature registration and cleanup
return function()
    local entries, order, closed = {}, {}, false
    local registry = {}
    function registry.Register(id, feature)
        assert(not closed, "Registry is closed")
        assert(type(id) == "string" and id ~= "", "Expected a feature ID")
        assert(type(feature) == "table", "Expected a feature table")
        assert(not entries[id], "Duplicate feature: " .. id)
        entries[id] = feature
        table.insert(order, id)
        return feature
    end
    function registry.Get(id) return entries[id] end
    function registry.List()
        local result = {}
        for i, id in ipairs(order) do result[i] = id end
        return result
    end
    function registry.Destroy()
        if closed then return {} end
        closed = true
        local errors = {}
        for i = #order, 1, -1 do
            local id = order[i]
            local feature = entries[id]
            if type(feature.Destroy) == "function" then
                local ok, err = pcall(feature.Destroy, feature)
                if not ok then table.insert(errors, {id = id, message = tostring(err)}) end
            end
            entries[id] = nil
        end
        order = {}
        return errors
    end
    return registry
end

end
factories["core/WorldTravel"] = function(requireModule)
-- Native MapInfo catalog and receipt-held world/island travel.
return function(ctx)
    local f=ctx.features
    local travel={Pending=nil}
    local clock=ctx.clock or os.clock
    function travel.Entry(id)return (f.Module("MapInfo")or{})[id]end
    function travel.World(id)
        local e=travel.Entry(id)
        return e and tonumber(e.EventWorld or(not e.NoWorld and e.World))or nil
    end
    function travel.MapId(id)
        local e=travel.Entry(id);return e and tostring(e.Order or id)or id
    end
    function travel.Matches(id,map)
        return tostring(map)==tostring(id)or tostring(map)==travel.MapId(id)
    end
    function travel.Allowed(id)
        local e=travel.Entry(id);local world=travel.World(id)
        if not e or not world then return false,"Unknown island"end
        if e.Release~=nil and(not ctx.release or not ctx.release.IsOpenFor or not ctx.release.IsOpenFor(e))then return false,"Island is not released"end
        local ranks=ctx.worldRanks or{}
        local rank=ranks[world]
        if rank==nil and world~=ctx.world()then return false,"World rank requirements unavailable"end
        if rank and(tonumber(f.Data("Rank"))or 0)<rank then return false,"Requires rank "..rank end
        return true
    end
    function travel.Options(world)
        local list={}
        for id,e in pairs(f.Module("MapInfo")or{})do
            if type(e)=="table"and travel.World(id)and(not world or travel.World(id)==world)then
                local ok,why=travel.Allowed(id)
                table.insert(list,{id=tostring(id),label=tostring(e.Name or id).." · World "..travel.World(id)..(ok and""or" · "..why),
                    World=travel.World(id),Order=tonumber(e.Order)or 9999,Name=e.Name or id})
            end
        end
        table.sort(list,function(a,b)if a.World~=b.World then return a.World<b.World end;if a.Order~=b.Order then return a.Order<b.Order end;return a.Name<b.Name end)
        return list
    end
    function travel.EnsureWorld(world)
        if ctx.world()==world then travel.WorldPending=nil;return true end
        if ctx.inDungeon()then return false,"Leave the dungeon before world travel"end
        local rank=(ctx.worldRanks or{})[world]
        if rank==nil or(tonumber(f.Data("Rank"))or 0)<rank then return false,"World is locked or its rank requirement is unavailable"end
        if travel.WorldPending then return false,clock()-travel.WorldPending.At>25 and"World travel unconfirmed; stop and re-enable to retry"or"Waiting for world travel"end
        ctx.prepare();travel.WorldPending={World=world,At=clock()}
        ctx.fire("WorldTeleport",{World="World"..world})
        return false,"Travelling to World "..world
    end
    function travel.Ensure(id)
        local allowed,why=travel.Allowed(id);if not allowed then return false,why end
        if ctx.inDungeon()then return false,"Finish or leave the current run before island travel"end
        local world=travel.World(id)
        local sameWorld=ctx.world()==world
        local atIsland=sameWorld and ctx.atIsland(id)
        if atIsland then travel.Pending=nil;return true end
        if travel.Pending then
            if travel.Pending.Id~=id then return false,"Previous island travel is still pending"end
            if clock()-travel.Pending.At>25 then return false,"Island travel unconfirmed; stop and re-enable Limit Breaker to retry"end
            -- World travel is followed by a separate native island request.
            if travel.Pending.Stage=="World"and sameWorld then travel.Pending=nil
            else return false,"Travelling to "..tostring((travel.Entry(id)or{}).Name or id)end
        end
        if not sameWorld then
            ctx.prepare()
            travel.Pending={Id=id,At=clock(),Stage="World"}
            ctx.fire("WorldTeleport",{World="World"..world})
            return false,"Travelling to World "..world
        end
        if f.Data("Passes","ShadowExchange")~=true then return false,"Native island teleport requires Shadow Exchange; move to the selected island first"end
        if not ctx.hasSpawn(id)then return false,"Waiting for the selected island spawn to load"end
        travel.Pending={Id=id,At=clock(),Stage="Island"}
        ctx.fire("IslandTeleport",{Island=id})
        return false,"Travelling to "..tostring(travel.Entry(id).Name or id)
    end
    function travel.Cancel()travel.Pending=nil;travel.WorldPending=nil end
    return travel
end

end
factories["dungeon/CastleState"] = function(requireModule)
-- Pure interpretation of the native castle banner, including instant clears.
local state={}
function state.MessageComplete(message)
    local text=tostring(message or""):gsub("<[^>]*>",""):upper():match("^%s*(.-)%s*$")
    if text:sub(1,16)=="CASTLE COMPLETE!"or text=="CASTLE COMPLETE"or text:sub(1,16)=="CASTLE COMPLETE "then return true end
    local left,total=text:match("ENEMIES LEFT:%s*(%d+)%s*/%s*(%d+)")
    return tonumber(left)==0 and(tonumber(total)or 0)>0
end
return state

end
factories["dungeon/Combat"] = function(requireModule)
-- Only an explicitly armed mode may start the existing combat worker.
return function(ctx)
    local app,f=ctx.app,ctx.features
    local combat={}
    local s=f.Setting("run/combat",{Mode="",Owner="",Limit=1000})
    combat.Settings=s
    function combat.Matches(id)
        if type(id)~="string"or id==""or f.Modes and not f.Modes[id]then return false end
        if not ctx.inDungeon()then return false end
        local mode=f.PartyMode(id)
        if mode=="castle"then return ctx.attribute("IsCastle")==true and ctx.attribute("IsHeavenCastle")~=true end
        if mode=="heavenly"then return ctx.attribute("IsHeavenCastle")==true end
        local def=ctx.partyConfig and ctx.partyConfig.MODES and ctx.partyConfig.MODES[mode]
        if mode~="key"and def and def.Attr and(ctx.playerAttribute(def.Attr)==true or ctx.attribute(def.Attr)==true)then return true end
        return app.LastEntryMode==id
    end
    local job=f.Register("run/combat",s,function(j)
        j.At=ctx.clock()+0.5
        if not combat.Matches(s.Mode)then
            app.FarmSession.Release(j.Id)
            j.State,j.Reason="Waiting","Waiting for the selected dungeon"
            return
        end
        local ok,owner=app.FarmSession.Take(j.Id,{Key=s.Mode,Label="Dungeon: "..s.Mode,
            Map="All",CycleIslands=false,HighestHP=false,IncludeBosses=true})
        if ok and ctx.activity then j.State,j.Reason=ctx.activity()
        elseif ok then j.State,j.Reason="Running","Farming dungeon mobs and bosses"
        else j.State,j.Reason="Waiting","Combat owned by "..tostring(owner)end
    end)
    job.OnDisable=function()app.FarmSession.Release(job.Id)end
    combat.Job=job
    job.Unlimited=true
    function combat.Status()
        if ctx.activity and job.Enabled and combat.Matches(s.Mode)then
            local state,reason=ctx.activity();return state.." · "..reason
        end
        return f.State(job.Id)
    end
    function combat.Arm(id,value,owner)
        if value then
            if s.Mode~=id then app.FarmSession.Release(job.Id)end
            s.Mode,s.Owner=id,owner or"manual";job.Unlimited=true;f.Enable(job.Id,true)
        elseif s.Mode==id and(not owner or s.Owner==owner)then f.Enable(job.Id,false);s.Owner=""end
    end
    return combat
end

end
factories["dungeon/Gates"] = function(requireModule)
-- Gate setup follows the native Party picker: DungeonItem IDs and room.Items slots.
return function(ctx)
    local f=ctx.features
    local gate={MaxSelections=9}
    local s=f.Setting("runes/gate",{Slots={},Reserve=0,Limit=90,ReplaceExisting=false})
    gate.Settings=s
    local function room()return ctx.party and ctx.party.GetRoom("DungeonAction")end
    local function definitions()return f.Module("ItemsInfo") or {}end
    local function valid(id)local info=definitions()[id];return info and info.Type=="DungeonItem" end
    function gate.Validate(list)
        local ids,types={},{ }
        for _,id in ipairs(list)do
            local info=definitions()[id]
            if not info or info.Type~="DungeonItem" then return false,"Unknown dungeon rune: "..tostring(id)end
            local rule=info.Dungeon or {};local previous=ids[id]
            if previous and rule.Unique then return false,"Only one "..tostring(info.Name or id).." is allowed" end
            ids[id]=true
            if rule.Type then
                local previousType=types[rule.Type]
                if previousType and (previousType.Unique or rule.TypeUnique)then return false,"Only one rune of type "..tostring(rule.Type).." is allowed" end
                types[rule.Type]={Unique=rule.TypeUnique==true}
            end
        end
        return true
    end
    function gate.Count(id)
        local n=0;for _,chosen in ipairs(s.Slots)do if chosen==id then n+=1 end end;return n
    end
    function gate.Capacity(r)
        r=r or room()
        if not r or type(r.Items)~="table" then return nil end
        return #r.Items -- The native UI renders this same server-provided array.
    end
    function gate.Schedule()
        local balance=f.Module("BalanceInfo") or {};local dungeon=balance.Dungeon or {}
        return tonumber(dungeon.OpenTime),tonumber(dungeon.Duration)
    end
    function gate.Catalog()
        local rows={}
        for id,info in pairs(definitions())do
            if type(info)=="table" and info.Type=="DungeonItem" then
                local owned=f.Item(id)
                if owned>0 or gate.Count(id)>0 then table.insert(rows,{id=id,name=info.Name or id,info=info,owned=owned})end
            end
        end
        table.sort(rows,function(a,b)return a.name==b.name and a.id<b.id or a.name<b.name end)
        return rows
    end
    function gate.Add(id)
        assert(valid(id),"Unknown dungeon rune")
        assert(#s.Slots<gate.MaxSelections,"At most nine rune selections")
        assert(f.Item(id)>0,"This rune is not in your inventory")
        local planned=table.clone(s.Slots);table.insert(planned,id)
        local ok,why=gate.Validate(planned);assert(ok,why)
        table.insert(s.Slots,id)
    end
    function gate.Remove(index)
        assert(type(index)=="number" and index%1==0 and index>=1 and index<=#s.Slots,"Unknown selected slot")
        table.remove(s.Slots,index)
    end
    function gate.Select(id,value)
        if value then if gate.Count(id)==0 then gate.Add(id)end
        else for i=#s.Slots,1,-1 do if s.Slots[i]==id then table.remove(s.Slots,i)end end end
    end
    function gate.Move(index,offset)
        local target=index+offset
        if index>=1 and index<=#s.Slots and target>=1 and target<=#s.Slots then s.Slots[index],s.Slots[target]=s.Slots[target],s.Slots[index] end
    end
    local function check(r)
        if #s.Slots==0 then return true,"No runes selected" end
        if #s.Slots>gate.MaxSelections then return false,"More than nine selected runes" end
        local validPlan,why=gate.Validate(s.Slots);if not validPlan then return false,why end
        if not r then return false,"Waiting for a portal party" end
        if r.Leader~=ctx.player.UserId then return false,"Only your own party can be configured" end
        local capacity=gate.Capacity(r)
        if not capacity or capacity==0 then return false,"Waiting for the server's rune slots" end
        if #s.Slots>capacity then return false,"Selected "..#s.Slots.." runes; this gate offers "..capacity.." slots" end
        for index,id in ipairs(s.Slots)do
            if not valid(id) then return false,"Unavailable rune ID: "..tostring(id)end
            if r.Items[index]~=id then return false,"Slot "..index.." is awaiting "..tostring(definitions()[id].Name or id)end
        end
        return true,"All selected rune slots acknowledged"
    end
    function gate.Ready(r)
        local ready,reason=check(r)
        if not ready and not gate.Job.Enabled then reason=reason.."; enable rune setup or configure it manually" end
        return ready,reason
    end
    function gate.Status()
        local r=room();local capacity=gate.Capacity(r)
        local _,reason=check(r)
        return #s.Slots.." / 9 selected · gate capacity "..tostring(capacity or "not supplied").." · "..reason
    end
    gate.Job=f.Register("runes/gate",s,function(j)
        assert(#s.Slots<=gate.MaxSelections,"At most nine rune selections")
        if #s.Slots==0 then j.State,j.Reason,j.At="Waiting","No runes selected",os.clock()+2;return end
        local r=room()
        if not r then j.State,j.Reason,j.At="Waiting","Waiting for a portal party",os.clock()+2;return end
        assert(r.Leader==ctx.player.UserId,"Only the party leader places runes")
        if r.Locked then j.State,j.Reason,j.At="Waiting","Party is starting / locked",os.clock()+2;return end
        local capacity=gate.Capacity(r)
        assert(capacity and #s.Slots<=capacity,"Selection exceeds this gate's server-provided capacity")
        local planned=table.clone(s.Slots)
        for i=#s.Slots+1,capacity do if valid(r.Items[i])then table.insert(planned,r.Items[i])end end
        local validPlan,why=gate.Validate(planned);assert(validPlan,why)
        for index,id in ipairs(s.Slots)do
            assert(valid(id),"Unknown rune: "..tostring(id))
            if r.Items[index]~=id then
                local existing=r.Items[index]
                local occupied=definitions()[existing]~=nil
                assert(not occupied or s.ReplaceExisting,"Slot "..index.." contains another rune; replacement is disabled")
                local function receipt()
                    local current=room()
                    return current and tostring(current.Leader)..":"..tostring(current.Items and current.Items[index]) or "no room"
                end
                if occupied then
                    f.Request(j,"DungeonAction",{Action="RemoveItems",Dungeon=r.Leader,Slot=index},receipt)
                else
                    assert(f.Item(id)>s.Reserve,"Rune inventory is at the configured reserve: "..id)
                    f.Request(j,"DungeonAction",{Action="AddItems",Dungeon=r.Leader,Slot=index,Item=id},receipt)
                end
                return -- One operation, then wait for this specific slot to change.
            end
        end
        j.State,j.Reason,j.At="Waiting","Selected rune slots match; watching for the next party",os.clock()+2
    end)
    f.Gates=gate
    return gate
end

end
factories["dungeon/Intent"] = function(requireModule)
-- Durable manual Auto Dungeon intent, used only by an authenticated queued reload.
return function(ctx)
    local app,f=ctx.app,ctx.features
    local s=f.Setting("session/dungeon-intent",{Enabled=false,Mode="",Owner="manual",EntryEnabled=false,CombatEnabled=false,
        EntryPending=false,EntryTravel=false,CastleResetRound="",SourceJobId="",UserId=0,UniverseId=0})
    local intent={Settings=s,Status="Off",Ready=false}
    local awaiting
    local function save()if ctx.save then assert(ctx.save()~=false,"Could not save Auto Dungeon intent")end end
    function intent.Clear()
        s.Enabled=false;awaiting=nil;intent.Status="Off";save()
    end
    function intent.Sync(force)
        if not intent.Ready and not force then return end
        local continuation=app.Continuation
        if not continuation then return end
        local combat=app.DungeonCombat
        local mode=combat.Job.Enabled and combat.Settings.Mode or app.Dungeon.Settings.Mode
        local _,job=app.Dungeon.Entry(mode)
        local enabled=app.Config.AutoExecute==true and continuation.Settings.ResumeAfterTeleport==true
            and job~=nil and(job.Enabled or combat.Job.Enabled)and(combat.Settings.Owner=="manual"or combat.Settings.Owner=="")
        local nextState={Enabled=enabled==true,Mode=mode,Owner="manual",EntryEnabled=job and(job.Enabled==true or job.PendingArrival==true)or false,
            CombatEnabled=combat.Job.Enabled==true,EntryPending=job and(job.Pending~=nil or job.PendingArrival==true)or false,
            EntryTravel=job and(job.Pending and job.Pending.Travel==true or job.PendingArrival==true)or false,
            CastleResetRound=job and job.Pending and(job.AwaitCastleReset and job.AwaitCastleReset.Round or job.LastCastleResetRound)or"",
            SourceJobId=ctx.jobId,UserId=ctx.userId,UniverseId=ctx.universeId}
        local changed=false
        for key,value in pairs(nextState)do if s[key]~=value then changed=true;s[key]=value end end
        if changed then save()end
    end
    function intent.Restore(arrival)
        if not s.Enabled or not arrival or arrival.Version~=app.Version or arrival.SourceJobId~=s.SourceJobId
            or s.SourceJobId==ctx.jobId or s.UserId~=ctx.userId or s.UniverseId~=ctx.universeId
            or not app.Config.AutoExecute or not app.Continuation.Settings.ResumeAfterTeleport then return false end
        local mode=s.Mode;local combatEnabled=s.CombatEnabled
        local entryEnabled=s.EntryEnabled
        local pending,travel=s.EntryPending,s.EntryTravel
        app.Dungeon.Select(mode)
        local _,job,key=app.Dungeon.Entry(mode);if not job then return false end
        app.DungeonCombat.Arm(mode,combatEnabled,"manual")
        local reset=s.CastleResetRound~=""and f.CastleResetAcknowledged and f.CastleResetAcknowledged(mode,s.CastleResetRound)
        local accepted=travel and app.DungeonCombat.Matches(mode)or reset
        if reset then job.CastleResetReady=true end
        f.Enable(key,entryEnabled and(not pending or accepted))
        if pending and not accepted then
            job.State,job.Reason="Blocked","Source entry unconfirmed; no request repeated"
            if travel then awaiting={Mode=mode,Key=key}end
        end
        intent.Status="Auto Dungeon intent restored after teleport"
        intent.Sync(true);return true
    end
    function intent.Step()
        if not intent.Ready then return end
        if app.Continuation.VerifyArrivals then app.Continuation.VerifyArrivals()end
        if awaiting then
            if not app.DungeonCombat.Job.Enabled then awaiting=nil
            elseif app.DungeonCombat.Matches(awaiting.Mode)then f.Enable(awaiting.Key,true);awaiting=nil end
        end
        intent.Sync()
    end
    return intent
end

end
factories["dungeon/Modes"] = function(requireModule)
return function(env)
    local ctx,f,app,config=env.ctx,env.f,env.app,env.config
    local function mod(id)return f.Module(id)end
    local function request(...)return f.Request(...)end
    local resetAcks,startAcks,startingUntil={},{},{}
    local clock=ctx.clock or os.clock
    if ctx.bridge and ctx.connect then
        ctx.connect(ctx.bridge.ReferenceBridge("DUNGEON_EVENT"),function(packet)
            if type(packet)=="table"and(packet.Event=="CastleReset"or packet.Event=="CastleStart")then
                local mode=packet.Castle=="Heavenly"and"heavenly"or"castle"
                if packet.Event=="CastleReset"then resetAcks[mode]=(resetAcks[mode]or 0)+1
                else
                    startAcks[mode]=(startAcks[mode]or 0)+1
                    startingUntil[mode]=clock()+math.clamp(tonumber(packet.Duration)or 6,0,30)+1
                end
            end
        end)
    end
    local function captureEntry(job,id)
        if job.Pending then job.Pending.Travel=true end
        if ctx.captureEntry then ctx.captureEntry(id)end
    end
    function f.PartyMode(id)
        if id~="key" and f.Modes[id] and f.Modes[id].Frame=="KeyDungeon"then return "key"end
        return ({portal="dungeon",infernal="castle"})[id] or id
    end
    function f.CanGroup(id)
        local mode=f.PartyMode(id)
        local def=ctx.partyConfig and ctx.partyConfig.MODES and ctx.partyConfig.MODES[mode]
        if mode=="heavenly"then return ctx.rs and ctx.rs:GetAttribute("HeavenPartyEnabled")==true end
        return def and def.Action~=nil and (def.Max or 1)>1 or false
    end
    function f.Rewards(id)
        local mode=assert(f.Modes[id],"Unknown mode")
        local rewards=mode.Rewards
        if type(rewards)=="function" then local ok,result=pcall(rewards);if not ok then return nil,tostring(result) end;rewards=result end
        return type(rewards)=="table" and rewards or nil
    end
    function f.Owned(kind,id)
        if kind=="Items" then return f.Item(id)>0 end
        if kind=="Title" or kind=="Titles" then return f.Data("Titles",id)~=nil and f.Data("Titles",id)~=false end
        if ({Pets=true,Weapons=true,Relics=true,Acessorys=true,Mounts=true})[kind] then
            for key,item in pairs(f.Data("Inventory",kind) or {}) do if tostring(key)==id or type(item)=="table" and item.Name==id then return true end end
            return false
        end
        return nil
    end
    function f.ModeEligibility(id,selectedKey,paidCastleEntry)
        local entry=f.Modes[id]
        if not entry then return false,"Unknown mode" end
        local context={
            Int=function(v)return tostring(v)end,Rank=function(v)return tostring(v)end,
            Data=f.Data,Stat=function(name)return f.Data("GeneralStats",name)end,
            PlayerRank=function()return tonumber(f.Data("Rank")) or 0 end,ItemAmount=f.Item,
            ChosenKey=function()return selectedKey or config.Key~="" and config.Key or nil end,
            Keys=function()
                local list={};for key in pairs(mod("KeyDungeons") or {})do local amount=f.Item(key);if amount>0 then table.insert(list,{Name=key,Amount=amount})end end;return list
            end,
        }
        if type(entry.Require)=="function" then
            local ok,text,allowed,why=pcall(entry.Require,context)
            if not ok then return false,"Cannot verify mode requirements: "..tostring(text)end
            if allowed==false then return false,tostring(why or text or "Mode is locked")end
        end
        if ctx.modeCatalog and type(ctx.modeCatalog.Status)=="function" then
            local ok,state=pcall(ctx.modeCatalog.Status,entry,ctx.serverTime and ctx.serverTime() or workspace:GetServerTimeNow())
            if not ok or type(state)~="table" then return false,"Mode schedule is unavailable" end
            if not state.Open and not paidCastleEntry then return false,"Mode is closed; opens in "..tostring(state.Left or "unknown").." seconds" end
        end
        return true,"Requirements available"
    end
    function f.CastleResetAcknowledged(id,round)
        local mode=f.PartyMode(id);local castle=ctx.partyConfig.CASTLES and ctx.partyConfig.CASTLES[mode]
        local balance=mod("BalanceInfo");local every=balance and balance.CastleEvent and tonumber(balance.CastleEvent.OpenTime)
        local date=tonumber(ctx.rs:GetAttribute("DateTime"))
        if not castle or not every or every<=0 or not date then return false end
        local current=(castle.Prefix or"")..tostring(math.floor(date/every))
        round=round or current
        return round==current and f.Data("OtherData","CastleCompleted",round)==false
            and f.Data("OtherData","CastleResetSources",round)=="Gems"
    end
    function f.PartyRun(id)
        local mode=f.PartyMode(id)
        local def=ctx.partyConfig and ctx.partyConfig.MODES and ctx.partyConfig.MODES[mode]
        assert(def and (def.Action or def.Castle or mode=="ranktest" or mode=="hospital"),"This entry uses native mode controls")
        local profile="mode/"..(mode=="key" and id~="key" and id or mode)
        local settings=f.Setting(profile,{Limit=5,Checkpoint="",Difficulty="Easy",Level=1,AllowGroup=false,MinMembers=1,Key="",AutoFarm=true,NativeFloors=true,AutoReplay=false,ExitFloor=1000})
        local j=f.Register(profile,settings,function(job)
            if config.AutoParty then job.State,job.Reason="Waiting","Legacy party automation is active; disable it first";return end
            local selectedKey=settings.Key~="" and settings.Key or config.Key
            local entry=f.Modes[id]
            if mode=="key" and id~="key"then
                local allowed={};for _,choice in ipairs(entry.Keys or {})do allowed[choice.Item]=true end
                if not allowed[selectedKey] then
                    selectedKey=nil
                    if #(entry.Keys or {})==1 and f.Item(entry.Keys[1].Item)>0 then selectedKey=entry.Keys[1].Item end
                end
                assert(selectedKey,"Select an owned key for this mode")
            end
            local castle=ctx.partyConfig.CASTLES and ctx.partyConfig.CASTLES[mode]
            local inRun=ctx.rs:GetAttribute("Dungeon")==true
            if castle and(startingUntil[mode]or 0)>clock()then
                job.State,job.Reason,job.At="Waiting","Native castle restart countdown",clock()+.5;return
            end
            if job.CastleTravelAt and not inRun then
                assert(os.clock()-job.CastleTravelAt<45,"Castle travel unconfirmed; stop and re-enable to retry")
                job.State,job.Reason,job.At="Waiting","Waiting for castle travel acknowledgement",os.clock()+.5;return
            elseif inRun then job.CastleTravelAt=nil end
            local ownCastle=castle and inRun and(mode=="heavenly"and ctx.rs:GetAttribute("IsHeavenCastle")==true
                or mode=="castle"and ctx.rs:GetAttribute("IsCastle")==true and ctx.rs:GetAttribute("IsHeavenCastle")~=true)
            local maximum=castle and(tonumber(castle.Info and castle.Info.MaxFloor)or ctx.partyConfig.CASTLE_MAX_FLOOR or 1000)
            local floor=tonumber(ctx.rs:GetAttribute("CurrentRoom"))or 0
            local count=ownCastle and ctx.castleEnemyCount and ctx.castleEnemyCount()
            if not ownCastle or floor<maximum then job.FinalEnemiesSeen=false end
            if ownCastle and floor>=maximum and count and count>0 then job.FinalEnemiesSeen=true end
            local finished=ownCastle and(floor>maximum or floor==maximum and(ctx.castleCleared and ctx.castleCleared()or job.FinalEnemiesSeen and count==0))
            if finished and not settings.AutoReplay then
                job.State,job.Reason,job.At="Waiting","Castle complete; Auto Replay with Gems is off",os.clock()+.5;return
            end
            if inRun and not(finished and settings.AutoReplay)or ctx.player:GetAttribute("Teleporting")==true then
                job.State,job.Reason="Waiting","Already in a run / teleporting";job.At=os.clock()+.5;return
            end
            if not finished then
                local eligible,why=f.ModeEligibility(id,selectedKey,castle and f.CastleResetAcknowledged(id))
                if not eligible then job.State,job.Reason,job.At="Waiting",why,os.clock()+5;return end
            end
            for other,entry in pairs(ctx.partyConfig.MODES) do
                if other~=mode and entry.Action and ctx.party.GetRoom(entry.Action) then job.State,job.Reason="Blocked","Another party is active";return end
            end
            if castle then
                local balance=mod("BalanceInfo")
                local every=balance and balance.CastleEvent and tonumber(balance.CastleEvent.OpenTime)
                local date=tonumber(ctx.rs:GetAttribute("DateTime"))
                assert(every and every>0 and date,"Native castle round clock unavailable")
                local round=(castle.Prefix or"")..tostring(math.floor(date/every))
                local function completed()return f.Data("OtherData","CastleCompleted",round)==true end
                if job.AwaitCastleReset then
                    local pending=job.AwaitCastleReset
                    assert(pending.Round==round,"Castle round changed before reset acknowledgement; stop and re-enable to inspect")
                    if not completed()or(resetAcks[mode]or 0)>pending.Ack then job.CastleResetReady=true;job.LastCastleResetRound=round;job.AwaitCastleReset=nil end
                end
                if completed()and not job.CastleResetReady then
                    if not settings.AutoReplay then job.State,job.Reason="Waiting","Castle round complete; enable Auto Replay with Gems";job.At=os.clock()+2;return end
                    local rejoin=castle.Info and castle.Info.Rejoin
                    local data=ctx.gameData
                    assert(data and data.ToBigNum and rejoin and rejoin.Gems and rejoin.Mult and(not rejoin.Only or rejoin.Only=="Gems"),"Native Gems replay unavailable")
                    local price=data.ToBigNum(rejoin.Gems)*data.ToBigNum(rejoin.Mult)^data.ToBigNum(f.Data("GeneralStats",castle.Stat)or 0)
                    assert(data.HasCurrency("Gems",price),"Not enough Gems for castle replay")
                    job.AwaitCastleReset={Ack=resetAcks[mode]or 0,Round=round}
                    request(job,"CastleAction",{Action="BuyTicket",Type="Gems",Castle=castle.Request},function()
                        return tostring(completed())..":"..tostring(resetAcks[mode]or 0)
                    end)
                    return
                end
            end
            local solo=not def.Action or mode=="heavenly"and(not settings.AllowGroup or ctx.rs:GetAttribute("HeavenPartyEnabled")~=true)
            if solo then
                assert(f.Data("Passes","ShadowExchange")==true,"Remote entry requires Shadow Exchange; otherwise enter through the native portal")
                local event,payload
                if mode=="ranktest"then event,payload="DungeonAction",{Action="TestEnter"}
                elseif mode=="hospital"then event,payload="HLRaidAction",{Action="Join"}
                else
                    local castle=ctx.partyConfig.CASTLES and ctx.partyConfig.CASTLES[mode]
                    assert(castle,"Native castle definition unavailable")
                    event,payload="CastleAction",{Action="Join",Castle=castle.Request,Check=false}
                    local checkpoint=settings.Checkpoint
                    if checkpoint~="" and checkpoint~="1"then
                        payload.Check=true
                        if checkpoint=="Near"then
                            assert(ctx.release and ctx.release.IsOpen(ctx.partyConfig.CASTLE_NEAR),"Near-record checkpoint is not released")
                            payload.Floor="Near"
                        else
                            local floor=tonumber(checkpoint);local reached=tonumber(f.Data("GeneralStats",castle.Stat)) or 0
                            assert(floor and floor%1==0 and floor<=(tonumber(castle.Info and castle.Info.MaxFloor)or ctx.partyConfig.CASTLE_MAX_FLOOR or 1000) and floor<=reached and (floor%10==0 or floor%25==0),"Invalid or unearned castle checkpoint")
                            payload.Floor=floor
                        end
                    end
                end
                job.CastleResetReady=false
                if castle then job.CastleTravelAt=os.clock()end
                f.EntryIntent={Mode=id,At=os.time()}
                request(job,event,payload,function()return tostring(ctx.rs:GetAttribute("Dungeon"))..":"..tostring(ctx.rs:GetAttribute("CurrentRoom"))..":"..tostring(ctx.player:GetAttribute("Teleporting"))..":"..tostring(castle and(startAcks[mode]or 0)or ctx.castleEnemyCount and ctx.castleEnemyCount())end)
                if castle and f.CastleResetAcknowledged(id)then
                    local balance=mod("BalanceInfo")
                    local round=(castle.Prefix or "")..tostring(math.floor(ctx.rs:GetAttribute("DateTime")/balance.CastleEvent.OpenTime))
                    job.LastCastleResetRound=round
                    job.Pending.Recover=function()
                        if settings.AutoReplay and f.CastleResetAcknowledged(id,round)then job.CastleTravelAt=nil;return true end
                        return false
                    end
                end
                captureEntry(job,id)
                return
            end
            local room=ctx.party.GetRoom(def.Action)
            if not room then
                assert(f.Data("Passes","ShadowExchange")==true,"Remote entry requires Shadow Exchange; otherwise create the party at its native portal first")
                local create={Action="Create"}
                if mode=="key" then
                    local key=selectedKey;local keys=mod("KeyDungeons") or {};local info=keys[key]
                    assert(info and info.CantOpen~=true and f.Item(key)>0,"Select an owned, available dungeon key")
                    if info.Release~=nil then assert(ctx.release and ctx.release.IsOpen(info.Release),"This key is not released") end
                    if info.Season~=nil then assert(ctx.calendar and ctx.calendar.SeasonOpen(info.Season),"This key's season is closed") end
                    create={Action="SelectKey",Key=key}
                end
                request(job,def.Action,create,function() return f.Snapshot(ctx.party.GetRoom(def.Action)) end)
                return
            end
            assert(room.Leader==ctx.player.UserId,"Only your own party can be started")
            if mode=="key"then assert(room.DungeonKey==nil or room.DungeonKey==selectedKey,"The active party uses a different key")end
            assert(type(room.Members)=="table","Party member list unavailable")
            local maximum=entry and entry.Party and entry.Party.Max or def.Max or 10
            assert(settings.MinMembers<=maximum,"Minimum members exceeds this mode's party capacity")
            assert(settings.AllowGroup or #room.Members==1,"Enable group starts to start a party with other members")
            assert(#room.Members<=maximum,"Party exceeds the native mode's member limit")
            if #room.Members<settings.MinMembers then job.State,job.Reason="Waiting","Waiting for "..settings.MinMembers.." party members";job.At=os.clock()+2;return end
            if room.Locked then job.State,job.Reason="Waiting","Party is locked / starting";return end
            if mode=="dungeon" and f.Gates then
                local ready,reason=f.Gates.Ready(room)
                if not ready then job.State,job.Reason="Waiting",reason;job.At=os.clock()+1;return end
            end
            local payload={Action="Start",Dungeon=room.Leader}
            if mode=="trial" then
                local t=mod("TimeTrialInfo");assert(t and t.Difficulties[settings.Difficulty],"Select a supported Time Trial difficulty");payload.Diff=settings.Difficulty
            elseif mode=="desert" or mode=="infcastle" or mode=="labyrinth" then
                local wave=def.Wave or {};local checkpoint=tonumber(settings.Checkpoint)
                if checkpoint then
                    assert(wave.Stat and wave.Every,"Checkpoint contract unavailable")
                    assert(checkpoint%wave.Every==0,"Checkpoint must follow the mode's interval")
                    local reached=tonumber(f.Data("GeneralStats",wave.Stat)) or 0
                    assert(checkpoint<=reached,"Checkpoint exceeds your record")
                    payload.Check=tostring(checkpoint)
                end
            elseif mode=="rift" or mode=="gauntlet" then payload.Level=math.floor(settings.Level)
            elseif mode=="bossrush" then
                local valid=false
                for _,diff in ipairs(ctx.partyConfig.RUSH_DIFFS or {}) do if diff.Name==settings.Difficulty then valid=true end end
                assert(valid,"Select an available Boss Rush difficulty")
                payload.Diff=settings.Difficulty
            elseif mode=="heavenly" then
                assert(ctx.rs:GetAttribute("HeavenPartyEnabled")==true,"Heavenly party entry is disabled in this server")
                local check=settings.Checkpoint
                if check~="" then
                    if check~="Near" and check~="1" then
                        local n=tonumber(check);local record=tonumber(f.Data("GeneralStats","MaxHeavenFloor")) or 0
                        local castle=mod("CastleInfo");local max=castle and castle.Heavenly and castle.Heavenly.MaxFloor or 1000
                        assert(n and n<max and n<=record and (n%10==0 or n%25==0),"Invalid or unearned Heavenly checkpoint")
                    end
                    payload.Check=tostring(check)
                end
            end
            f.EntryIntent={Mode=id,At=os.time()}
            request(job,def.Action,payload,function() return f.Snapshot(ctx.party.GetRoom(def.Action))..":"..tostring(ctx.player:GetAttribute(def.Attr or "Teleporting")) end)
            captureEntry(job,id)
        end)
        j.Unlimited=true
        return settings,j,profile
    end

end

end
factories["dungeon/NativeAFK"] = function(requireModule)
-- Scoped use of native AFK settings; unrelated automatic spending is disabled
-- while castle floor progression is owned, then the prior settings are restored.
return function(ctx)
    local f,app=ctx.features,ctx.app
    local s=f.Setting("native/afk-owner",{Active=false,Restoring=false,Saved={},Desired={}})
    local controller={Settings=s,Status="Off"}
    local last,attempts={},{}
    local portal={Key="",At=0,Attempts=0}
    local function save()if ctx.save then ctx.save()end end
    local function release()
        if not s.Active or s.Restoring then return end
        s.Restoring=true;s.Desired=table.clone(s.Saved);last={};attempts={};save()
    end
    local function acquire()
        if s.Active and not s.Restoring then return end
        local rows=(f.Module("SettingsMenu")or{}).Rows or{}
        assert(rows.AfksSettings and rows.AfkCastle,"Native castle AFK settings unavailable")
        s.Saved={};s.Desired={}
        for id,row in pairs(rows)do
            if id:sub(1,3)=="Afk"and row.Kind=="Toggle"then
                s.Saved[id]=f.Data("Settings",id)==true;s.Desired[id]=false
            end
        end
        s.Saved.AfksSettings=f.Data("Settings","AfksSettings")==true
        s.Saved.AfkCastle=f.Data("Settings","AfkCastle")==true
        s.Desired.AfksSettings=true;s.Desired.AfkCastle=true
        s.Active=true;s.Restoring=false;last={};attempts={};portal={Key="",At=0,Attempts=0};save()
    end
    function controller.RetryPortal()portal={Key="",At=0,Attempts=0}end
    function controller.Options()
        local result={}
        for id,row in pairs((f.Module("SettingsMenu")or{}).Rows or{})do
            if id:sub(1,3)=="Afk"then
                table.insert(result,{Id=id,Title=row.Title or id,Desc=row.Desc or"",Kind=row.Kind,Order=row.Order or 0,
                    Value=f.Data("Settings",id)})
            end
        end
        table.sort(result,function(a,b)if a.Order~=b.Order then return a.Order<b.Order end;return a.Id<b.Id end)
        return result
    end
    function controller.Step()
        local mode=ctx.castleMode()
        local armed=app.DungeonCombat and app.DungeonCombat.Job.Enabled
        local settings=mode and app.Dungeon.Entry(mode)
        if mode and armed and settings and settings.NativeFloors~=false then acquire()else release()end
        if not s.Active then controller.Status="Off";return end
        local keys={}
        for id,value in pairs(s.Desired)do if f.Data("Settings",id)~=value then table.insert(keys,id)end end
        table.sort(keys,function(a,b)
            -- Apply OFF values before enabling the master; restore its OFF first.
            if s.Desired[a]~=s.Desired[b]then return s.Desired[a]==false end
            if a=="AfksSettings"then return not s.Desired[a]end
            if b=="AfksSettings"then return s.Desired[b]end
            return a<b
        end)
        if #keys==0 then
            if s.Restoring then s.Active=false;s.Restoring=false;s.Saved={};s.Desired={};save();controller.Status="Prior native AFK settings restored"
            else
                controller.Status="Native castle floor progression enabled"
                if ctx.complete and ctx.complete()then controller.Status="Castle complete; next-floor portal stopped";return end
                if ctx.enterPortal and ctx.floor then
                    local key=tostring(mode)..":"..tostring(ctx.floor())
                    if portal.Key~=key then portal={Key=key,At=0,Attempts=0}end
                    if portal.Attempts<3 and ctx.clock()-portal.At>=3 then
                        local sent,why=ctx.enterPortal(mode,portal.Attempts+1)
                        if sent then portal.At=ctx.clock();portal.Attempts+=1 end
                        if why then controller.Status=why end
                    end
                end
            end
            return
        end
        local id=keys[1];local now=ctx.clock()
        if last[id]and now-last[id]<2 then controller.Status="Waiting for native setting acknowledgement: "..id;return end
        if(attempts[id]or 0)>=3 then controller.Status="Native setting unconfirmed: "..id;return end
        last[id]=now;attempts[id]=(attempts[id]or 0)+1
        f.SetGameSetting(id,s.Desired[id]);controller.Status="Applying native setting: "..id
    end
    function controller.Destroy()
        if app.CleanupReason=="replace"then return end
        release()
        if s.Active then
            -- Persist restoration for the next client if shutdown interrupts it.
            if s.Desired.AfksSettings==false then pcall(f.SetGameSetting,"AfksSettings",false)end
            for id,value in pairs(s.Desired)do if id~="AfksSettings"then pcall(f.SetGameSetting,id,value)end end
        end
    end
    return controller
end

end
factories["dungeon/Profiles"] = function(requireModule)
-- UI-only profiles observed from the running reference; native aliases stay explicit.
local profiles={}
profiles.List={{["Id"]="portal",["NativeId"]="portal",["Name"]="Dungeon Portal",["Category"]="world",["Image"]="rbxassetid://70833886975599",["Kind"]="none",["Runes"]=true,["Cards"]=false,["Floors"]=false,["Keys"]={},["MaxMembers"]=5,["Line"]="A portal opens every 15 min. Clear the rooms, then beat the boss.",["Frame"]="Dungeon"},{["Id"]="ranktest",["NativeId"]="ranktest",["Name"]="Rank Test",["Category"]="world",["Image"]="rbxassetid://89894696028204",["Kind"]="none",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={},["MaxMembers"]=1,["Line"]="Clear the test dungeon on time to rank up.",["Frame"]="DungeonTest"},{["Id"]="key",["NativeId"]="key",["Name"]="Key Dungeon",["Category"]="world",["Image"]="rbxassetid://131631774543499",["Kind"]="key",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={},["MaxMembers"]=10,["Line"]="Special dungeons. Each one opens with its own island key.",["Frame"]="KeyDungeon"},{["Id"]="infernal",["NativeId"]="infernal",["Name"]="Infernal Castle",["Category"]="world",["Image"]="rbxassetid://117140527542250",["Kind"]="castle",["Runes"]=false,["Cards"]=false,["Floors"]=true,["Keys"]={},["MaxMembers"]=1,["Line"]="Climb 1000 floors. Checkpoints keep your progress.",["Frame"]="Castle"},{["Id"]="heavenly",["NativeId"]="heavenly",["Name"]="Heavenly Castle",["Category"]="world",["Image"]="rbxassetid://97525284441841",["Kind"]="castle",["Runes"]=false,["Cards"]=false,["Floors"]=true,["Keys"]={},["MaxMembers"]=1,["Line"]="The end game: climb the Regents' tower.",["Frame"]="HeavenCastle"},{["Id"]="infcastle",["NativeId"]="infcastle",["Name"]="Infinite Castle",["Category"]="world",["Image"]="rbxassetid://77630309640677",["Kind"]="wave",["Runes"]=false,["Cards"]=false,["Floors"]=true,["Keys"]={},["MaxMembers"]=6,["Line"]="Endless waves walk to your portal. Keep it alive with your party.",["Frame"]="InfiniteCastle"},{["Id"]="desert",["NativeId"]="desert",["Name"]="Infinite Desert",["Category"]="world",["Image"]="rbxassetid://122260298667328",["Kind"]="wave",["Runes"]=false,["Cards"]=false,["Floors"]=true,["Keys"]={},["MaxMembers"]=6,["Line"]="Endless desert waves. How far can your party go?",["Frame"]="InfiniteMode"},{["Id"]="labyrinth",["NativeId"]="labyrinth",["Name"]="Infinite Labyrinth",["Category"]="world",["Image"]="rbxassetid://70939308775451",["Kind"]="wave",["Runes"]=false,["Cards"]=false,["Floors"]=true,["Keys"]={},["MaxMembers"]=6,["Line"]="Waves run through the maze to your portal.",["Frame"]="InfiniteLabyrinth"},{["Id"]="bossrush",["NativeId"]="bossrush",["Name"]="Boss Rush",["Category"]="world",["Image"]="rbxassetid://83358334865248",["Kind"]="difficulty",["Runes"]=false,["Cards"]=false,["Floors"]=true,["Keys"]={},["MaxMembers"]=6,["Line"]="100 waves, one boss each. Beat them all in 20 min.",["Frame"]="BossRush"},{["Id"]="trial",["NativeId"]="trial",["Name"]="Time Trial",["Category"]="world",["Image"]="rbxassetid://91969389535071",["Kind"]="difficulty",["Runes"]=false,["Cards"]=true,["Floors"]=false,["Keys"]={},["MaxMembers"]=6,["Line"]="50 rooms against the clock. Pick a card between rooms.",["Frame"]="TimeTrial"},{["Id"]="gauntlet",["NativeId"]="gauntlet",["Name"]="Monarch's Gauntlet",["Category"]="world",["Image"]="rbxassetid://122359828727859",["Kind"]="gauntlet",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={},["MaxMembers"]=4,["Line"]="7 rooms, 6 min, a power per room.",["Frame"]="Gauntlet"},{["Id"]="rift",["NativeId"]="rift",["Name"]="Island Rifts",["Category"]="world",["Image"]="rbxassetid://83358334865248",["Kind"]="rift",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={},["MaxMembers"]=6,["Line"]="Open the Rift of the island you stand on. Each level is stronger.",["Frame"]="IslandRift"},{["Id"]="hospital",["NativeId"]="hospital",["Name"]="Ancient Hospital",["Category"]="events",["Image"]="rbxassetid://99851847912887",["Kind"]="none",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={},["MaxMembers"]=1,["Line"]="A haunted dungeon. Free while its portal is open.",["Frame"]="HLRaid"},{["Id"]="trickortreat",["NativeId"]="trickortreat",["Name"]="Trick or Treat Gate",["Category"]="events",["Image"]="rbxassetid://86014405597418",["Kind"]="trick",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={{["Item"]="TrickOrTreatKey",["Text"]="Normal"}},["MaxMembers"]=10,["Line"]="Pick Treat or Trick between rooms. The pass is never used up.",["Frame"]="KeyDungeon"},{["Id"]="manor",["NativeId"]="manor",["Name"]="Bloodmoon Manor",["Category"]="events",["Image"]="rbxassetid://110008247736801",["Kind"]="key",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={{["Item"]="BloodmoonPass",["Text"]="Normal"},{["Item"]="BloodmoonHardPass",["Text"]="Hard"},{["Item"]="BloodmoonNightmarePass",["Text"]="Nightmare"}},["MaxMembers"]=10,["Line"]="40 doors. Hide when the Countess hunts you.",["Frame"]="KeyDungeon"},{["Id"]="architect",["NativeId"]="architect",["Name"]="Architect Dungeon",["Category"]="events",["Image"]="rbxassetid://140366077080927",["Kind"]="key",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={{["Item"]="ArchitectSigil",["Text"]="Normal"}},["MaxMembers"]=10,["Line"]="The Second Awakening. The Statue's rules become the fight.",["Frame"]="KeyDungeon"},{["Id"]="dragon",["NativeId"]="dragon",["Name"]="The Dragon Monarch",["Category"]="events",["Image"]="rbxassetid://135009307685960",["Kind"]="key",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={{["Item"]="DragonSeal",["Text"]="Normal"},{["Item"]="DragonSealHard",["Text"]="Hard"},{["Item"]="DragonSealNightmare",["Text"]="Nightmare"},{["Item"]="DragonSealDestruction",["Text"]="Destruction"}},["MaxMembers"]=10,["Line"]="The final raid: the Monarchs return, then Antares.",["Frame"]="KeyDungeon"},{["Id"]="blizzardtrial",["NativeId"]="blizzardtrial",["Name"]="Blizzard Trial",["Category"]="events",["Image"]="rbxassetid://119627832285595",["Kind"]="none",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={},["MaxMembers"]=4,["Line"]="Win to climb. Frozen foes, Jack Frost, a harder storm each level.",["Frame"]="BlizzardTrial"},{["Id"]="eclipse",["NativeId"]="eclipse",["Name"]="The Eclipse Court",["Category"]="events",["Image"]="rbxassetid://87785093889327",["Kind"]="key",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={{["Item"]="EclipseSigil",["Text"]="Normal"},{["Item"]="EclipseSigilHard",["Text"]="Hard"},{["Item"]="EclipseSigilNightmare",["Text"]="Nightmare"}},["MaxMembers"]=4,["Line"]="The Black Sun's court: 3 Heralds, then its Sovereign.",["Frame"]="KeyDungeon"},{["Id"]="giftrush",["NativeId"]="giftrush",["Name"]="Gift Rush",["Category"]="events",["Image"]="rbxassetid://120798297477653",["Kind"]="none",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={},["MaxMembers"]=4,["Line"]="Quick and easy: about 90 s. Festive foes and a Gingerbread Titan.",["Frame"]="GiftRush"},{["Id"]="halloween",["NativeId"]="hlraid",["Name"]="Halloween Raid",["Category"]="events",["Image"]="rbxassetid://122359828727859",["Kind"]="key",["Runes"]=false,["Cards"]=false,["Floors"]=false,["Keys"]={{["Item"]="HLKeyRaid",["Text"]="Normal"},{["Item"]="HLKeyRaidHard",["Text"]="Hard"},{["Item"]="HLKeyRaidNightmare",["Text"]="Nightmare"}},["MaxMembers"]=10,["Line"]="16 cursed rooms and 6 bosses. Every hit costs the team time.",["Frame"]="KeyDungeon"}}
profiles.ById={}
for _,entry in ipairs(profiles.List)do profiles.ById[entry.Id]=entry end
function profiles.Get(id)
    if id=="hlraid"then id="halloween"end
    return profiles.ById[id]
end
function profiles.Filter(category)
    local list={}
    for _,entry in ipairs(profiles.List)do if not category or entry.Category==category then table.insert(list,entry)end end
    return list
end
return profiles

end
factories["dungeon/Runs"] = function(requireModule)
-- Run decisions use the same server-issued offers as the native client.
return function(ctx)
    local app,f=ctx.app,ctx.features
    local run={Trial=nil,Gauntlet=nil,Restart=nil,WaveRestart=nil,Sequence=0,TakenPacts={},Connections={},Settings={}}
    local function now()return ctx.clock and ctx.clock() or os.clock() end
    local function serverNow()return ctx.serverTime and ctx.serverTime() or workspace:GetServerTimeNow() end
    local function job(id,defaults)
        local settings=f.Setting(id,defaults)
        local j=f.Register(id,settings,function()end);j.External=true
        return j,settings
    end
    run.TrialJob,run.Settings.Trial=job("run/trialcards",{Order={},CurseOrder={},Disabled={},DisabledCurses={},Preferred={},PreferredCurses={},AvoidCurses=false,Fallback=true,Delay=0,NPCDelay=0,Limit=100})
    run.GauntletJob,run.Settings.Gauntlet=job("run/gauntletcards",{Order={},Disabled={},Fallback=true,Delay=.5,Limit=100})
    run.PactJob,run.Settings.Pacts=job("run/gauntletpacts",{Allowed={},Delay=.5,Limit=20})
    run.ReplayJob,run.Settings.Replay=job("run/replay",{Trial="Off",Dungeon="Off",Raid="Off",Gauntlet="Off",NextLevel=false,Delay=1,Limit=20})
    run.ExitJob,run.Settings.Exit=job("run/exit",{Floor=1000,Limit=1,Castle=""})
    local function ready(j)
        if app.Destroyed or not j.Enabled then return false end
        if j.Pending then
            local ok,value=pcall(j.Pending.Read)
            if not ok then j.Enabled,j.State,j.Reason=false,"Error",tostring(value);return false end
            if value==j.Pending.Before then
                if now()-j.Pending.At>15 then j.Enabled,j.State,j.Reason=false,"Blocked","No decision acknowledgement; stopped" end
                return false
            end
            j.Pending=nil
        end
        if not j.Unlimited and j.Used>=j.Settings.Limit then j.Enabled,j.State,j.Reason=false,"Complete","Session decision limit reached";return false end
        return now()>=(j.At or 0)
    end
    local function sent(j,event,payload,read)
        j.Used+=1;f.Requests+=1
        j.Pending={Before=read(),Read=read,At=now()}
        j.State,j.Reason,j.At="Waiting","Decision acknowledgement",now()+.3
        ctx.fire(event,payload)
    end
    local function voters(packet)
        return type(packet.Voters)=="table" and table.find(packet.Voters,ctx.player.UserId)~=nil
    end
    local function signature(p)
        local parts={tostring(p.Mode),tostring(p.Kind),tostring(p.Room),tostring(p.OfferId)}
        for i,c in ipairs(p.Choices or {}) do
            local b=c.Buff or c
            table.insert(parts,i..":"..tostring(b.Key or b.Id or b.Name)..":"..tostring(b.Tier or b.Rarity))
        end
        return table.concat(parts,"|")
    end
    local function offer(packet,gauntlet)
        local sig=signature(packet);local previous=gauntlet and run.Gauntlet or packet.Kind=="Restart" and run.Restart or run.Trial
        if previous and not previous.Done and previous.Signature==sig then return previous end
        if previous then previous.Done=true end
        run.Sequence+=1
        local o={Packet=packet,Signature=sig,Sequence=run.Sequence,At=now(),Done=false,Sent=false,Ready=packet.AwaitingReady~=true}
        local ttl=gauntlet and tonumber(packet.Deadline) and packet.Deadline-serverNow() or tonumber(packet.Time) or 15
        o.Deadline=now()+(packet.AwaitingReady==true and 30 or math.clamp(ttl,0,120))
        if gauntlet then run.Gauntlet=o elseif packet.Kind=="Restart" then run.Restart=o else run.Trial=o end
        return o
    end
    function run.OnPacket(channel,p)
        if app.Destroyed or type(p)~="table" then return end
        if channel=="TRIAL_EVENT" then
            if p.Event=="ShowBuffSelection" and type(p.Choices)=="table" and #p.Choices<=16 then offer(p,false)
            elseif p.Event=="BuffChosen" or p.Event=="CloseBuffSelection" then
                if run.Trial then run.Trial.Done=true end;if run.Restart then run.Restart.Done=true end
            elseif p.Event=="VoteRefused" then
                local j=run.Restart and not run.Restart.Done and run.ReplayJob or run.TrialJob
                if j.Pending then j.Enabled,j.State,j.Reason=false,"Blocked","The server refused the vote" end
            end
        elseif channel=="GAUNTLET" then
            if p.Event=="Offer" and type(p.Choices)=="table" and #p.Choices<=16 then offer(p,true)
            elseif p.Event=="OfferStarted" and run.Gauntlet and run.Gauntlet.Packet.OfferId==p.OfferId then
                run.Gauntlet.Ready=true
                if tonumber(p.Deadline) then run.Gauntlet.Deadline=now()+math.clamp(p.Deadline-serverNow(),0,120) end
            elseif p.Event=="Picked" or p.Event=="CloseOffer" or p.Event=="Skipped" then
                if run.Gauntlet then run.Gauntlet.Done=true end
            elseif p.Event=="PactTaken" and type(p.Key)=="string" then run.TakenPacts[p.Key]=true
            elseif p.Event=="ResetInfinite" then
                run.WaveRestart={Packet=p,At=now(),Done=false,Sent=false,Deadline=now()+30}
            elseif p.Event=="Reseted" or p.Event=="ResetInfiniteEnd" then
                if run.WaveRestart then run.WaveRestart.Done=true end;table.clear(run.TakenPacts)
            elseif p.Event=="Result" then
                if run.Gauntlet then run.Gauntlet.Done=true end
            end
        end
    end
    local function live(o)
        return o and not o.Done and now()<o.Deadline
    end
    local function identify(value,defs)
        if type(value)~="table" then return nil end
        if value.Key or value.Id then return tostring(value.Key or value.Id) end
        for id,info in pairs(defs) do if info.Name==value.Name then return tostring(id) end end
        return value.Name and tostring(value.Name) or nil
    end
    function run.Definitions(kind)
        local out={}
        if kind=="Gauntlet" or kind=="Pacts" then
            local m=f.Module("GauntletInfo") or {};return kind=="Pacts" and (m.PACTS or {}) or (m.POWERS or {})
        end
        local m=f.Module("TimeTrialBuffs") or {}
        for _,list in pairs(m[kind=="Curses" and "Curses" or "Buffs"] or {}) do
            for _,info in pairs(type(list)=="table" and list or {}) do if type(info)=="table" and info.Id then
                local row=table.clone(info)
                local function value(v)
                    if type(v)~="number"then return tostring(v)end
                    local display=tostring(info.Display or"")
                    if display=="percent_0to1"then return string.format("%g%%",v*100)end
                    if display=="percent_raw"then return string.format("%g%%",v)end
                    if display=="mult"then return string.format("×%g",v)end
                    return string.format("%g",v)..(display=="seconds"and"s"or"")
                end
                local detail=info.PenaltyText or info.Text or info.Desc or""
                if info.Min~=nil then detail=detail.." · "..value(info.Min)..(info.Max~=info.Min and(" to "..value(info.Max))or"")end
                row.Text=detail.." · "..tostring(info.Tier or"")
                row.PenaltyText=nil
                out[info.Id]=row
            end end
        end
        return out
    end
    function run.Choose(choices,settings,gauntlet)
        local defs=run.Definitions(gauntlet and "Gauntlet" or "Buffs");local curses=run.Definitions("Curses")
        local best,bestScore=nil,nil
        local function before(a,b)
            if not b then return true end
            for i=1,#a do if a[i]~=b[i]then return a[i]<b[i]end end
            return false
        end
        local rarity={Common=1,Uncommon=2,Rare=3,Advanced=4,Epic=5,Legendary=6,Mythical=7,Secret=8,Monarch=9}
        for index,c in ipairs(choices) do
            local b=c.Buff or c;local id=identify(b,defs)
            local curseId=c.Curse and identify(c.Curse,curses)
            if b.Locked~=true and not settings.Disabled[id or ""] and (not c.Curse or not settings.AvoidCurses) and not (curseId and (settings.DisabledCurses or {})[curseId]) then
                local priority=table.find(settings.Order,id)
                if priority or(settings.Preferred or{})[id or""]or settings.Fallback then
                    local score={c.Curse and 1 or 0,c.Curse and((settings.PreferredCurses or{})[curseId or""]and 0 or 1)or 0,
                        c.Curse and(table.find(settings.CurseOrder or{},curseId)or 10000)or 0,
                        (settings.Preferred or{})[id or""]and 0 or 1,priority or 10000,-(rarity[b.Tier or b.Rarity]or 0),index}
                    if before(score,bestScore)then best,bestScore=index,score end
                end
            end
        end
        return best
    end
    local function cards(j,s,o,gauntlet)
        if not ready(j) then return end
        if not live(o) or o.Sent then j.State,j.Reason="Waiting","No new card offer";return end
        if now()-o.At<s.Delay then return end
        if not gauntlet and not voters(o.Packet) then j.State,j.Reason="Blocked","You are not a voter for this offer";return end
        if gauntlet and not o.Ready then
            if not o.ReadySent and o.Packet.OfferId~=nil then o.ReadySent=true;ctx.fire("GauntletAction",{Action="OfferReady",OfferId=o.Packet.OfferId});f.Requests+=1 end
            j.State,j.Reason="Waiting","Offer readiness acknowledgement";return
        end
        if gauntlet and run.PactJob.Enabled and o.Packet.Pact and run.Settings.Pacts.Allowed[o.Packet.Pact.Key] and not run.TakenPacts[o.Packet.Pact.Key] then
            j.State,j.Reason="Waiting","Selected pact decision";return
        end
        local index=run.Choose(o.Packet.Choices,s,gauntlet)
        if not index then j.State,j.Reason="Blocked","No allowed card matches your preferences";return end
        o.Sent=true
        sent(j,gauntlet and "GauntletAction" or "TimeTrialAction",{Action=gauntlet and "Pick" or "SelectBuff",Index=index},function()return tostring(o.Done) end)
    end
    local function pacts()
        local j,s,o=run.PactJob,run.Settings.Pacts,run.Gauntlet
        if not ready(j) then return end
        if not live(o) or o.Sent or not o.Ready or not o.Packet.Pact then j.State,j.Reason="Waiting","No eligible pact offer";return end
        local key=o.Packet.Pact.Key
        if not s.Allowed[key] or run.TakenPacts[key] or o.PactSent then j.State,j.Reason="Waiting","Pact is unselected or already processed";return end
        if now()-o.At<s.Delay then return end
        o.PactSent=true
        sent(j,"GauntletAction",{Action="Pact",Accept=true},function()return tostring(run.TakenPacts[key]==true) end)
    end
    local function replay()
        local j,s=run.ReplayJob,run.Settings.Replay
        if not ready(j) then return end
        local o=run.Restart
        if live(o) and not o.Sent and now()-o.At>=s.Delay then
            local mode=o.Packet.Mode=="Dungeon" and "Dungeon" or o.Packet.Mode=="Raid" and "Raid" or "Trial"
            local choice=s[mode]
            if mode=="Trial"and choice=="Again"then
                local schedule=(f.Module("TimeTrialInfo")or{}).Schedule or{}
                local every,open=tonumber(schedule.Every),tonumber(schedule.Open)
                local closed=every and open and every>0 and serverNow()%(every*60)>=open*60
                local full=app.TicketRefill and app.TicketRefill.Target()and f.Item("Ticket")>=app.TicketRefill.Target()
                if closed or full then choice="Leave"end
            end
            if choice~="Again" and choice~="Leave" then j.State,j.Reason="Waiting",mode.." replay rule is off";return end
            if not voters(o.Packet) then j.State,j.Reason="Blocked","You are not a replay voter";return end
            local index=choice=="Again" and 1 or 2
            if not o.Packet.Choices[index] then j.State,j.Reason="Blocked","The offered replay options changed";return end
            o.Sent=true
            local event=mode=="Dungeon" and "DungeonAction" or mode=="Raid" and "RaidAction" or "TimeTrialAction"
            local action=mode=="Dungeon" and "RunAgain" or mode=="Raid" and "Vote" or "SelectBuff"
            sent(j,event,{Action=action,Index=index},function()return tostring(o.Done) end)
            return
        end
        local wave=run.WaveRestart
        if live(wave) and not wave.Sent and now()-wave.At>=s.Delay then
            if s.Gauntlet~="Again" then j.State,j.Reason="Waiting","Gauntlet replay is off";return end
            local level=s.NextLevel and tonumber(wave.Packet.Next) or tonumber(wave.Packet.Level)
            assert(level and level>=1 and level<=math.max(tonumber(wave.Packet.MaxLevel) or level,tonumber(wave.Packet.Next) or level),"No valid offered Gauntlet replay level")
            wave.Sent=true
            sent(j,"GauntletAction",{Action="Reset",Check=math.floor(level)},function()return tostring(wave.Done) end)
            return
        end
        j.State,j.Reason="Waiting","No new replay offer"
    end
    local function exitRule()
        local j,s=run.ExitJob,run.Settings.Exit
        if not ready(j) then return end
        if ctx.rs:GetAttribute("IsCastle")~=true then j.State,j.Reason="Waiting","Not in a castle";return end
        local id=ctx.rs:GetAttribute("IsHeavenCastle")==true and "heavenly"or "infernal"
        if s.Castle~=id then j.State,j.Reason="Waiting","Exit rule is not enabled for this castle";return end
        local settings=app.Dungeon and app.Dungeon.Entry(id)
        if not settings then j.State,j.Reason="Blocked","Castle settings unavailable";return end
        if settings.AutoReplay then j.State,j.Reason="Waiting","Inside Gems replay has priority over floor exit";return end
        local threshold=tonumber(settings.ExitFloor)or tonumber(s.Floor)
        if not threshold or threshold<1 or threshold>1000 or threshold%1~=0 then j.State,j.Reason="Blocked","Invalid castle exit floor";return end
        local floor=tonumber(ctx.rs:GetAttribute("CurrentRoom"))
        if not floor or floor<threshold then j.State,j.Reason="Waiting","Floor threshold not reached";return end
        j.Used+=1;j.Enabled=false;j.State,j.Reason="Submitted","Returning to the main place";f.Requests+=1
        app.SetFarm(false,"Exit-floor rule")
        ctx.teleport:Teleport(131604490933694,ctx.player)
    end
    local function exitReady()
        if ctx.rs:GetAttribute("IsCastle")~=true then return false end
        local id=ctx.rs:GetAttribute("IsHeavenCastle")==true and "heavenly"or "infernal"
        if run.Settings.Exit.Castle~=id then return false end
        local settings=app.Dungeon and app.Dungeon.Entry(id)
        if not settings or settings.AutoReplay then return false end
        local threshold=tonumber(settings.ExitFloor)or tonumber(run.Settings.Exit.Floor)
        return threshold~=nil and threshold>=1 and threshold<=1000 and threshold%1==0
            and(tonumber(ctx.rs:GetAttribute("CurrentRoom"))or 0)>=threshold
    end
    local operations={
        {run.PactJob,pacts,function()local o=run.Gauntlet;local key=o and o.Packet.Pact and o.Packet.Pact.Key;return live(o) and not o.Sent and o.Ready and key~=nil and run.Settings.Pacts.Allowed[key] and not run.TakenPacts[key] and not o.PactSent end},
        {run.TrialJob,function()cards(run.TrialJob,run.Settings.Trial,run.Trial,false)end,function()return live(run.Trial) and not run.Trial.Sent end},
        {run.GauntletJob,function()cards(run.GauntletJob,run.Settings.Gauntlet,run.Gauntlet,true)end,function()return live(run.Gauntlet) and not run.Gauntlet.Sent end},
        {run.ReplayJob,replay,function()return live(run.Restart) and not run.Restart.Sent or live(run.WaveRestart) and not run.WaveRestart.Sent end},
        {run.ExitJob,exitRule,exitReady},
    }
    for _,operation in ipairs(operations)do
        operation[1].External=false
        operation[1].Ready=operation[3]
        operation[1].Step=function(job)operation[2]();if not job.Pending then job.At=now()+.25 end end
    end
    -- Retained API delegates to the single scheduler; no competing run worker.
    function run.Step()return f.Step()end
    if ctx.bridge and ctx.connect then
        for _,name in ipairs({"TRIAL_EVENT","GAUNTLET"}) do
            local ok,err=pcall(function()ctx.connect(ctx.bridge.ReferenceBridge(name),function(p)run.OnPacket(name,p)end)end)
            if not ok then run.ConnectionError=tostring(err) end
        end
    end
    return run
end

end
factories["dungeon/View"] = function(requireModule)
-- View model: observed reference routes, explicit native aliases and earned options.
return function(ctx)
    local f,app=ctx.features,ctx.app
    local profiles=ctx.requireModule("dungeon/Profiles")
    local view={Profiles=profiles}
    view.Settings=f.Setting("dungeon/dashboard",{Mode="portal",Category="world"})
    if not profiles.Get(view.Settings.Mode)then view.Settings.Mode="portal"end
    function view.Profile(id)return assert(profiles.Get(id or view.Settings.Mode),"Unknown dungeon selection")end
    function view.Select(id)
        local profile=view.Profile(id)
        local _,_,selected=view.Entry(profile.Id)
        for key,job in pairs(f.Jobs)do if key~=selected and key:sub(1,5)=="mode/"and job.Enabled then f.Enable(key,false)end end
        view.Settings.Mode=profile.Id
        if app.DungeonCombat and app.DungeonCombat.Settings.Mode~=profile.NativeId then
            app.DungeonCombat.Arm(app.DungeonCombat.Settings.Mode,false)
        end
        app.Config.Mode=f.PartyMode(profile.NativeId);app.Config.AutoParty=false
    end
    function view.Entry(id)
        local profile=view.Profile(id)
        local ok,settings,job,key=pcall(f.PartyRun,profile.NativeId)
        if ok then return settings,job,key end
        return nil,nil,nil,tostring(settings)
    end
    function view.Enable(id,value,owner)
        local settings,job,key,reason=view.Entry(id)
        assert(job,reason or"Entry is unavailable")
        if not value and not owner and app.DungeonCombat and app.DungeonCombat.Settings.Owner=="farm/limitbreaker"then
            f.Enable("farm/limitbreaker",false)
        end
        if value and app.DungeonCombat and settings.AutoFarm~=false then
            assert(app.Actions.PrepareContinuation,"Dungeon continuation unavailable")
            app.Actions.PrepareContinuation()
        end
        view.Select(id)
        for other,j in pairs(f.Jobs)do if other~=key and other:sub(1,5)=="mode/"and j.Enabled then f.Enable(other,false)end end
        if value then
            assert(not job.Enabled or not job.Pending,"Wait for the pending dungeon action before re-enabling")
            job.CastleTravelAt=nil;job.AwaitCastleReset=nil;job.CastleResetReady=nil;job.LastCastleResetRound=nil;job.FinalEnemiesSeen=nil
        end
        f.Enable(key,value)
        if app.DungeonCombat then app.DungeonCombat.Arm(view.Profile(id).NativeId,value and settings.AutoFarm~=false,owner)end
        if value then job.At=(ctx.clock and ctx.clock()or os.clock())+(id=="trial"and app.Runs and((app.Runs.Settings.Trial or{}).NPCDelay or 0)or 5)end
        if app.DungeonIntent then app.DungeonIntent.Sync()end
    end
    function view.CastleExitEnabled(id)
        local exit=app.Runs and app.Runs.ExitJob
        return exit and exit.Enabled and app.Runs.Settings.Exit.Castle==id or false
    end
    function view.SetCastleReplay(id,value)
        assert(view.Profile(id).Kind=="castle","Gems replay requires a castle")
        local settings,job=view.Entry(id)
        settings.AutoReplay=value==true
        if value then
            local exit=app.Runs and app.Runs.Settings.Exit
            if exit and(exit.Castle==""or exit.Castle==id)then f.Enable("run/exit",false)end
            job.Unlimited=true;if not job.Enabled then view.Enable(id,true)end
        end
    end
    function view.SetCastleExit(id,value)
        assert(view.Profile(id).Kind=="castle","Floor exit requires a castle")
        local settings=view.Entry(id)
        if value then
            assert(not settings.AutoReplay,"Turn off Auto Replay with Gems before enabling a floor exit")
            app.Runs.Settings.Exit.Castle=id
            app.Runs.Settings.Exit.Floor=settings.ExitFloor or 1000
            f.Enable("run/exit",true)
        elseif view.CastleExitEnabled(id)then f.Enable("run/exit",false)end
    end
    function view.Keys(id)
        local profile=view.Profile(id)
        local native=f.Modes[profile.NativeId]or{}
        local result={}
        local list=native.Keys or profile.Keys
        if profile.Id=="key"then
            for key,info in pairs(f.Module("KeyDungeons")or{})do
                if type(info)=="table"and info.CantOpen~=true then table.insert(result,{id=key,label=(info.Name or key).." · owned "..f.Item(key)})end
            end
            table.sort(result,function(a,b)return a.label<b.label end)
        else
            for _,entry in ipairs(list or{})do table.insert(result,{id=entry.Item,label=(entry.Text or entry.Item).." · owned "..f.Item(entry.Item)})end
        end
        return result
    end
    function view.Checkpoints(id)
        local profile=view.Profile(id);local mode=f.PartyMode(profile.NativeId)
        local def=ctx.partyConfig and ctx.partyConfig.MODES and ctx.partyConfig.MODES[mode]or{}
        local options={{id="",label="Start from the beginning"}}
        if profile.Kind=="wave"then
            local wave=def.Wave or{}
            local step=tonumber(wave.Every)
            if not step or step<1 or not wave.Stat then return options end
            local record=tonumber(f.Data("GeneralStats",wave.Stat))or 0
            local maximum=math.min(record,tonumber(wave.MaxCheck)or 10000,10000)
            for number=step,maximum,step do table.insert(options,{id=tostring(number),label=(profile.Id=="infcastle"and"Floor "or"Wave ")..number})end
        elseif profile.Kind=="castle"then
            table.insert(options,{id="1",label="Floor 1"})
            table.insert(options,{id="Near",label="Near current record"})
            local castle=ctx.partyConfig and ctx.partyConfig.CASTLES and ctx.partyConfig.CASTLES[mode]or{}
            local record=tonumber(f.Data("GeneralStats",castle.Stat or(mode=="heavenly"and"MaxHeavenFloor"or"MaxCastleFloor")))or 0
            local maximum=tonumber(castle.Info and castle.Info.MaxFloor)or tonumber(ctx.partyConfig and ctx.partyConfig.CASTLE_MAX_FLOOR)or 1000
            local settings=view.Entry(profile.Id)
            if mode=="heavenly"and settings and settings.AllowGroup then maximum-=1 end
            for floor=10,math.min(record,maximum)do if floor%10==0 or floor%25==0 then table.insert(options,{id=tostring(floor),label="Floor "..floor})end end
        end
        return options
    end
    function view.Difficulties(id)
        local profile=view.Profile(id);local result={}
        if profile.Id=="trial"then
            local module=f.Module("TimeTrialInfo")or{}
            for _,name in ipairs(module.Order or{})do table.insert(result,{id=name,label=name})end
        elseif profile.Id=="bossrush"then
            for _,diff in ipairs(ctx.partyConfig and ctx.partyConfig.RUSH_DIFFS or{})do table.insert(result,{id=diff.Name,label=diff.Name})end
        end
        return result
    end
    function view.ReplayKind(id)
        local profile=view.Profile(id)
        if profile.Id=="portal"then return"Dungeon"end
        if profile.Id=="trial"then return"Trial"end
        if profile.Id=="gauntlet"then return"Gauntlet"end
        if profile.Frame=="KeyDungeon"then return"Raid"end
    end
    function view.SetReplay(id,value)
        local kind=assert(view.ReplayKind(id),"Replay control is unavailable for this mode")
        assert(value=="Off"or value=="Again"or value=="Leave"and kind~="Gauntlet","Unsupported replay policy")
        app.Runs.Settings.Replay[kind]=value
        local enabled=false
        for _,name in ipairs({"Dungeon","Trial","Raid","Gauntlet"})do if app.Runs.Settings.Replay[name]~="Off"then enabled=true end end
        f.Enable("run/replay",enabled)
    end
    function view.Status(id)
        local profile=view.Profile(id)
        if not f.Modes[profile.NativeId]then return"Native mode definition unavailable"end
        local settings,job,_,reason=view.Entry(profile.Id)
        if not job then return reason or"Native entry required"end
        if job.Reason=="Castle complete; Auto Replay with Gems is off"then return f.State(job.Id)end
        if settings.AutoReplay and(job.Pending or job.State=="Blocked"or job.State=="Error")then return f.State(job.Id)end
        local combat=app.DungeonCombat
        if combat and combat.Job.Enabled and combat.Settings.Mode==profile.NativeId then
            if combat.Matches and not combat.Matches(profile.NativeId)then return f.State(job.Id)end
            return combat.Status and combat.Status()or f.State(combat.Job.Id)
        end
        return f.State(job.Id)
    end
    function view.ActivityDefinitions()
        local result={["farm/worker"]={Name="Normal Farm"},["progress/rebirth"]={Name="Auto Rebirth"},["progress/stats"]={Name="Attribute distribution"}}
        for _,profile in ipairs(profiles.List)do
            local _,job,key=view.Entry(profile.Id)
            if job then result[key]={Name=profile.Name,Text="Mode entry · "..profile.NativeId}end
        end
        for id in pairs(f.Jobs)do if not result[id]then result[id]={Name=id,Text="Registered feature job"}end end
        return result
    end
    return view
end

end
factories["farm/LimitBreaker"] = function(requireModule)
return function(ctx)
    local app,f,planner=ctx.app,ctx.features,ctx.planner
    local limit={ActiveMode=nil}
    local s=f.Setting("farm/limitbreaker",{Limit=1000,Daily=true,Weekly=true,AutoClaim=true,AutoTravel=true,ResetWithTickets=false,
        FixedIsland=false,Island="",Strategy="DailyFirst",ResetInterval=0,CompletionDelay=0,
        LowTickets="Wait",RefillBelow=60,RefillDifficulty="Easy",RefillTeam="",ReturnTeam=""})
    limit.Settings=s
    local readyAt,lastReset={},{}
    function limit.Rows()
        if f.ObserveQuest then
            for _,category in ipairs({"Daily","Weekly"})do
                for id,q in pairs(f.Data("Quests",category)or{})do f.ObserveQuest(category,id,q)end
            end
        end
        return planner.Rows({Daily=f.Data("Quests","Daily"),Weekly=f.Data("Quests","Weekly")},f.Module("QuestsInfo")or{},
            app.Config.SelectedQuests,{Daily=f.Setting("priority/Daily",{Order={}}).Order,Weekly=f.Setting("priority/Weekly",{Order={}}).Order},s.Daily,s.Weekly,s.Strategy)
    end
    function limit.SelectAll(category,value)
        for id,q in pairs(f.Data("Quests",category)or{})do
            if type(q)=="table"then
                app.Config.SelectedQuests[category.."."..tostring(id)]=nil
                app.Config.SelectedQuests[category.."."..tostring(q.Name or id)]=value or nil
            end
        end
    end
    local job
    local function canTravel(mode)
        local settings,entry=app.Dungeon.Entry(mode)
        if not entry then return false,"Native entry unavailable for "..mode end
        if entry.State=="Blocked"or entry.State=="Error"or entry.State=="Complete"then
            return false,entry.Reason~=""and entry.Reason or"Mode entry needs manual review"
        end
        if settings.AutoFarm==false then return false,"Enable dungeon farming for "..mode end
        local key=settings.Key~=""and settings.Key or app.Config.Key
        return f.ModeEligibility(mode,key)
    end
    function limit.Stop()
        if app.CleanupReason=="replace"then return end
        if app.TicketRefill then app.TicketRefill.Stop()end
        if ctx.travel then ctx.travel.Cancel()end
        app.FarmSession.Release("farm/limitbreaker")
        local combat=app.DungeonCombat.Settings
        local mode=limit.ActiveMode or(combat.Owner=="farm/limitbreaker"and combat.Mode)
        if mode and mode~=""then app.Dungeon.Enable(mode,false,"farm/limitbreaker")end
        limit.ActiveMode=nil
    end
    local function step(j)
        j.At=ctx.clock()+.25
        if limit.ReturningAt then
            if not ctx.inDungeon()then limit.ReturningAt=nil
            elseif ctx.clock()-limit.ReturningAt>15 then
                f.Enable(j.Id,false);j.State,j.Reason="Blocked","Return travel did not complete; stopped without retrying";return
            else j.State,j.Reason="Waiting","Returning to the main place";return end
        end
        if app.TicketRefill and app.TicketRefill.Step(j)then return end
        local rows=limit.Rows()
        local claims,claimHold=0,nil
        for _,row in ipairs(rows)do
            if s.AutoClaim and row.Data.Completed and not row.Data.Claimed and row.Info.NeedClaim then
                local sent,why=f.SubmitQuest(row.Category,row.Id)
                if sent then j.Used+=1;claims+=1 else claimHold=tostring(why)end
            end
        end
        if claims>0 then
            app.FarmSession.Release(j.Id)
            j.State,j.Reason="Waiting","Claim acknowledgement ("..claims.." submitted)";return
        end
        local resetReason
        if s.ResetWithTickets and app.QuestBoards and not ctx.inDungeon()then
            for _,category in ipairs({"Daily","Weekly"})do
                if s[category]then
                    local ready,why=app.QuestBoards.Ready(category,true)
                    if ready then
                        readyAt[category]=readyAt[category]or ctx.clock()
                        local wait=math.max(readyAt[category]+s.CompletionDelay,(lastReset[category]or-math.huge)+s.ResetInterval)-ctx.clock()
                        if wait>0 then
                            resetReason=category..": reset in "..math.ceil(wait).."s"
                            continue
                        end
                        local sent,reason=app.QuestBoards.Try(category,true)
                        resetReason=reason
                        if sent then
                            lastReset[category]=ctx.clock();readyAt[category]=nil
                            j.Used+=1;app.FarmSession.Release(j.Id)
                            j.State,j.Reason="Waiting",reason;return
                        end
                    elseif why~="Select quests before resetting"then
                        readyAt[category]=nil
                        resetReason=(resetReason and resetReason.." · "or"")..category..": "..tostring(why)
                    end
                end
            end
        end
        if #rows==0 then limit.Stop();j.State,j.Reason="Waiting",resetReason or"Select Daily or Weekly quests";return end
        local enemies=f.Module("EnemyInfo")or{}
        local targets=ctx.targets()
        local waiting=resetReason or claimHold or"Selected quests complete; waiting for a refreshed board"
        local travel
        for _,row in ipairs(rows)do
            for _,goal in ipairs(planner.Goals(row,enemies))do
                local label=tostring(row.Info.Name or row.Name).." · "..goal.Id.." "..goal.Current.."/"..goal.Max
                if goal.Kind=="Enemy"then
                    if s.FixedIsland and not ctx.inDungeon()then
                        if s.Island==""then j.State,j.Reason="Waiting","Choose a fixed island";return end
                        if not ctx.travel then j.State,j.Reason="Blocked","Island travel is unavailable";return end
                        local arrived,why=ctx.travel.Ensure(s.Island)
                        if not arrived then app.FarmSession.Release(j.Id);j.State,j.Reason="Waiting",why;return end
                    end
                    for _,target in ipairs(targets)do
                        if planner.Matches(goal,target,enemies)and(not s.FixedIsland or ctx.inDungeon()or ctx.travel.Matches(s.Island,target.MapId))then
                            if app.FarmSession.Owner=="run/combat"and app.DungeonCombat.Settings.Owner=="farm/limitbreaker"then
                                f.Enable("run/combat",false)
                            end
                            local ok,owner=app.FarmSession.Take(j.Id,{Key=row.Category.."/"..row.Name.."/"..goal.Id,
                                Label=label,Map=s.FixedIsland and not ctx.inDungeon()and ctx.travel.MapId(s.Island)or"All",CycleIslands=false,HighestHP=false,IncludeBosses=true,
                                Match=function(enemy)
                                    local described=ctx.describe(enemy)
                                    return planner.Matches(goal,described,enemies)and(not s.FixedIsland or ctx.inDungeon()or ctx.travel.Matches(s.Island,described.MapId))
                                end})
                            j.State,j.Reason=ok and"Running"or"Waiting",ok and label or"Combat owned by "..tostring(owner)
                            return
                        end
                    end
                    waiting=label.." · waiting for matching mobs to spawn / the raid to open"
                elseif goal.Kind=="Mode"then
                    if app.DungeonCombat.Matches(goal.Mode)then
                        local settings=app.Dungeon.Entry(goal.Mode)
                        if settings.AutoFarm==false then
                            app.FarmSession.Release(j.Id)
                            j.State,j.Reason="Waiting","Enable dungeon farming for "..goal.Mode;return
                        end
                        app.FarmSession.Release(j.Id)
                        app.DungeonCombat.Arm(goal.Mode,true,"farm/limitbreaker")
                        j.State,j.Reason="Running",label
                        return
                    end
                    local eligible,why=canTravel(goal.Mode)
                    if eligible or ctx.inDungeon()then travel={Mode=goal.Mode,Label=label};break
                    else waiting=label.." · "..tostring(why)end
                else waiting=label.." · "..tostring(goal.Reason)end
            end
            if travel then break end
        end
        app.FarmSession.Release(j.Id)
        if travel and s.AutoTravel then
            if ctx.inDungeon()then
                if app.DungeonCombat.Settings.Owner=="farm/limitbreaker"then
                    limit.ReturningAt=ctx.clock();j.Used+=1
                    ctx.returnToWorld()
                end
                j.State,j.Reason="Waiting",travel.Label.." · finish/leave the current run first"
                return
            end
            local _,entry=app.Dungeon.Entry(travel.Mode)
            if not entry then j.State,j.Reason="Blocked","Native entry unavailable for "..travel.Mode;return end
            local eligible,why=canTravel(travel.Mode)
            if not eligible then j.State,j.Reason="Waiting",tostring(why);j.At=ctx.clock()+5;return end
            if limit.ActiveMode~=travel.Mode then
                if limit.ActiveMode then app.Dungeon.Enable(limit.ActiveMode,false)end
                app.Dungeon.Enable(travel.Mode,true,"farm/limitbreaker");limit.ActiveMode=travel.Mode
            end
            j.State,j.Reason="Waiting",travel.Label.." · dungeon entry enabled"
            return
        end
        if ctx.inDungeon()and app.DungeonCombat.Settings.Owner=="farm/limitbreaker"then
            limit.ReturningAt=ctx.clock();j.Used+=1;ctx.returnToWorld()
            j.State,j.Reason="Waiting","Quest objective complete; returning to the main place";return
        end
        limit.Stop()
        j.State,j.Reason="Waiting",travel and travel.Label.." · automatic travel is off"or waiting
    end
    job=f.Register("farm/limitbreaker",s,step);job.OnDisable=limit.Stop;job.CounterName="actions"
    job.Unlimited=true
    job.HighestPriority=true
    limit.Job=job
    function limit.Enable(value)
        if value then limit.ReturningAt=nil;if ctx.travel then ctx.travel.Cancel()end end
        local selected=false;for _,enabled in pairs(app.Config.SelectedQuests)do if enabled then selected=true;break end end
        if value and not selected then
            if s.Daily then limit.SelectAll("Daily",true)end
            if s.Weekly then limit.SelectAll("Weekly",true)end
        end
        f.Enable(job.Id,value)
    end
    return limit
end

end
factories["farm/Progression"] = function(requireModule)
-- Live contracts: Profile.Rebirth -> RebirthPlayer; Profile.StatUp -> StatsUp.
return function(ctx)
    local app,f=ctx.app,ctx.features
    local progression={}
    local order={"ShadowDamage","WeaponDamage","ShadowSpeed","ShadowRange","PlayerSpeed","PlayerExp"}
    local balance=assert(f.Module("BalanceInfo"),"BalanceInfo unavailable")
    local maximum=math.floor(balance.MaxRebirthLevels/balance.RebirthLevelIncrease)
    progression.Rebirth=f.Setting("progress/rebirth",{Cap=maximum,Limit=100})
    progression.Stats=f.Setting("progress/stats",{Order=table.clone(order),Targets={},AutoMax={},Limit=100})
    for _,id in ipairs(order)do
        if progression.Stats.Targets[id]==nil then progression.Stats.Targets[id]=0 end
        if not table.find(progression.Stats.Order,id)then table.insert(progression.Stats.Order,id)end
    end
    function progression.StatCap()
        return balance.MaxStats+75*(tonumber(f.Data("Rebirths"))or 0)
    end
    progression.RebirthJob=f.Register("progress/rebirth",progression.Rebirth,function(job)
        if f.Data("Settings","AutoRebirth")==true then job.State,job.Reason,job.At="Waiting","Native auto rebirth owns progression",os.clock()+2;return end
        local rebirths=tonumber(f.Data("Rebirths"))or 0
        if rebirths>=math.min(maximum,job.Settings.Cap)then job.Enabled,job.State,job.Reason=false,"Complete","Rebirth target reached";return end
        local required=balance.MaxLevel+math.clamp(rebirths*balance.RebirthLevelIncrease,0,balance.MaxRebirthLevels)
        if (tonumber(f.Data("Level"))or 0)<required then job.State,job.Reason,job.At="Waiting","Requires level "..required,os.clock()+2;return end
        f.Request(job,"RebirthPlayer",{},function()return tostring(f.Data("Rebirths"))end)
    end)
    progression.StatsJob=f.Register("progress/stats",progression.Stats,function(job)
        local points=math.floor(tonumber(f.Data("SkillPoints"))or 0)
        if points<1 then job.State,job.Reason,job.At="Waiting","No free stat points",os.clock()+2;return end
        local defs=f.Module("StatsInfo").Info
        for _,id in ipairs(job.Settings.Order)do
            assert(defs[id],"Unknown attribute: "..tostring(id))
            local target=job.Settings.AutoMax[id]and progression.StatCap()or tonumber(job.Settings.Targets[id])or 0
            target=math.clamp(math.floor(target),0,progression.StatCap())
            local current=tonumber(f.Data("PlayerStats",id))or 0
            local amount=math.min(points,target-current)
            if amount>0 then
                f.Request(job,"StatsUp",{Stats=id,Points=amount},function()return tostring(f.Data("PlayerStats",id))end)
                return
            end
        end
        job.State,job.Reason,job.At="Waiting","All configured attribute targets reached",os.clock()+2
    end)
    return progression
end

end
factories["farm/QuestBoards"] = function(requireModule)
-- Shared ticket-reset reservations for Limit Breaker and the legacy board controls.
return function(ctx)
    local app,f=ctx.app,ctx.features
    local boards={Pending={}}
    local clock=ctx.clock or os.clock
    local function selected(category,id,q)
        local choices=app.Config.SelectedQuests
        return choices[category.."."..tostring(id)] or choices[category.."."..tostring(q.Name or id)]
    end
    local function identity(data)
        local ids={}
        for id,q in pairs(data)do if type(q)=="table"then ids[tostring(id)]=tostring(q.Name or id)end end
        return ids
    end
    function boards.Observe(category)
        local pending=boards.Pending[category]
        if not pending then return true end
        local data=f.Data("Quests",category)
        if type(data)~="table"or next(data)==nil then return false,"Waiting for the refreshed "..category.." board" end
        local refreshed=false
        for id,name in pairs(identity(data))do
            if pending.Identity[id]~=name then refreshed=true end
        end
        for id,before in pairs(pending.Selected)do
            local q=data[id]
            if type(q)=="table"and (before.Claimed and q.Claimed~=true or before.Completed and q.Completed~=true)then refreshed=true end
        end
        if pending.Expected then
            local restored=false
            for id,q in pairs(data)do
                if type(q)=="table"and(pending.Expected[tostring(id)]or pending.Expected[tostring(q.Name or id)])
                    and q.Completed~=true then restored=true;break end
            end
            refreshed=refreshed and restored
        end
        if refreshed then
            boards.Pending[category]=nil
            if f.ClearQuestClaims then f.ClearQuestClaims(category)end
            return true
        end
        return false,clock()-pending.At>=15 and "Reset unconfirmed; held to prevent another ticket charge"or"Waiting for the refreshed "..category.." board"
    end
    function boards.Ready(category,selectedOnly)
        assert(category=="Daily"or category=="Weekly","Only Daily and Weekly boards support ticket resets")
        local observed,why=boards.Observe(category)
        if not observed then return false,why end
        local data=f.Data("Quests",category)
        if type(data)~="table"then return false,"Quest board unavailable"end
        local defs=f.Module("QuestsInfo")or{}
        local count=0
        for id,q in pairs(data)do
            if type(q)=="table"and (not selectedOnly or selected(category,id,q))then
                local info=defs[category]and defs[category][q.Name or id]
                if not info then return false,"Quest definitions unavailable"end
                if selected(category,id,q)then count+=1 end
                if q.Completed~=true then return false,"Finish the "..(selectedOnly and "selected quests"or"entire board").." before resetting"end
                if info.NeedClaim and q.Claimed~=true then return false,"Claim completed quests before resetting"end
            end
        end
        if selectedOnly and f.QuestClaimed then
            for key,value in pairs(app.Config.SelectedQuests)do
                local name=key:sub(#category+2)
                if value and key:sub(1,#category+1)==category.."."then
                    local present=false
                    for id,q in pairs(data)do if type(q)=="table"and(tostring(id)==name or tostring(q.Name)==name)then present=true end end
                    if not present then
                        if f.QuestClaimed(category,name)then count+=1
                        else return false,"Selected quest is not on the current board: "..name end
                    end
                end
            end
        end
        return count>0,count>0 and "Ready"or"Select quests before resetting"
    end
    function boards.Try(category,selectedOnly)
        local ready,why=boards.Ready(category,selectedOnly)
        if not ready then return false,why end
        local product=category.."QuestReset"
        local price=boards.Price(category)
        if not price then return false,"Reset ticket price unavailable"end
        if not selectedOnly and app.ResetSpent+price>app.Config.ResetBudget then return false,"Session reset ticket budget exhausted"end
        if f.Item("Ticket")<price+app.Config.ResetReserve then return false,"Not enough tickets after reserve"end
        local data=f.Data("Quests",category)
        local pending={At=clock(),Identity=identity(data),Selected={}}
        if selectedOnly then
            pending.Expected={}
            for key,value in pairs(app.Config.SelectedQuests)do
                if value and key:sub(1,#category+1)==category.."."then pending.Expected[key:sub(#category+2)]=true end
            end
        end
        for id,q in pairs(data)do
            if type(q)=="table"and selected(category,id,q)then pending.Selected[id]={Completed=q.Completed==true,Claimed=q.Claimed==true}end
        end
        boards.Pending[category]=pending
        app.ResetSpent+=price;f.Requests+=1
        ctx.fire("TicketShop",{Type="Product",SubType="Products",Name=product})
        return true,"Requested "..category.." board reset for "..price.." tickets"
    end
    function boards.Price(category)
        local product=category.."QuestReset"
        local products=ctx.products or f.Module("ProductInfo")
        local entry=products and products.Products and products.Products[product]
        local price=entry and tonumber(entry.Promo==true and entry.PromoV or entry.Price)
        if not price or price~=price or price<=0 or price==math.huge then return nil end
        return price
    end
    return boards
end

end
factories["farm/QuestPlan"] = function(requireModule)
-- Native quest goal IDs and native enemy catalog fields; no text/name heuristics.
local plan={}
local modes={DungeonClear="portal",FloorCompleted="infernal",HeavenFloorCompleted="heavenly",CompletedWave="desert",EclipseCourtClear="eclipse"}
function plan.Goal(id,enemies)
    if modes[id]then return {Kind="Mode",Mode=modes[id],Id=id}end
    if id=="PlayTime"then return {Kind="Passive",Id=id,Reason="Waiting for play time"}end
    if id=="ShadowsArised"then return {Kind="Manual",Id=id,Reason="Requires arising shadows through the game controls"}end
    if id=="EnemiesDefeated"then return {Kind="Enemy",Id=id,Any=true}end
    local native=id:match("^(.-)Defeated$")
    if native and type(enemies[native])=="table"then return {Kind="Enemy",Id=id,EnemyId=native}end
    for _,info in pairs(enemies)do
        if type(info)=="table"and info.TypeG==id then return {Kind="Enemy",Id=id,TypeG=id}end
    end
    return {Kind="Manual",Id=id,Reason="No native objective mapping for "..id}
end
function plan.Matches(goal,target,enemies)
    if goal.Kind~="Enemy"then return false end
    if goal.Any then return true end
    if goal.EnemyId then return target.Id==goal.EnemyId or target.Model==goal.EnemyId end
    local info=enemies[target.Id]or enemies[target.Model]
    return type(info)=="table"and info.TypeG==goal.TypeG
end
function plan.Rows(data,definitions,selected,orders,daily,weekly,strategy)
    local rows={}
    for index,category in ipairs({"Daily","Weekly"})do
        if category=="Daily"and daily or category=="Weekly"and weekly then
            local ranks={};for rank,id in ipairs(orders[category]or{})do ranks[id]=rank end
            for id,q in pairs(data[category]or{})do
                if type(q)=="table"then
                    local name=q.Name or id
                    if selected[category.."."..tostring(id)]or selected[category.."."..tostring(name)]then
                        local info=definitions[category]and definitions[category][name]
                        if info then table.insert(rows,{Category=category,Id=id,Name=name,Data=q,Info=info,
                            CategoryRank=strategy=="WeeklyFirst"and 3-index or index,Rank=ranks[name]or 10000})end
                    end
                end
            end
        end
    end
    table.sort(rows,function(a,b)
        if strategy=="Interleave"and a.Rank~=b.Rank then return a.Rank<b.Rank end
        if a.CategoryRank~=b.CategoryRank then return a.CategoryRank<b.CategoryRank end
        if a.Rank~=b.Rank then return a.Rank<b.Rank end
        return tostring(a.Id)<tostring(b.Id)
    end)
    return rows
end
function plan.Goals(row,enemies)
    local result={}
    if row.Data.Completed or row.Data.Claimed then return result end
    local keys={};for id in pairs(row.Info.Goals or{})do table.insert(keys,id)end;table.sort(keys)
    for _,id in ipairs(keys)do
        local progress=row.Data.Progress and row.Data.Progress[id]
        local current=type(progress)=="table"and tonumber(progress.Current)
        local maximum=type(progress)=="table"and tonumber(progress.Max)
        if current and maximum and current<maximum then
            local goal=plan.Goal(id,enemies);goal.Current=current;goal.Max=maximum
            table.insert(result,goal)
        end
    end
    return result
end
return plan

end
factories["farm/Session"] = function(requireModule)
-- Temporary farming overrides belong to one controller, never to saved settings.
return function(app,features)
    local control={Owner=nil,Overrides=nil,WasRunning=false}
    function control.Take(owner,options)
        if control.Owner and control.Owner~=owner then return false,control.Owner end
        local changed=not control.Owner or control.Overrides.Key~=options.Key
        if not control.Owner then control.WasRunning=app.Running==true end
        control.Owner,control.Overrides=owner,options
        if changed or not app.Running then app.SetFarm(true,options.Label or owner,owner)end
        return true
    end
    function control.Release(owner)
        if control.Owner~=owner then return end
        local restore=control.WasRunning
        control.Owner,control.Overrides,control.WasRunning=nil,nil,false
        app.SetFarm(restore,"Managed objective stopped",owner)
    end
    function control.Suspend(reason)
        app.SetFarm(false,reason or"Teleport in progress",control.Owner)
    end
    function control.Cancel()
        local owner=control.Owner
        if owner then features.Enable(owner,false);control.Release(owner)end
    end
    function control.Value(key,fallback)
        local value=control.Overrides and control.Overrides[key]
        if value~=nil then return value end
        return fallback
    end
    function control.Matches(enemy)
        local filter=control.Overrides and control.Overrides.Match
        return not filter or filter(enemy)==true
    end
    return control
end

end
factories["farm/Stats"] = function(requireModule)
return function(env)
    local ctx,f,app,config=env.ctx,env.f,env.app,env.config
    local function mod(id)return f.Module(id)end
    local function request(...)return f.Request(...)end
    function f.Stat(id)
        local info=mod("StatsInfo");info=info and info.Info and info.Info[id]
        assert(info,"Unknown player stat")
        local s=f.Setting("stat/"..id,{Cap=1,Limit=20})
        local j=f.Register("stat/"..id,s,function(job)
            local current=tonumber(f.Data("PlayerStats",id)) or 0
            local balance=mod("BalanceInfo") or {}
            local cap=math.min(s.Cap,(balance.MaxStats or 0)+75*(tonumber(f.Data("Rebirths")) or 0))
            if current>=cap then job.Enabled,job.State,job.Reason=false,"Complete","Stat cap reached";return end
            local points=math.min(math.floor(tonumber(f.Data("SkillPoints")) or 0),math.floor(cap-current))
            if points<1 then job.State,job.Reason="Waiting","No free stat points";return end
            request(job,"StatsUp",{Stats=id,Points=points},function() return tostring(f.Data("PlayerStats",id)) end)
        end)
        return info,s,j
    end

end

end
factories["farm/TicketRefill"] = function(requireModule)
-- Owns the detour to a scheduled Time Trial, then restores the quest controller.
return function(ctx)
    local app,f=ctx.app,ctx.features
    local options=app.LimitBreaker.Settings
    local state=f.Setting("farm/ticket-refill",{Active=false,Phase="Idle",StartedAt=0,ReturnAt=0,HomeWorld=0,
        HomeIsland="",OldDifficulty="",OldTrialFarm=true,OldTrialReplay="Off",OldCardsEnabled=false,OldReplayEnabled=false,EntryArmed=false})
    local refill={Settings=state,Status="Idle"}
    local owner="farm/ticket-refill"
    local clock=ctx.clock or os.clock
    local function save()if ctx.save then assert(ctx.save()~=false,"Could not save ticket refill continuation")end end
    local function unlimited(value)
        if app.Runs then app.Runs.TrialJob.Unlimited=value;app.Runs.ReplayJob.Unlimited=value end
        local _,entry=app.Dungeon.Entry("trial");if entry then entry.Unlimited=value end
    end
    local function stopEntry()
        local _,entry=app.Dungeon.Entry("trial")
        if entry and entry.Enabled then f.Enable(entry.Id,false)end
        app.DungeonCombat.Arm("trial",false,owner)
    end
    local function restore()
        stopEntry()
        local settings=app.Dungeon.Entry("trial")
        if settings then settings.Difficulty=state.OldDifficulty;settings.AutoFarm=state.OldTrialFarm end
        if app.Runs then
            app.Runs.Settings.Replay.Trial=state.OldTrialReplay
            f.Enable("run/trialcards",state.OldCardsEnabled)
            f.Enable("run/replay",state.OldReplayEnabled)
        end
        unlimited(false)
    end
    function refill.Schedule()
        local m=f.Module("TimeTrialInfo")or{};local s=m.Schedule or{}
        local every,open=tonumber(s.Every),tonumber(s.Open)
        if not every or not open or every<=0 or open<=0 or open>every then return false,nil,"Trial schedule unavailable"end
        local phase=ctx.serverTime()%(every*60)
        return phase<open*60,phase<open*60 and open*60-phase or every*60-phase
    end
    function refill.Required()
        local cost=0
        for _,category in ipairs({"Daily","Weekly"})do
            if options[category]then
                local has=false
                for key,value in pairs(app.Config.SelectedQuests)do if value and key:sub(1,#category+1)==category.."."then has=true;break end end
                if has and app.QuestBoards.Ready(category,true)then cost=math.max(cost,app.QuestBoards.Price(category)or 0)end
            end
        end
        return math.max(options.RefillBelow or 60,cost+(app.Config.ResetReserve or 0))
    end
    function refill.Target()
        local ok,value=pcall(ctx.ticketCapacity or function()return nil end)
        local capacity=ok and tonumber(value)
        return capacity and capacity==capacity and capacity>0 and capacity<math.huge and capacity or nil
    end
    local function start()
        local settings,entry=app.Dungeon.Entry("trial");assert(settings and entry,"Time Trial entry unavailable")
        state.OldDifficulty=settings.Difficulty;state.OldTrialFarm=settings.AutoFarm~=false
        state.OldTrialReplay=app.Runs.Settings.Replay.Trial
        state.OldCardsEnabled=app.Runs.TrialJob.Enabled;state.OldReplayEnabled=app.Runs.ReplayJob.Enabled
        state.Active=true;state.Phase="Waiting";state.StartedAt=ctx.wallClock();state.ReturnAt=0
        state.HomeWorld=ctx.world()or tonumber(tostring(ctx.backWorld()or""):match("(%d+)$"))or 1
        state.HomeIsland=options.FixedIsland and options.Island or"";state.EntryArmed=false
        unlimited(true);save()
    end
    function refill.Stop()
        if app.CleanupReason=="replace"or not state.Active then return end
        restore();state.Active=false;state.Phase="Idle";state.EntryArmed=false
        refill.Status="Stopped";save()
    end
    function refill.CheckWindow()
        if state.Active or not app.DungeonCombat.Job.Enabled or app.DungeonCombat.Settings.Mode~="trial"
            or not app.DungeonCombat.Matches("trial")then return end
        local open=refill.Schedule()
        local target=refill.Target()
        local full=target and f.Item("Ticket")>=target
        if open and not full then return end
        local _,entry=app.Dungeon.Entry("trial")
        if entry then f.Enable(entry.Id,false)end
        app.DungeonCombat.Arm("trial",false)
        refill.Status=full and"Ticket storage full; returning to Limit Breaker"or"Trial window closed; returning to Limit Breaker"
        ctx.returnWorld(ctx.world())
    end
    function refill.Step(job)
        local tickets=f.Item("Ticket")
        if not state.Active then
            if not options.ResetWithTickets or tickets>=refill.Required()then refill.Status="Tickets sufficient";return false end
            if options.LowTickets=="Pause"then
                f.Enable(job.Id,false);job.State,job.Reason="Waiting","Not enough reset tickets; Limit Breaker paused";return true
            elseif options.LowTickets~="TimeTrial"then
                refill.Status="Low tickets; waiting for tickets or enable Time Trial refill";return false
            end
            local open,left,why=refill.Schedule()
            if not open and not ctx.inDungeon()then
                refill.Status=why or("Trial closed · quests continue · opens in "..math.ceil(left).."s")
                return false
            end
            if not refill.Target()then job.State,job.Reason="Blocked","Native ticket storage capacity unavailable";return true end
            start()
        end
        app.FarmSession.Release(job.Id)
        if options.LowTickets~="TimeTrial"then refill.Stop();return false end
        local inTrial=app.DungeonCombat.Matches("trial")
        if state.Phase=="Returning"then
            if not ctx.inDungeon()then
                if state.HomeWorld>0 and ctx.homeWorld then
                    local home,why=ctx.homeWorld(state.HomeWorld)
                    if not home then job.State,job.Reason="Waiting",why;return true end
                end
                restore();state.Active=false;state.Phase="Idle";state.EntryArmed=false
                if options.ReturnTeam~=""then ctx.equipTeam(options.ReturnTeam)end
                refill.Status="Tickets refilled; resuming selected quests";save();return false
            end
            if ctx.wallClock()-state.ReturnAt>30 then
                state.Phase="Blocked";save()
                f.Enable(job.Id,false);job.State,job.Reason="Blocked","Return travel unconfirmed; stopped without retrying";return true
            end
            job.State,job.Reason="Waiting","Returning after ticket refill";return true
        end
        if state.Phase=="Blocked"then job.State,job.Reason="Blocked","Refill needs review; stop and re-enable to retry";return true end
        if inTrial then
            state.Phase="Running"
            local open=refill.Schedule()
            if not open or tickets>=refill.Target()then
                stopEntry();state.Phase="Returning";state.ReturnAt=ctx.wallClock();save()
                ctx.returnWorld(state.HomeWorld)
                job.State,job.Reason="Waiting",open and"Ticket storage full; returning to quests"or"Trial window closed; returning to Limit Breaker";return true
            end
            unlimited(true)
            if not app.DungeonCombat.Job.Enabled or app.DungeonCombat.Settings.Owner~=owner then app.DungeonCombat.Arm("trial",true,owner)end
            if not app.Runs.TrialJob.Enabled then f.Enable("run/trialcards",true)end
            app.Runs.Settings.Replay.Trial="Again"
            if not app.Runs.ReplayJob.Enabled then f.Enable("run/replay",true)end
            refill.Status="Time Trial · "..tickets.." / "..refill.Target().." tickets"
            job.State,job.Reason="Running",refill.Status;return true
        end
        if ctx.inDungeon()then job.State,job.Reason="Waiting","Finish the current run before ticket refill";return true end
        if state.Phase=="Running"then stopEntry();state.EntryArmed=false;state.Phase="Waiting";save()end
        if tickets>=refill.Target()then restore();state.Active=false;state.Phase="Idle";save();return false end
        local open,left,why=refill.Schedule()
        if not open then
            restore();state.Active=false;state.Phase="Idle";state.EntryArmed=false;save()
            refill.Status=why or("Time Trial opens in "..math.ceil(left).."s")
            return false
        end
        local trial=f.Module("TimeTrialInfo")or{};local difficulty=(trial.Difficulties or{})[options.RefillDifficulty]
        if not difficulty then job.State,job.Reason="Blocked","Choose an available refill difficulty";return true end
        if difficulty.Release and(not ctx.release or not ctx.release.IsOpen(difficulty.Release))then job.State,job.Reason="Waiting","Refill difficulty is not released";return true end
        if not state.EntryArmed then
            local settings,entry=app.Dungeon.Entry("trial")
            settings.Difficulty=options.RefillDifficulty;settings.AutoFarm=true;entry.Unlimited=true
            if options.RefillTeam~=""then ctx.equipTeam(options.RefillTeam)end
            state.EntryArmed=true;state.Phase="Entering";save()
            app.Dungeon.Enable("trial",true,owner)
            entry.At=clock()+((app.Runs.Settings.Trial or{}).NPCDelay or 0)
        else
            local _,entry=app.Dungeon.Entry("trial")
            if entry and(entry.State=="Blocked"or entry.State=="Error"or entry.State=="Complete")then
                state.Phase="Blocked";save()
                job.State,job.Reason="Blocked","Trial entry: "..tostring(entry.Reason);return true
            end
        end
        refill.Status="Waiting for scheduled Time Trial entry · "..options.RefillDifficulty
        job.State,job.Reason="Waiting",refill.Status
        return true
    end
    if state.Active then unlimited(true)end
    return refill
end

end
factories["games/arise-crossover/App"] = function(requireModule)
return function(requireModule,queuedArrival)
-- Luau · SpidyHub.lua · Potassium · Roblox client
-- SPIDY HUB REBUILT 3.7.3. Source contracts checked against the supplied Studio copy.
-- Live server acceptance still needs testing. All automation starts paused.
local VERSION = "3.7.3"
local startupAt,startupModules=os.clock(),{}
local env = type(getgenv) == "function" and getgenv() or _G
local loadingScreens
if game.GameId==7074860883 then
    local players=game:GetService("Players")
    loadingScreens=requireModule("misc/LoadingScreens")({players=players,teleport=game:GetService("TeleportService"),
        replicatedFirst=game:GetService("ReplicatedFirst"),runService=game:GetService("RunService"),
        newGui=function()local gui=Instance.new("ScreenGui");gui.Name="TeleportScreen";gui.ResetOnSpawn=false;gui.Enabled=false;return gui end})
    env.__SpidyLoadingStartup=loadingScreens
    local hide=queuedArrival and queuedArrival.HideLoading==true
    if players.LocalPlayer and type(readfile)=="function"then
        local ok,data=pcall(function()return game:GetService("HttpService"):JSONDecode(readfile("SpidyHub/preferences-7074860883-"..players.LocalPlayer.UserId..".json"))end)
        if ok then hide=type(data)=="table"and type(data.Features)=="table"and type(data.Features.interface)=="table"and data.Features.interface.HideLoading==true end
    end
    loadingScreens.SetEnabled(hide)
end
if not game:IsLoaded() then game.Loaded:Wait() end
assert(game.GameId == 7074860883, "SpidyHub: wrong universe (expected 7074860883).")
local nativeCall=requireModule("core/NativeCall")({
    get=getthreadidentity or getidentity or(syn and syn.get_thread_identity),
    set=setthreadidentity or setidentity or(syn and syn.set_thread_identity),
})
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Input = game:GetService("UserInputService")
local Http = game:GetService("HttpService")
local lp = Players.LocalPlayer
assert(lp, "SpidyHub requires a Roblox client.")
local function child(parent, name)
    assert(parent, "Missing parent for " .. name)
    return assert(parent:WaitForChild(name, 15), "Missing module/folder: " .. name)
end
local shared, indexer = child(RS, "SharedModules"), child(RS, "Indexer")
local function module(root, path, optional)
    local obj = root
    for name in path:gmatch("[^/]+") do obj = obj and obj:FindFirstChild(name) end
    if not obj then
        if optional then return nil end
        error("SpidyHub missing module: " .. path)
    end
    local at=os.clock()
    local ok, value = pcall(require, obj)
    startupModules[path]=(os.clock()-at)*1000
    if ok then return value end
    if not optional then error(path .. ": " .. tostring(value)) end
    warn("[SpidyHub] Optional module unavailable: " .. path .. ": " .. tostring(value))
end
local Weapons = module(shared, "WeaponsModule")
local Enemies = module(shared, "Enemies/EnemyLocal")
local ClientData = module(shared, "ClientData")
local Bridge = module(RS, "BridgeNet2")
local General = Bridge.ReferenceBridge("GENERAL_EVENT")
local PetBridge = Bridge.ReferenceBridge("PET_EVENT")
local Pets = module(shared, "Pets/PetsController", true)
local Party = module(shared, "PartyClient", true)
if loadingScreens then loadingScreens.BindParty(Party)end
local QuestInfo = module(indexer, "QuestsInfo", true)
local TrialInfo = module(indexer, "TimeTrialInfo", true)
local KeyInfo = module(indexer, "KeyDungeons", true)
local Products = module(indexer, "ProductInfo", true)
local GuiFunctions = module(shared, "Others/GuiFunctions", true)
local PlayerData = module(shared, "ButtonsModule/Systems/PlayerData", true)
local Extra = module(shared, "ExtraFunctions", true)
-- Warm the dependency that Weapons.Click otherwise requires on its first visual strike.
module(shared, "ThirdWeaponVisual", true)
assert(type(Weapons.Click) == "function" and type(Enemies.Dead) == "function"
    and type(Enemies.HP) == "function", "SpidyHub: combat API changed.")
local deadline = os.clock() + 30
while not ClientData.IsLoaded() and os.clock() < deadline do task.wait(0.2) end
assert(ClientData.IsLoaded(), "SpidyHub: client data not loaded. Re-run after spawning.")

-- Cleanup the old hub's leaked connections before replacing its window.
local old = env.SpidyHub
if type(old) == "table" and type(old.Destroy) == "function" then pcall(old.Destroy,"replace") end
for _, key in ipairs({"RedHubApp", "SpidyHubApp", "__SpidyHubRuntime"}) do
    local previous = env[key]
    if type(previous) == "table" then
        previous.FarmEnabled, previous.LBEnabled, previous.FarmRunning = false, false, false
        for _, c in ipairs(previous.Connections or {}) do pcall(function() c:Disconnect() end) end
        local destroy = previous.Destroy or previous.destroy
        if type(destroy) == "function" then pcall(destroy, previous) end
    end
    env[key] = nil
end
if env.__SpidyAutoSession and env.__SpidyAutoSession.connection then
    env.__SpidyAutoSession.connection:Disconnect()
end
env.__SpidyAutoSession = nil

local FOLDER, SOURCE_PATH = "SpidyHub", "SpidyHub/SpidyHub.lua"
local PREF_PATH = FOLDER .. "/preferences-7074860883-" .. lp.UserId .. ".json"
local Preferences = requireModule("core/Preferences")
local Navigation = requireModule("core/Navigation")
local config = {
    Features = {},
    Distance = 3, IncludeBosses = false, Map = "All", CycleIslands = true,
    HighestHP = false, HighestHPRange = 250,
    SwordRate = 1,
    SwingSpeed = 1,
    IslandSeconds = 60, StallSeconds = 20, PetAttack = true,
    AutoEquip = false, AutoClaim = false, ResetDaily = false, ResetWeekly = false,
    ResetBudget = 0, ResetReserve = 3, SelectedQuests = {},
    Mode = "trial", Difficulty = "Easy", Key = "", Team = "",
    AutoParty = false, AutoExecute = false, AutoExecuteVersion=VERSION,
    AutoReconnect = false, ReconnectDelay = 15, ReconnectAttempts = 3, ReconnectMain = true, AntiAFK = false,
}
if type(readfile) == "function" then
    local ok, decoded = pcall(function() return Http:JSONDecode(readfile(PREF_PATH)) end)
    if ok and type(decoded) == "table" then
        local interface=decoded.Features and decoded.Features.interface
        if type(interface)=="table"and interface.Layout==nil then
            interface.Layout="Horizontal";interface.WindowWidth=1060;interface.WindowHeight=720
            if interface.Theme==nil or interface.Theme=="Ocean"then interface.Theme="Midnight"end
        end
        local valid, staged = pcall(Preferences.Stage, config, decoded)
        if valid then config = staged else warn("[SpidyHub] Preferences rejected: " .. tostring(staged)) end
    end
end
local function finiteNumber(v, fallback, low, high)
    v = tonumber(v)
    if not v or v ~= v or math.abs(v) == math.huge then return fallback end
    return math.clamp(v, low, high)
end
config.Distance = finiteNumber(config.Distance, 3, 2, 6)
config.HighestHPRange = finiteNumber(config.HighestHPRange, 250, 10, 5000)
if config.SwordRate ~= 1 and config.SwordRate ~= 2 and config.SwordRate ~= 4 then config.SwordRate = 1 end
if config.SwingSpeed ~= 1 and config.SwingSpeed ~= 2 and config.SwingSpeed ~= 4 and config.SwingSpeed ~= 6 then config.SwingSpeed = 1 end
config.IslandSeconds = finiteNumber(config.IslandSeconds, 60, 10, 600)
config.StallSeconds = finiteNumber(config.StallSeconds, 20, 5, 120)
config.ResetBudget = math.floor(finiteNumber(config.ResetBudget, 0, 0, 100000))
config.ResetReserve = math.floor(finiteNumber(config.ResetReserve, 3, 0, 100000))
config.ReconnectDelay = finiteNumber(config.ReconnectDelay, 15, 5, 120)
config.ReconnectAttempts = math.floor(finiteNumber(config.ReconnectAttempts, 3, 1, 5))
for _, key in ipairs({"AutoReconnect", "AntiAFK", "AutoExecute", "ReconnectMain"}) do config[key] = config[key] == true end
-- Do not resume farming, party entry, equipment changes or spending on startup.
config.AutoExecuteVersion=VERSION
config.AutoEquip, config.AutoClaim, config.ResetDaily, config.ResetWeekly, config.AutoParty = false, false, false, false, false
local function save()
    if type(writefile) ~= "function" then return false end
    return pcall(function()
        if type(makefolder) == "function" then pcall(makefolder, FOLDER) end
        writefile(PREF_PATH, Http:JSONEncode(config))
    end)
end
local app = {Version = VERSION, JobId=game.JobId, Config = config, Running = false, Destroyed = false,
    Connections = {}, Workers = {}, Kills = 0, AttackCalls = 0, ResetSpent = 0,
    LastError = nil, LastFarmError = nil, FarmRetries = 0, Teleports = 0,
    Status = "Ready; automation paused", StopReason = "Startup", Actions = {}}
env.SpidyHub = app
local performance=requireModule("core/Performance")(os.clock)
app.Performance=performance
performance.StartupModules=startupModules
function app.Actions.Diagnostics()
    local result=performance.Snapshot()
    result.Version=VERSION;result.PlaceId=game.PlaceId;result.StartupMs=performance.StartupMs
    result.StartupModules=table.clone(startupModules)
    result.NativeAttackCalls=app.AttackCalls;result.NativePetCalls=app.NativePetCalls or 0
    result.FeatureRequests=app.Features and app.Features.Requests or 0
    result.Scope="Explicit hub General/Pet dispatches; native helper internals and unrelated game traffic are not counted. Callback times include yields."
    print("[SpidyPerf] "..Http:JSONEncode(result))
    return result
end
local countedPet={Fire=function(_,payload)
    PetBridge:Fire(payload)
    performance.Sent("Pet",payload.Event)
end}
local function connect(signal, callback)
    local c = signal:Connect(callback)
    table.insert(app.Connections, c)
    return c
end
local statusLabel
local function status(message)
    app.Status = tostring(message)
    if statusLabel and statusLabel.Parent and statusLabel.Text~=app.Status then statusLabel.Text = app.Status end
end
local function report(err)
    app.LastError = tostring(err)
    status("Error: " .. app.LastError:sub(1, 160))
    warn("[SpidyHub] " .. app.LastError)
end
local function safe(callback, ...)
    local ok, value = pcall(callback, ...)
    if not ok then report(value) end
    return ok, value
end
local function fire(event, data)
    assert(not app.Destroyed, "Hub unloaded")
    local payload = table.clone(data or {})
    payload.Event = event
    General:Fire(payload)
    performance.Sent("General",event)
end
-- Resolve the live UI modules from PlayerScripts, independent of wrapper folder names.
local function uiModule(name, parentName)
    local scripts = lp:FindFirstChild("PlayerScripts")
    for _, obj in ipairs(scripts and scripts:GetDescendants() or {}) do
        if obj:IsA("ModuleScript") and obj.Name == name and obj.Parent.Name == parentName then
            local at=os.clock()
            local ok, value = pcall(require, obj)
            startupModules["UI/"..parentName.."/"..name]=(os.clock()-at)*1000
            if ok then return value end
        end
    end
end
local PartyConfig = uiModule("Config", "Party")
local PartyShared = uiModule("Shared", "Party")
local QuickEquip = uiModule("QuickEquip", "NewUI")
local GuildState = uiModule("State", "Guilds")
local Windows = uiModule("Windows", "NewUI")
local modes = PartyConfig and PartyConfig.MODES or {}

-- Verified WeaponsModule.Punchs IDs: right sword, left sword and dual weapons.
-- Default/unarmed, idle, walk, run and draw animation IDs are deliberately absent.
local swordSwingIDs = {}
for _, id in ipairs({
    "101376733240639", "96663911582528", "140187416531885", "113329145602212", "134150414339420",
    "103238657542931", "84068704730215", "114610845613821", "119936549615821", "113593865779769",
    "135111742016116", "88883335287514", "95813533039168", "93517620023755", "132937635951437",
}) do swordSwingIDs[id] = true end
local swingTracks = setmetatable({}, {__mode = "k"})
function app.Actions.ApplySwingTrack(track)
    if app.Destroyed or not track.IsPlaying then return false end
    local animation = track.Animation
    local id = animation and tostring(animation.AnimationId):match("(%d+)%D*$")
    if not id or not swordSwingIDs[id] then return false end
    local speed = tonumber(track.Speed)
    if not speed or speed <= 0 or speed ~= speed or speed == math.huge then return false end
    local state = swingTracks[track]
    if not state then
        state = {Base = speed}
        swingTracks[track] = state
    elseif state.Applied and math.abs(speed - state.Applied) > 0.00001 then
        -- WeaponsModule reapplies its real base speed each time a cached swing plays.
        state.Base = speed
    end
    local wanted = state.Base * config.SwingSpeed
    if math.abs(speed - wanted) > 0.00001 then track:AdjustSpeed(wanted) end
    state.Applied = wanted
    return true
end
function app.Actions.UpdateSwingAnimations()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local animator = hum and hum:FindFirstChildOfClass("Animator")
    local matches = 0
    for _, track in ipairs(animator and animator:GetPlayingAnimationTracks() or {}) do
        if app.Actions.ApplySwingTrack(track) then matches += 1 end
    end
    app.VisualSwingTracks = matches
    return matches
end
function app.Actions.SetSwingSpeed(value)
    assert(value == 1 or value == 2 or value == 4 or value == 6, "Swing speed must be x1, x2, x4 or x6")
    config.SwingSpeed = value
    for track in pairs(swingTracks) do app.Actions.ApplySwingTrack(track) end
    app.Actions.UpdateSwingAnimations()
end
local function restoreSwingSpeeds()
    for track, state in pairs(swingTracks) do
        pcall(function()
            if state.Applied and math.abs(track.Speed - state.Applied) <= 0.00001 then
                track:AdjustSpeed(state.Base)
            end
        end)
    end
    table.clear(swingTracks)
end

-- Compact red UI. All connections and workers belong to a single runtime.
local function make(class, properties, parent)
    local node = Instance.new(class)
    for key, value in pairs(properties) do node[key] = value end
    node.Parent = parent
    return node
end
local theme = {bg = Color3.fromRGB(22, 7, 10), panel = Color3.fromRGB(49, 15, 21),
    text = Color3.fromRGB(250, 236, 239), accent = Color3.fromRGB(218, 49, 70)}
local gui = make("ScreenGui", {Name = "SpidyHubV2", ResetOnSpawn = false,
    DisplayOrder = 10020, ZIndexBehavior = Enum.ZIndexBehavior.Sibling}, child(lp, "PlayerGui"))
app.Gui = gui
local main = make("Frame", {Size = UDim2.fromOffset(540, 620),
    Position = UDim2.new(0.5, -270, 0.5, -310), BackgroundColor3 = theme.bg, BorderSizePixel = 0}, gui)
local header = make("TextLabel", {Text = "SPIDY HUB 3.1.0  |  ARISE CROSSOVER", TextSize = 16,
    TextColor3 = theme.text, BackgroundTransparency = 1, Size = UDim2.new(1, -80, 0, 42), Active = true}, main)
local nav = make("ScrollingFrame", {Position = UDim2.fromOffset(10, 44),
    Size = UDim2.new(1, -20, 0, 34), BackgroundTransparency = 1, BorderSizePixel = 0,
    CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollBarThickness = 2}, main)
make("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5),
    SortOrder = Enum.SortOrder.LayoutOrder}, nav)
local pages = make("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 86),
    Size = UDim2.new(1, -20, 1, -150)}, main)
statusLabel = make("TextLabel", {Text = app.Status, TextColor3 = theme.text, TextSize = 12,
    TextWrapped = true, BackgroundTransparency = 1, Position = UDim2.new(0, 10, 1, -58),
    Size = UDim2.new(1, -20, 0, 50)}, main)
local restore = make("TextButton", {Text = "SPIDY", Visible = false,
    Size = UDim2.fromOffset(75, 36), Position = UDim2.new(0, 15, 0.5, 0),
    BackgroundColor3 = theme.accent, TextColor3 = theme.text}, gui)
local tabPages, tabCount, bindings = {}, 0, {}
local function refresh()
    if app.UI and not app.UI.Frame.Visible then return end
    for _, binding in ipairs(bindings) do
        if binding.node.Parent and binding.page.Visible then
            local ok, text = pcall(binding.get)
            local value=ok and tostring(text)or"Unavailable"
            if binding.node.Text~=value then binding.node.Text=value end
        end
    end
end
local function selectTab(id)
    for key, page in pairs(tabPages) do page.Visible = key == id end
end
local function button(parent, text, callback)
    local node = make("TextButton", {Text = text, TextSize = 13, TextColor3 = theme.text,
        BackgroundColor3 = theme.panel, BorderSizePixel = 0, Size = UDim2.new(1, -8, 0, 36),
        TextWrapped = true, LayoutOrder = #parent:GetChildren()}, parent)
    connect(node.Activated, function() safe(callback) end)
    return node
end
local function label(parent, getter)
    local node = make("TextLabel", {BackgroundTransparency = 1, TextColor3 = theme.text,
        TextSize = 12, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
        Size = UDim2.new(1, -8, 0, 44), LayoutOrder = #parent:GetChildren()}, parent)
    local get=type(getter)=="function"and getter or function()return getter end
    table.insert(bindings, {node=node,page=parent,get=get})
    local ok,value=pcall(get);node.Text=ok and tostring(value)or"Unavailable"
    return node
end
local function toggle(parent, title, get, set)
    local node = button(parent, "", function() set(not get()); save(); refresh() end)
    table.insert(bindings, {node = node, page=parent, get = function() return title .. ": " .. (get() and "ON" or "OFF") end})
    return node
end
local function setting(parent, title, key)
    return toggle(parent, title, function() return config[key] end, function(value) config[key] = value end)
end
local function choice(parent, title, options, get, set)
    local node = button(parent, "", function()
        local list = options()
        assert(#list > 0, "No available " .. title .. " options")
        local index = 0
        for i, entry in ipairs(list) do if entry.id == get() then index = i; break end end
        set(list[index % #list + 1].id)
        save(); refresh()
    end)
    table.insert(bindings, {node = node, page=parent, get = function()
        for _, entry in ipairs(options()) do if entry.id == get() then return title .. ": " .. entry.label .. "  >" end end
        return title .. ": " .. tostring(get()) .. " (select >)"
    end})
    return node
end
local function numeric(parent, title, key, low, high)
    label(parent, title)
    local field = make("TextBox", {Text = tostring(config[key]), ClearTextOnFocus = false,
        TextColor3 = theme.text, BackgroundColor3 = theme.panel, TextSize = 14,
        Size = UDim2.new(1, -8, 0, 32), LayoutOrder = #parent:GetChildren()}, parent)
    connect(field.FocusLost, function()
        config[key] = finiteNumber(field.Text, config[key], low, high)
        field.Text = tostring(config[key]); save()
    end)
end
local function tab(id, title)
    tabCount += 1
    local page = make("ScrollingFrame", {BackgroundTransparency = 1, BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1), Visible = tabCount == 1, CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3}, pages)
    make("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, page)
    tabPages[id] = page
    local b = button(nav, title, function() selectTab(id) end)
    b.Size = UDim2.fromOffset(85, 30); b.LayoutOrder = tabCount
    return page
end
local function minimize()
    if app.UI then app.UI.Toggle(); return end
    main.Visible = not main.Visible
    restore.Visible = not main.Visible
end
connect(restore.Activated, minimize)
local close = button(main, "X", function() app.Destroy() end)
close.Size = UDim2.fromOffset(32, 28); close.Position = UDim2.new(1, -38, 0, 7)
local small = button(main, "-", minimize)
small.Size = UDim2.fromOffset(32, 28); small.Position = UDim2.new(1, -74, 0, 7)
local dragging, dragAt, dragOrigin
connect(header.InputBegan, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging, dragAt, dragOrigin = input, input.Position, main.Position
    end
end)
connect(Input.InputEnded, function(input) if input == dragging then dragging = nil end end)
connect(Input.InputChanged, function(input)
    if dragging and (input == dragging or input.UserInputType == Enum.UserInputType.MouseMovement) then
        local delta = input.Position - dragAt
        main.Position = dragOrigin + UDim2.fromOffset(delta.X, delta.Y)
    end
end)
local function layout()
    local camera = workspace.CurrentCamera
    if camera then
        local v = camera.ViewportSize
        local w, h = math.min(540, math.max(240, v.X - 20)), math.min(620, math.max(260, v.Y - 30))
        main.Size = UDim2.fromOffset(w, h)
        main.Position = UDim2.fromOffset(math.max(0, (v.X - w) / 2), math.max(0, (v.Y - h) / 2))
    end
end
layout()

-- FARM: server hitboxes, local death/health state, one sequential attack worker.
local target, activeMap, nextMap, since, progressAt, lastHP, petAt = nil, nil, 0, 0, 0, nil, 0
local nextHighestScan = 0
local placedTarget, placedCharacter, placedPosition, placedEnemyPosition, placedDistance
local placedAt = -math.huge
local skipped = setmetatable({}, {__mode = "k"})
local function folder()
    local root = workspace:FindFirstChild("__Main")
    local enemies = root and root:FindFirstChild("__Enemies")
    return enemies and enemies:FindFirstChild("Server")
end
local function alive(enemy)
    if not enemy or not enemy:IsA("BasePart") or enemy.Parent ~= folder() then return false end
    if Enemies.Dead(enemy) or (type(Enemies.Hidden) == "function" and Enemies.Hidden(enemy)) then return false end
    local hp = Enemies.HP(enemy)
    if type(hp) == "number" then return hp == hp and hp > 0 end
    if type(hp) == "string" then
        -- Scientific exponents beyond double precision remain valid positive values.
        local mantissa = tonumber(hp:match("^%s*([%+%-]?%d*%.?%d+)[eE]")) or tonumber(hp)
        return mantissa ~= nil and mantissa > 0
    end
    if type(hp) == "table" and tonumber(hp.first) then return tonumber(hp.first) > 0 end
    return hp == nil -- no health sample yet; timeout prevents a permanent stall.
end
local function farmValue(key)
    if app.FarmSession then return app.FarmSession.Value(key,config[key])end
    return config[key]
end
local function matchesObjective(enemy)
    return not app.FarmSession or app.FarmSession.Matches(enemy)
end
local function hpKey(enemy)
    local hp = Enemies.HP(enemy)
    if type(hp) == "table" then
        if hp.first ~= nil then return tostring(hp.first) .. ":" .. tostring(hp.second) end
        local ok, encoded = pcall(Http.JSONEncode, Http, hp)
        return ok and encoded or tostring(hp)
    end
    return tostring(hp)
end
function app.Actions.RootGroundClearance(char, hum, root)
    local clearance = hum.HipHeight + root.Size.Y / 2
    if hum.RigType == Enum.HumanoidRigType.R6 then
        local leg = char:FindFirstChild("Left Leg") or char:FindFirstChild("Right Leg")
        clearance += leg and leg.Size.Y or 0
    end
    return clearance
end
local function landingSpot(char, hum, root, enemy)
    local point = enemy.Position
    local exclusions = {char}
    local world = workspace:FindFirstChild("__Main")
    for _, name in ipairs({"__Enemies", "__Players", "__Pets", "__Mounts"}) do
        local item = world and world:FindFirstChild(name)
        if item then table.insert(exclusions, item) end
    end
    local ray = RaycastParams.new()
    ray.FilterType = Enum.RaycastFilterType.Exclude
    ray.FilterDescendantsInstances = exclusions
    ray.RespectCanCollide = true
    local overlap = OverlapParams.new()
    overlap.FilterType = Enum.RaycastFilterType.Exclude
    overlap.FilterDescendantsInstances = {char}
    overlap.RespectCanCollide = true
    overlap.MaxParts = 32
    local bodySize = Vector3.new(math.max(3.5, root.Size.X + 1),
        math.max(4.5, root.Size.Y + 2.6), math.max(3.5, root.Size.Z + 2.6))
    local fromEnemy = root.Position - point
    local angle = math.atan2(fromEnemy.Z, fromEnemy.X)
    local clearance = app.Actions.RootGroundClearance(char, hum, root)
    -- Keep the approach side when possible, trying other sides if occupied.
    for _, radius in ipairs({config.Distance, math.min(config.Distance + 1.5, 7), math.min(config.Distance + 3, 7)}) do
        for _, turn in ipairs({0, 1, -1, 2, -2, 3, -3, 4}) do
            local bearing = angle + turn * math.pi / 4
            local position = point + Vector3.new(math.cos(bearing) * radius, 0, math.sin(bearing) * radius)
            local hit = workspace:Raycast(position + Vector3.new(0, 15, 0), Vector3.new(0, -50, 0), ray)
            if hit and hit.Normal.Y >= 0.65 and math.abs(hit.Position.Y - point.Y) < 20 then
                position = Vector3.new(position.X, hit.Position.Y + clearance + 0.05, position.Z)
                local occupied = false
                for _, part in ipairs(workspace:GetPartBoundsInBox(CFrame.new(position + Vector3.new(0, 0.35, 0)), bodySize, overlap)) do
                    if part.CanCollide then occupied = true; break end
                end
                if not occupied then return position end
            end
        end
    end
    return nil
end
local function positionForAttack(char, hum, root, enemy, now)
    local changedTarget = placedTarget ~= enemy or placedCharacter ~= char or placedDistance ~= config.Distance
    local enemyMoved = placedEnemyPosition and (enemy.Position - placedEnemyPosition).Magnitude > 3
    local drifted = false
    if placedPosition then
        local delta = root.Position - placedPosition
        drifted = Vector2.new(delta.X, delta.Z).Magnitude > 3 or math.abs(delta.Y) > 4
    end
    if not changedTarget and not enemyMoved and not drifted then return true end
    if not changedTarget and now - placedAt < 0.5 then return true end
    local destination = landingSpot(char, hum, root, enemy)
    if not destination then status("No clear grounded landing spot beside target"); return false end
    placedTarget, placedCharacter, placedPosition = enemy, char, destination
    placedEnemyPosition, placedDistance, placedAt = enemy.Position, config.Distance, now
    if (root.Position - destination).Magnitude > 0.75 then
        local facing = CFrame.lookAt(destination, Vector3.new(enemy.Position.X, destination.Y, enemy.Position.Z))
        char:PivotTo(facing * root.CFrame:ToObjectSpace(char:GetPivot()))
        root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
        app.Teleports += 1
    end
    app.LastPlacement = {Clearance = app.Actions.RootGroundClearance(char, hum, root),
        Position = destination, Target = enemy.Name, Time = now}
    return true
end
local function isBoss(enemy)
    local kind = tostring(enemy:GetAttribute("Type") or ""):lower()
    return enemy:GetAttribute("IsBoss") == true or enemy:GetAttribute("Boss") == true
        or kind:find("boss", 1, true) ~= nil
end
-- Compare exponent/mantissa pairs without converting 1e754 into math.huge.
local function hpOrder(hp)
    local mantissa, exponent
    if type(hp) == "table" then
        mantissa, exponent = tonumber(hp.first), tonumber(hp.second) or 0
    elseif type(hp) == "string" then
        local m, e = hp:match("^%s*([%+%-]?[%d%.]+)[eE]([%+%-]?%d+)%s*$")
        mantissa, exponent = tonumber(m or hp), tonumber(e) or 0
    else
        mantissa, exponent = tonumber(hp), 0
    end
    if not mantissa or mantissa <= 0 or mantissa ~= mantissa or mantissa == math.huge
        or exponent ~= exponent or math.abs(exponent) == math.huge then return nil end
    local shift = math.floor(math.log10(mantissa))
    mantissa, exponent = mantissa / 10 ^ shift, exponent + shift
    if mantissa >= 10 then mantissa, exponent = mantissa / 10, exponent + 1 end
    if mantissa < 1 then mantissa, exponent = mantissa * 10, exponent - 1 end
    return exponent, mantissa
end
local function chooseTarget(enemy, now)
    if enemy == target then return end
    target = enemy
    if target then since, progressAt, lastHP, petAt = now, now, hpKey(target), 0 end
end
function app.Actions.ScanHighestHP()
    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local f, now = folder(), os.clock()
    nextHighestScan = now + 1
    if not app.Running or not farmValue("HighestHP")then return nil end
    if app.Features and not app.Features.Policy.Allow("farm/worker")then return nil end
    if not root or not hum or hum.Health <= 0 or not f then chooseTarget(nil, now); return nil end
    local best, bestExponent, bestMantissa, bestDistance = nil, -math.huge, 0, math.huge
    local candidates = 0
    local map=farmValue("Map")
    local wantedMap = map ~= "All" and map or nil
    for _, enemy in ipairs(f:GetChildren()) do
        if alive(enemy)and matchesObjective(enemy)
            and (wantedMap == nil or tostring(enemy:GetAttribute("MapId")) == wantedMap)
            and (farmValue("IncludeBosses")or not isBoss(enemy))then
            local distance = (enemy.Position - root.Position).Magnitude
            if distance <= config.HighestHPRange then
                local exponent, mantissa = hpOrder(Enemies.HP(enemy))
                if exponent then
                    candidates += 1
                    if exponent > bestExponent or (exponent == bestExponent and mantissa > bestMantissa)
                        or (exponent == bestExponent and mantissa == bestMantissa and distance < bestDistance) then
                        best, bestExponent, bestMantissa, bestDistance = enemy, exponent, mantissa, distance
                    end
                end
            end
        end
    end
    -- Count death before replacing a target between attack-worker steps.
    if target and target.Parent == f and Enemies.Dead(target) then app.Kills += 1 end
    chooseTarget(best, now)
    app.HighestHPScan = {Time = now, Candidates = candidates, Radius = config.HighestHPRange,
        InstanceId = best and best.Name, HP = best and hpKey(best), Distance = best and bestDistance}
    return best
end
local function mapOptions()
    local list, found = {{id = "All", label = "All loaded islands"}}, {}
    local f = folder()
    for _, enemy in ipairs(f and f:GetChildren() or {}) do
        local id = enemy:GetAttribute("MapId")
        if id ~= nil then found[tostring(id)] = true end
    end
    local ids = {}
    for id in pairs(found) do table.insert(ids, id) end
    table.sort(ids, function(a, b) return (tonumber(a) or math.huge) < (tonumber(b) or math.huge) end)
    for _, id in ipairs(ids) do table.insert(list, {id = id, label = "Island " .. id}) end
    return list
end
function app.SetFarm(value, reason,owner)
    if not owner and not reason and app.LimitBreaker and app.LimitBreaker.Job.Enabled then app.Features.Enable("farm/limitbreaker",false)end
    if app.FarmSession and app.FarmSession.Owner and app.FarmSession.Owner~=owner then app.FarmSession.Cancel()end
    app.Running = value == true
    app.StopReason = not app.Running and (reason or "Paused by user") or nil
    target, activeMap, nextMap, nextHighestScan = nil, nil, 0, 0
    placedTarget, placedCharacter, placedPosition, placedEnemyPosition = nil, nil, nil, nil
    status(app.Running and "Finding enemies..." or ("Farm paused: " .. app.StopReason))
    refresh()
end
local function farmStep()
    app.FarmLastTick=os.clock()
    if app.Features then
        local allowed,owner=app.Features.Policy.Allow("farm/worker")
        if not allowed then status("Waiting for activity: "..tostring(owner));return end
    end
    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not root or not hum or hum.Health <= 0 then target = nil; status("Waiting for respawn"); return end
    if lp.GameplayPaused or lp:GetAttribute("Mounted") or lp:GetAttribute("ManorHidden") then
        target = nil; status("Paused: loading, mounted or hidden"); return
    end
    local f, now = folder(), os.clock()
    if not f then status("Waiting for enemy hitboxes"); return end
    local highest,map,cycle=farmValue("HighestHP"),farmValue("Map"),farmValue("CycleIslands")
    if highest then
        -- Nearby mode uses the current position; island cycling would move its search area.
        activeMap = map ~= "All" and map or nil
        nextMap = 0
    elseif map ~= "All" then activeMap = map
    elseif cycle and RS:GetAttribute("Dungeon") ~= true and now >= nextMap then
        local opts = mapOptions()
        local index = 1
        for i, entry in ipairs(opts) do if entry.id == activeMap then index = i end end
        activeMap = #opts > 1 and opts[(index - 1) % (#opts - 1) + 2].id or nil
        nextMap, target = now + config.IslandSeconds, nil
    elseif not cycle or RS:GetAttribute("Dungeon") == true then activeMap = nil end
    if target and (not alive(target)or not matchesObjective(target)or(activeMap and tostring(target:GetAttribute("MapId")) ~= activeMap)) then
        if target.Parent == f and Enemies.Dead(target) then app.Kills += 1 end
        target = nil
    end
    if highest and now >= nextHighestScan then app.Actions.ScanHighestHP() end
    if highest and not target then
        status("No eligible enemies within " .. config.HighestHPRange .. " studs; scanning each second")
        return
    end
    if not target then
        local distance = math.huge
        for _, enemy in ipairs(f:GetChildren()) do
            if alive(enemy)and matchesObjective(enemy)and(skipped[enemy] or 0) <= now
                and (activeMap == nil or tostring(enemy:GetAttribute("MapId")) == activeMap)
                and (farmValue("IncludeBosses")or not isBoss(enemy))then
                local d = (enemy.Position - root.Position).Magnitude
                if d < distance then target, distance = enemy, d end
            end
        end
        if not target then
            if map=="All"and cycle then nextMap = 0 end
            status("No eligible enemies loaded; waiting")
            return
        end
        since, progressAt, lastHP, petAt = now, now, hpKey(target), 0
    end
    local hp = hpKey(target)
    if hp ~= lastHP then lastHP, progressAt = hp, now end
    if not highest and(now - progressAt > config.StallSeconds or now - since > 120)then
        skipped[target] = now + 30; target = nil; status("Skipped a stalled / slow target"); return
    end
    if not positionForAttack(char, hum, root, target, now) then return end
    status("Target " .. tostring(target:GetAttribute("Id") or target.Name) .. " | island "
        .. tostring(target:GetAttribute("MapId") or target:GetAttribute("Type") or "dungeon") .. " | HP " .. hp)
    if config.PetAttack and Pets and type(Pets.AutoEnemy) == "function" and now >= petAt then
        petAt = now + 1
        nativeCall(Pets.AutoEnemy,target)
        app.NativePetCalls=(app.NativePetCalls or 0)+1
    end
    if app.Running and not app.Destroyed and alive(target) and lp.Character == char then
        nativeCall(Weapons.Click,{UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.Unknown}, false, true, true)
        app.AttackCalls += 1;app.LastAttackAt=os.clock()
    end
end

-- QUESTS: data is grouped by category; the ID is the data key, not q.Id.
local categories = {"Daily", "Weekly", "Normal", "PassDaily", "PassWeekly"}

local function questRows()
    local rows = {}
    for _, category in ipairs(categories) do
        local data = ClientData.Get("Quests", category)
        for id, quest in pairs(type(data) == "table" and data or {}) do
            if type(quest) == "table" then
                local info = QuestInfo and QuestInfo[category] and QuestInfo[category][quest.Name or id]
                table.insert(rows, {id = id, category = category, data = quest, info = info,
                    key = category .. "." .. tostring(id), name = info and info.Name or quest.Name or tostring(id)})
            end
        end
    end
    table.sort(rows, function(a, b) return a.key < b.key end)
    return rows
end
function app.Actions.ClaimQuests()
    local count = 0
    for _, q in ipairs(questRows()) do
        if app.Destroyed then break end
        if app.Features then app.Features.ObserveQuest(q.category,q.id,q.data)end
        if(config.SelectedQuests[q.key]or config.SelectedQuests[q.category.."."..tostring(q.data.Name or q.id)])and q.data.Completed == true and q.data.Claimed ~= true
            and q.info and q.info.NeedClaim == true then
            local sent=app.Features and app.Features.SubmitQuest(q.category,q.id)
            if sent then count+=1 end
        end
    end
    return count
end
local function itemAmount(id)
    local item = ClientData.Get("Inventory", "Items", id)
    return type(item) == "table" and tonumber(item.Amount) or 0
end
function app.Actions.ResetBoard(category)
    local sent,reason=app.QuestBoards.Try(category,false)
    status(reason)
    return sent,reason
end

-- TEAMS: these are saved team IDs; slot numbers 1..11 were invented in the old script.
local function teamOptions()
    local result = {{id = "", label = "Do not change team"}}
    for id, team in pairs(ClientData.Get("Teams") or {}) do
        table.insert(result, {id = tostring(id), label = type(team) == "table" and tostring(team.Name or id) or tostring(id)})
    end
    return result
end
function app.Actions.EquipTeam()
    if config.Team == "" then return end
    for id in pairs(ClientData.Get("Teams") or {}) do
        if tostring(id) == config.Team then fire("Teams", {Action = "Equip", TeamId = id}); return end
    end
    error("Selected saved team no longer exists")
end
function app.Actions.EquipBest()
    if QuickEquip and QuickEquip.IsOpen and QuickEquip.IsOpen() then
        assert(QuickEquip.Run("Shadows"), "Quick Equip is on cooldown")
        return
    end
    assert(PlayerData and GuiFunctions and Extra, "Pet sorting modules unavailable")
    local candidates = {}
    for id, pet in pairs(PlayerData.BuildMap("Pets")) do
        local info = PlayerData.GetInfo("Pets", pet)
        if pet.InExp ~= true and info then
            table.insert(candidates, {id = id, order = GuiFunctions.LayoutOrderPets("GetOrder", "Damage", {
                Equipped = false, PetFolder = pet, PetId = id, PetInfo = info})})
        end
    end
    table.sort(candidates, function(a, b) return a.order < b.order end)
    local ids = {}
    for i = 1, math.min(Extra.GetMaxPets(lp), #candidates) do ids[i] = candidates[i].id end
    assert(#ids > 0, "No eligible pets to equip")
    countedPet:Fire({Event = "EquipBest", Pets = ids})
end

-- PARTY ENTRY: use real mode actions and wait for a room acknowledgement.
local partyAt, teamAt = 0, 0
local function difficultyOptions()
    local result = {}
    if config.Mode == "trial" and TrialInfo then
        for _, name in ipairs(TrialInfo.Order or {}) do
            if TrialInfo.Difficulties and TrialInfo.Difficulties[name] then table.insert(result, {id = name, label = name}) end
        end
    end
    return result
end
local function keyOptions()
    local result = {}
    for id, info in pairs(KeyInfo or {}) do
        if type(info) == "table" and (itemAmount(id) or 0) > 0 then
            table.insert(result, {id = id, label = tostring(info.Name or id)})
        end
    end
    table.sort(result, function(a, b) return a.label < b.label end)
    return result
end
local function conflictingRoom(action)
    if not Party then return false end
    for _, mode in pairs(modes) do
        if mode.Action and mode.Action ~= action and Party.GetRoom(mode.Action) then return true end
    end
    return false
end
function app.Actions.OpenParty()
    assert(PartyShared and type(PartyShared.Open) == "function", "Native party UI module unavailable")
    assert(PartyShared.Open(config.Mode), "The native party window is unavailable")
    if app.UI and app.UI.Frame.Visible then app.UI.Toggle() end
end
function app.Actions.PartyStep()
    if app.Features then local allowed,owner=app.Features.Policy.Allow("legacy/party");if not allowed then status("Party waiting for "..tostring(owner));return end end
    assert(Party and modes[config.Mode], "Select an available party mode")
    if RS:GetAttribute("Dungeon") == true or lp:GetAttribute("Teleporting") == true then return end
    local mode, now = modes[config.Mode], os.clock()
    assert(mode.Action, "Use the native window to choose this mode's floor / checkpoint")
    assert(not conflictingRoom(mode.Action), "Already in another party; leave it in the game UI first")
    if now < partyAt then return end
    partyAt = now + 10
    local room = Party.GetRoom(mode.Action)
    if not room then
        if config.Team ~= "" and now >= teamAt then app.Actions.EquipTeam(); teamAt = now + 30 end
        if config.Mode == "key" then
            assert(KeyInfo and KeyInfo[config.Key] and (itemAmount(config.Key) or 0) > 0, "Choose an owned dungeon key")
            fire(mode.Action, {Action = "SelectKey", Key = config.Key})
        else
            assert(config.Mode == "trial" or config.Mode == "dungeon", "Create this mode in its native window first")
            fire(mode.Action, {Action = "Create"})
        end
        status("Party creation requested; waiting for server acknowledgement")
        return
    end
    assert(room.Leader == lp.UserId, "Only the party leader can start it")
    assert(type(room.Members) == "table" and #room.Members == 1, "Auto-start requires a solo party")
    if room.Locked == true then status("Party locked / starting"); return end
    local data = {Action = "Start", Dungeon = room.Leader}
    if config.Mode == "trial" then
        assert(TrialInfo and TrialInfo.Difficulties and TrialInfo.Difficulties[config.Difficulty], "Invalid trial difficulty")
        data.Diff = config.Difficulty
    else
        assert(config.Mode == "dungeon" or config.Mode == "key", "Choose difficulty / floor in the native party window")
    end
    fire(mode.Action, data)
    status("Start requested; the server decides eligibility and entry")
end

-- Teleport continuation reloads the full hub file, never an empty self-queuing stub.
local function armTeleport()
    if not config.AutoExecute or app.Destroyed or env.__SpidyV2Queued==VERSION then return end
    local queue = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
    assert(type(queue) == "function" and type(readfile) == "function", "Executor lacks teleport queue/readfile")
    local bootstrap=requireModule("core/Bootstrap")
    local path=bootstrap.Choose(readfile,{FOLDER.."/dist/SpidyHub.lua",SOURCE_PATH},VERSION)
    assert(save(),"Could not save AutoExecute preferences")
    local boot=bootstrap.Build(PREF_PATH,path,7074860883,VERSION,game.JobId)
    queue(boot)
    env.__SpidyV2Queued = VERSION
end
function app.Actions.PrepareContinuation()
    assert(app.Continuation and app.Continuation.Available(),"Automatic dungeon combat requires teleport continuation support")
    local beforeAuto,beforeResume=config.AutoExecute,app.Continuation.Settings.ResumeAfterTeleport
    config.AutoExecute=true;app.Continuation.Settings.ResumeAfterTeleport=true
    local ok,err=pcall(armTeleport)
    if not ok then
        config.AutoExecute=beforeAuto;app.Continuation.Settings.ResumeAfterTeleport=beforeResume
        save();error(err,2)
    end
end
function app.Actions.ReturnToWorld()
    app.Actions.PrepareContinuation()
    assert(app.Continuation.Capture(131604490933694),"Could not capture the continuing objective")
    app.FarmSession.Suspend("Returning after quest objective")
    game:GetService("TeleportService"):Teleport(131604490933694,lp)
end


-- Session module factory (bundled from SpidyHub-Session.luau).
app.Session = requireModule("misc/Session")({app = app, player = lp,
    gui = game:GetService("GuiService"), virtual = game:GetService("VirtualUser"),
    teleport = game:GetService("TeleportService"), clock = os.clock,
    connect = connect, arm = armTeleport, placeId = game.PlaceId,
    pause = function(reason,destination)
        if app.Continuation then app.Continuation.Capture(destination)end
        if app.FarmSession then app.FarmSession.Suspend(reason)else app.SetFarm(false,reason)end;config.AutoParty=false
    end})

-- UI construction after action declarations avoids accidental global function lookups.
local farm = tab("farm", "Farm")
toggle(farm, "Auto farm", function() return app.Running end, app.SetFarm)
choice(farm, "Sword attack attempt rate", function()
    return {{id = 1, label = "x1"}, {id = 2, label = "x2"}, {id = 4, label = "x4"}}
end, function() return config.SwordRate end, function(value) config.SwordRate = value end)
label(farm, "x2 / x4 checks for a sword attack more often. Built-in cooldowns still decide actual hits; damage is not multiplied.")
choice(farm, "Sword swing animation speed (visual)", function()
    return {{id = 1, label = "x1 normal"}, {id = 2, label = "x2"}, {id = 4, label = "x4"}, {id = 6, label = "x6"}}
end, function() return config.SwingSpeed end, app.Actions.SetSwingSpeed)
label(farm, "Visual speed applies to sword swings during farming and manual attacks. x1 restores the game's playback rate; damage and cooldowns stay unchanged.")
toggle(farm, "Target highest remaining HP in range", function() return config.HighestHP end, function(value)
    config.HighestHP = value
    target, activeMap, nextMap, nextHighestScan = nil, nil, 0, 0
end)
numeric(farm, "Highest-HP scan radius (studs; rescan every 1 second)", "HighestHPRange", 10, 5000)
label(farm, "Highest-HP mode repeatedly switches to the strongest remaining eligible nearby target. Island cycling pauses while this mode is enabled.")
setting(farm, "Include bosses", "IncludeBosses")
setting(farm, "Cycle loaded islands", "CycleIslands")
setting(farm, "Send pets to target", "PetAttack")
choice(farm, "Island", mapOptions, function() return config.Map end, function(value)
    config.Map = value; target, activeMap, nextMap = nil, nil, 0
end)
numeric(farm, "Distance from target (2-6 studs)", "Distance", 2, 6)
numeric(farm, "Seconds on each loaded island", "IslandSeconds", 10, 600)
numeric(farm, "Skip target after no HP change (seconds)", "StallSeconds", 5, 120)
button(farm, "Rescan / clear skipped enemies", function() table.clear(skipped); target, activeMap, nextMap = nil, nil, 0 end)
label(farm, function() return "Observed target deaths: " .. app.Kills .. " | Attack calls: " .. app.AttackCalls .. " | Retries: " .. app.FarmRetries end)
label(farm, "Only loaded islands can be cycled. Rank, damage, streaming and server movement checks still apply.")

local quests = tab("quests", "Quests")
setting(quests, "Auto claim selected completed quests", "AutoClaim")
button(quests, "Claim selected now", function() status("Sent " .. app.Actions.ClaimQuests() .. " claim requests") end)
local questSelection = ""
choice(quests, "Quest", function()
    local options = {}
    for _, q in ipairs(questRows()) do table.insert(options, {id = q.key, label = q.category .. " / " .. q.name}) end
    return options
end, function() return questSelection end, function(value) questSelection = value end)
toggle(quests, "Selected quest included", function() return config.SelectedQuests[questSelection] == true end, function(value)
    assert(questSelection ~= "", "Choose a quest first")
    config.SelectedQuests[questSelection] = value or nil
end)
label(quests, function()
    local n = 0; for _, enabled in pairs(config.SelectedQuests) do if enabled then n += 1 end end
    return "Selected quests: " .. n .. ". Resets replace the WHOLE board, not one quest."
end)
setting(quests, "Auto reset fully finished Daily board (spends tickets)", "ResetDaily")
setting(quests, "Auto reset fully finished Weekly board (spends tickets)", "ResetWeekly")
numeric(quests, "Keep at least this many tickets", "ResetReserve", 0, 100000)
label(quests, function() return "Tickets: " .. tostring(itemAmount("Ticket") or 0) .. " | Reset tickets reserved: " .. app.ResetSpent end)

local dungeon = tab("party", "Party")
choice(dungeon, "Mode", function()
    local options = {}
    for id, mode in pairs(modes) do table.insert(options, {id = id, label = mode.Name or id}) end
    table.sort(options, function(a, b) return a.label < b.label end)
    return options
end, function() return config.Mode end, function(value) config.Mode = value; config.AutoParty = false; partyAt = 0 end)
choice(dungeon, "Trial difficulty", difficultyOptions, function() return config.Difficulty end, function(value) config.Difficulty = value end)
choice(dungeon, "Owned dungeon key", keyOptions, function() return config.Key end, function(value) config.Key = value end)
choice(dungeon, "Saved team", teamOptions, function() return config.Team end, function(value) config.Team = value end)
button(dungeon, "Equip selected saved team (F5)", app.Actions.EquipTeam)
button(dungeon, "Open native party controls (F3)", app.Actions.OpenParty)
button(dungeon, "Request create/start selected party (F4)", app.Actions.PartyStep)
setting(dungeon, "Auto create/start solo portal, key or trial party", "AutoParty")
label(dungeon, "Portal runes, castle floors, rift levels and other mode-specific setup use native party controls. No invented dungeon names or difficulty IDs.")

local petsPage = tab("pets", "Pets")
setting(petsPage, "Auto equip best pets every 15 seconds", "AutoEquip")
button(petsPage, "Equip best pets now", app.Actions.EquipBest)
label(petsPage, function()
    local equipped = ClientData.Get("Equips", "Pets") or {}
    local n = 0; for _ in pairs(equipped) do n += 1 end
    return "Equipped pets: " .. n .. " | MaxPetEquips: " .. tostring(lp:GetAttribute("MaxPetEquips") or "unknown")
end)
button(petsPage, "Open native weapon inventory", function()
    assert(GuiFunctions and type(GuiFunctions.OpenFrame) == "function", "Game menu API unavailable")
    -- The native weapons menu owns server state; Weapons.Draw() is a visual event handler.
    GuiFunctions.OpenFrame("Inventory", "Menus")
    if app.UI and app.UI.Frame.Visible then app.UI.Toggle() end
    status("Use the weapon controls in the native inventory")
end)
button(petsPage, "Refresh weapon animations", function()
    assert(type(Weapons.UpdateAnims) == "function", "Animation API unavailable")
    Weapons.UpdateAnims()
end)

local guild = tab("guild", "Guild")
button(guild, "Open native guild controls", function()
    assert(Windows and type(Windows.Open) == "function", "Native window API unavailable")
    Windows.Open("guilds")
    if app.UI and app.UI.Frame.Visible then app.UI.Toggle() end
end)
button(guild, "Refresh guild snapshot", function()
    assert(GuildState and GuildState.Request, "Guild module unavailable")
    GuildState.Request("Snapshot")
    status("Guild snapshot requested")
end)
button(guild, "Claim guild mission rewards", function()
    assert(GuildState and GuildState.InGuild(), "Not in a guild")
    GuildState.Request("ClaimMissions")
    status("Guild mission claims requested")
end)
label(guild, "Guild upgrades, boss summons and milestone purchases use native guild controls with the game's prices, permissions and confirmations.")

local system = tab("misc", "Misc")
label(system, "SESSION")
toggle(system, "Anti-AFK (idle input)", function() return config.AntiAFK end, app.Session.SetAntiAFK)
label(system, function() return "Anti-AFK: " .. app.Session.IdleStatus end)
toggle(system, "Auto reconnect after connection loss", function() return config.AutoReconnect end, app.Session.SetReconnect)
numeric(system, "Reconnect delay (seconds)", "ReconnectDelay", 5, 120)
numeric(system, "Maximum reconnect attempts", "ReconnectAttempts", 1, 5)
setting(system, "Reconnect to main place", "ReconnectMain")
label(system, function() return "Reconnect: " .. app.Session.ReconnectStatus end)
label(system, "Reconnect handles connection errors with bounded retries. It cannot restore a closed Roblox process or guarantee private-instance entry.")
toggle(system, "Auto execute after teleport / rejoin", function() return config.AutoExecute end, function(value)
    config.AutoExecute = value
    if value then
        local ok, err = pcall(armTeleport)
        if not ok then config.AutoExecute = false; error(err) end
    end
end)
label(system, "For teleport reload: save this full file in the executor workspace as SpidyHub/SpidyHub.lua. The destination hub starts paused.")
label(system, function() return "Auto execute: " .. (config.AutoExecute and (env.__SpidyV2Queued and "queued" or "pending") or "off") end)
label(system, "CLIENT CHECKS: no bypass is installed or verified. Client inspection cannot validate server-only checks.")
button(system, "Save preferences", function() assert(save(), "Executor file saving unavailable"); status("Preferences saved") end)
button(system, "Print diagnostics", function()
    print("[SpidyHub diagnostics]", VERSION, "universe", game.GameId, "place", game.PlaceId,
        "loaded", ClientData.IsLoaded(), "partyUI", PartyShared ~= nil,
        "trialInfo", TrialInfo ~= nil, "pets", Pets ~= nil, "lastError", app.LastError,
        "reconnect", app.Session.ReconnectStatus, "idle", app.Session.IdleStatus)
end)
button(system, "Unload hub and stop all workers", function() app.Destroy() end)
label(system,function()
    local keys=app.Features and app.Features.Keybinds.Settings or Preferences.Input.Defaults
    return keys.FarmKey.." farm | "..keys.PartyWindowKey.." party | "..keys.PartyStepKey.." party step | "..keys.EquipTeamKey.." team | "..keys.HideKey.." visibility | "..keys.PanicKey.." stop all"
end)

function app.Destroy(reason)
    if app.Destroyed then return end
    app.CleanupReason=reason
    if reason~="replace" then
        if app.Continuation then app.Continuation.Cancel() end
        config.AutoExecute=false;save()
    end
    if app.NativeAFK then pcall(app.NativeAFK.Destroy)end
    restoreSwingSpeeds()
    for _, name in ipairs({"UI", "Features"}) do
        local component=app[name]
        if component then local ok,err=pcall(component.Destroy);if not ok then report(err) end end
    end
    app.Destroyed, app.Running = true, false
    config.AutoParty, config.AutoClaim, config.AutoEquip, config.ResetDaily, config.ResetWeekly = false, false, false, false, false
    for _, c in ipairs(app.Connections) do c:Disconnect() end
    local current = coroutine.running()
    for _, thread in ipairs(app.Workers) do if thread ~= current then pcall(task.cancel, thread) end end
    gui:Destroy()
    if env.SpidyHub == app then env.SpidyHub = nil end
    print("[SpidyHub] Unloaded; all hub workers disconnected.")
end

-- Bundled factories preserve module function boundaries without requiring downloads.
local CastleState=requireModule("dungeon/CastleState")
app.Features = requireModule("core/Features")({loadingScreens=loadingScreens,app=app,bridge=Bridge,indexer=indexer,data=ClientData,http=Http,windows=Windows,fire=fire,
    questClaims=old and old.Features and old.Features.QuestClaims,
    modeCatalog=uiModule("Config","Modes"),party=Party,partyConfig=PartyConfig,player=lp,rs=RS,order=hpOrder,pet=countedPet,extra=Extra,
    gameData=(uiModule("Common","NewUI")or{}).GAME_DATA,
    castleCleared=function()return CastleState.MessageComplete(RS:GetAttribute("DungeonMessage"))end,
    castleEnemyCount=function()local enemies=folder();if not enemies then return nil end;local count=0;for _,enemy in ipairs(enemies:GetChildren())do if alive(enemy)then count+=1 end end;return count end,
    captureEntry=function(mode)if app.DungeonIntent then app.DungeonIntent.Sync()end;assert(app.Continuation.Capture((mode=="heavenly"or mode=="infernal")and 128336380114944 or 0,true),"Could not save dungeon continuation")end,
    afterRequest=function()if app.DungeonIntent then app.DungeonIntent.Sync()end end,
    inputSchema=Preferences.Input,save=save,clock=os.clock,wallClock=os.time,connect=connect,runService=game:GetService("RunService"),release=module(shared,"Release",true),calendar=module(shared,"Calendar",true),passRules=module(shared,"PassRules",true),requireModule=requireModule})
local NativeCommon=uiModule("Common","NewUI")
local function currentIsland()
    local char=lp.Character;local root=char and char:FindFirstChild("HumanoidRootPart")
    local extra=workspace:FindFirstChild("__Extra");local spawns=extra and extra:FindFirstChild("__Spawns")
    if not root or not spawns then return nil end
    local best,distance=nil,math.huge
    for _,spawn in ipairs(spawns:GetChildren())do
        if spawn:IsA("BasePart")then local d=(spawn.Position-root.Position).Magnitude;if d<distance then best,distance=spawn.Name,d end end
    end
    return best
end
app.WorldTravel=requireModule("core/WorldTravel")({app=app,features=app.Features,clock=os.clock,
    world=function()return tonumber(RS:GetAttribute("World"))end,inDungeon=function()return RS:GetAttribute("Dungeon")==true end,
    release=module(shared,"Release",true),worldRanks=NativeCommon and NativeCommon.WORLD_RANKS,
    atIsland=function(id)return currentIsland()==id end,
    hasSpawn=function(id)local extra=workspace:FindFirstChild("__Extra");local spawns=extra and extra:FindFirstChild("__Spawns");return spawns and spawns:FindFirstChild(id)~=nil end,
    prepare=function()app.Actions.PrepareContinuation();assert(app.Continuation.Capture(0,true),"Could not save world travel continuation")end,fire=fire})
app.QuestBoards=requireModule("farm/QuestBoards")({app=app,features=app.Features,products=Products,fire=fire,clock=os.clock})
app.Gates = requireModule("dungeon/Gates")({features=app.Features,party=Party,player=lp})
app.Runs = requireModule("dungeon/Runs")({app=app,features=app.Features,bridge=Bridge,connect=connect,fire=fire,player=lp,rs=RS,teleport=game:GetService("TeleportService")})
app.Grind = requireModule("grind/Controller")({app=app,features=app.Features,rs=RS,player=lp,partyConfig=PartyConfig,save=save,teleport=game:GetService("TeleportService"),mainPlace=131604490933694})
app.FarmSession=requireModule("farm/Session")(app,app.Features)
app.DungeonCombat=requireModule("dungeon/Combat")({app=app,features=app.Features,partyConfig=PartyConfig,clock=os.clock,
    inDungeon=function()return RS:GetAttribute("Dungeon")==true end,
    attribute=function(key)return RS:GetAttribute(key)end,playerAttribute=function(key)return lp:GetAttribute(key)end,
    activity=function()
        local text=app.Status or"Waiting for targets"
        if app.Session.Teleporting then return "Waiting","Teleport in progress"end
        if text:sub(1,7)=="Target "and app.Running then return "Running",text.." · attacks "..app.AttackCalls end
        return "Waiting",text
    end})
app.NativeAFK=requireModule("dungeon/NativeAFK")({app=app,features=app.Features,clock=os.clock,save=save,
    complete=function()
        return(tonumber(RS:GetAttribute("CurrentRoom"))or 0)>=(tonumber(RS:GetAttribute("MaxDGRoom"))or 1000)
            and CastleState.MessageComplete(RS:GetAttribute("DungeonMessage"))
    end,
    floor=function()return RS:GetAttribute("CurrentRoom")end,
    enterPortal=function(_,attempt)
        for _,enemy in ipairs(folder()and folder():GetChildren()or{})do if alive(enemy)then return false end end
        local main=workspace:FindFirstChild("__Main");local world=main and main:FindFirstChild("__World")
        local root=lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
        if not world or not root then return false end
        for _,prompt in ipairs(world:GetDescendants())do
            if prompt:IsA("ProximityPrompt")and prompt.Enabled and prompt.ActionText:lower()=="next floor"
                and prompt.Parent:IsA("BasePart")then
                local part=prompt.Parent
                if(root.Position-part.Position).Magnitude>math.max(3,prompt.MaxActivationDistance-3)then
                    root.CFrame=part.CFrame*CFrame.new(0,0,-6)
                    return false,"Approaching native next-floor portal"
                end
                if attempt and attempt>=2 and type(fireproximityprompt)=="function"then
                    fireproximityprompt(prompt,prompt.HoldDuration+.25)
                else
                    prompt:InputHoldBegin()
                    task.delay(prompt.HoldDuration+.25,function()pcall(function()prompt:InputHoldEnd()end)end)
                end
                return true,"Requested native next-floor portal; waiting for floor acknowledgement"
            end
        end
        return false
    end,
    castleMode=function()
    if RS:GetAttribute("IsHeavenCastle")==true then return "heavenly"end
    if RS:GetAttribute("IsCastle")==true then return "infernal"end
end})
app.Progression = requireModule("farm/Progression")({app=app,features=app.Features})
app.Dungeon = requireModule("dungeon/View")({app=app,features=app.Features,partyConfig=PartyConfig,requireModule=requireModule,clock=os.clock})
local function describe(enemy)return {Id=enemy:GetAttribute("Id"),Model=enemy:GetAttribute("Model"),MapId=enemy:GetAttribute("MapId")}end
app.LimitBreaker=requireModule("farm/LimitBreaker")({app=app,features=app.Features,planner=requireModule("farm/QuestPlan"),clock=os.clock,describe=describe,
    travel=app.WorldTravel,
    returnToWorld=app.Actions.ReturnToWorld,
    inDungeon=function()return RS:GetAttribute("Dungeon")==true end,targets=function()
        local result={};for _,enemy in ipairs(folder()and folder():GetChildren()or{})do
            if alive(enemy)then table.insert(result,describe(enemy))end
        end;return result
    end})
app.TicketRefill=requireModule("farm/TicketRefill")({app=app,features=app.Features,clock=os.clock,wallClock=os.time,serverTime=function()return workspace:GetServerTimeNow()end,
    ticketCapacity=function()return Extra and Extra.GetMaxCapacity and Extra.GetMaxCapacity(lp,"Ticket")end,
    world=function()return tonumber(RS:GetAttribute("World"))end,backWorld=function()return RS:GetAttribute("BackWorld")end,
    inDungeon=function()return RS:GetAttribute("Dungeon")==true end,release=module(shared,"Release",true),save=save,
    returnWorld=function()app.Actions.ReturnToWorld()end,homeWorld=app.WorldTravel.EnsureWorld,
    equipTeam=function(id)
        assert((ClientData.Get("Teams")or{})[id]~=nil,"Selected refill team is no longer available")
        fire("Teams",{Action="Equip",TeamId=id})
    end})
app.UI = requireModule("ui/Shell")({app=app,features=app.Features,gui=gui,legacy=tabPages,http=Http,input=Input,
    navigation=Navigation,preferences=Preferences,requireModule=requireModule,
    connect=connect,safe=safe,report=report,save=save,status=status,
    modes=modes,keyOptions=keyOptions,teamOptions=teamOptions,partyConfig=PartyConfig})
app.Continuation = requireModule("core/Continuation")({app=app,features=app.Features,castleResetAcknowledged=app.Features.CastleResetAcknowledged,save=save,report=report,userId=lp.UserId,universeId=game.GameId,jobId=game.JobId,placeId=game.PlaceId,wallClock=os.time,inDungeon=function()return RS:GetAttribute("Dungeon")==true end,available=function()
    local queue=queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
    return type(queue)=="function" and type(readfile)=="function" and type(writefile)=="function"
end})
app.DungeonIntent=requireModule("dungeon/Intent")({app=app,features=app.Features,save=save,
    jobId=game.JobId,userId=lp.UserId,universeId=game.GameId})
main.Visible=false
restore.Visible=false
statusLabel=app.UI.Status

local function worker(name, interval, callback, onError, retryDelay)
    local thread = task.spawn(function()
        while not app.Destroyed do
            task.wait(type(interval) == "function" and interval() or interval)
            if app.Destroyed then break end
            local ok, err = performance.Run(name,callback)
            if not ok then
                if onError then onError(err) end
                report(err)
                if retryDelay and not app.Destroyed then
                    status("Farm retrying in " .. retryDelay .. " seconds: " .. tostring(err):match("[^\n]+"))
                    task.wait(retryDelay)
                end
            end
        end
    end)
    table.insert(app.Workers, thread)
end
local shortcutActions={
    FarmKey=function()app.SetFarm(not app.Running)end,
    PartyWindowKey=app.Actions.OpenParty,PartyStepKey=app.Actions.PartyStep,EquipTeamKey=app.Actions.EquipTeam,
    HideKey=minimize,
    PanicKey=function()
        app.UI.StopAll()
        if not app.UI.Frame.Visible then app.UI.Toggle()end
        assert(save(),"Automation stopped locally; could not persist the stopped settings")
        status("All automation stopped")
    end,
}
connect(Input.InputBegan,function(input,processed)
    local field=app.Features.Keybinds.Resolve(input.KeyCode.Name,processed,Input:GetFocusedTextBox()~=nil)
    if field and shortcutActions[field]then safe(shortcutActions[field])end
end)
connect(lp.CharacterAdded, function() target = nil end)
connect(lp.OnTeleport, function(state,placeId)
    if state ~= Enum.TeleportState.Failed then
        app.Session.Teleporting = true
        if app.Continuation then safe(app.Continuation.Capture,placeId,true) end
        app.FarmSession.Suspend("Teleport started")
        config.AutoParty = false
        safe(armTeleport)
    elseif state == Enum.TeleportState.Failed then
        app.Session.Teleporting = false
        if app.Continuation then safe(app.Continuation.Failed) end
    end
end)
connect(lp:GetAttributeChangedSignal("Teleporting"),function()
    if lp:GetAttribute("Teleporting")==true and app.Config.AutoExecute and app.Continuation then
        safe(app.Continuation.Capture,0,true)
    end
end)
local function recoverFarm(err)
    app.LastFarmError = tostring(err)
    app.FarmRetries += 1
    status("Combat retry: "..(app.LastFarmError:match("^[^\n]+")or app.LastFarmError))
    target = nil
end
worker("farm",function() return app.Running and 0.15 / config.SwordRate or 0.5 end,
    function() if app.Running then farmStep() end end, recoverFarm, 2)
worker("highestHP",function()return app.Running and farmValue("HighestHP")and 0.1 or 0.5 end, function()
    if app.Running and farmValue("HighestHP")and os.clock() >= nextHighestScan then app.Actions.ScanHighestHP() end
end, recoverFarm, 2)
worker("quests",function()return (config.AutoClaim or config.ResetDaily or config.ResetWeekly)and .25 or 1 end, function()
    if config.AutoClaim then app.Actions.ClaimQuests() end
    for _,category in ipairs({"Daily","Weekly"})do
        app.QuestBoards.Observe(category)
        if config["Reset"..category]then
            local sent,reason=app.QuestBoards.Try(category,false)
            if sent then status(reason)end
        end
    end
end, function() config.AutoClaim, config.ResetDaily, config.ResetWeekly = false, false, false end)
worker("party",2, function() if config.AutoParty then app.Actions.PartyStep() end end, function() config.AutoParty = false end)
worker("equipment",15, function() if config.AutoEquip and app.Features.Policy.Allow("farm/equipment")then app.Actions.EquipBest() end end, function() config.AutoEquip = false end)
worker("legacyUI",0.5, refresh)
worker("animations",function()return config.SwingSpeed==1 and 1 or 0.1 end,function()
    if config.SwingSpeed~=1 then app.Actions.UpdateSwingAnimations()end
end, function() config.SwingSpeed = 1; restoreSwingSpeeds() end)
worker("trialWindow",1,app.TicketRefill.CheckWindow)
worker("nativeAFK",.5,app.NativeAFK.Step)
worker("dungeonIntent",1,app.DungeonIntent.Step)
worker("session",2, app.Session.Step)
worker("features",0.1, app.Features.Step)
worker("ui",0.5, app.UI.Refresh)
-- Run decisions use the shared feature scheduler.
for _, entry in ipairs({{key = "AutoReconnect", apply = app.Session.SetReconnect}, {key = "AntiAFK", apply = app.Session.SetAntiAFK}}) do
    if config[entry.key] then
        local ok, err = pcall(entry.apply, true)
        if not ok then config[entry.key] = false; report(err) end
    end
end
local restored=app.Continuation and app.Continuation.Restore()
if not restored and app.DungeonIntent then safe(app.DungeonIntent.Restore,queuedArrival)end
if app.DungeonIntent then app.DungeonIntent.Ready=true;safe(app.DungeonIntent.Sync)end
if config.AutoExecute then
    local ok, err = pcall(armTeleport)
    if not ok then config.AutoExecute = false; report(err) end
end
refresh()
performance.StartupMs=(os.clock()-startupAt)*1000
print("[SpidyHub] Ready v" .. VERSION .. ". GameId:", game.GameId, "PlaceId:", game.PlaceId)
app.Modules={Require=requireModule}
return app

end

end
factories["grind/Controller"] = function(requireModule)
-- Ordered, data-driven objectives. All activity is owned by an explicit job.
return function(ctx)
    local app,f=ctx.app,ctx.features
    local grind={}
    grind.Plan=f.Setting("grind/route",{Order={}})
    local s=f.Setting("grind/controller",{Cursor=1,Limit=100,AutoFarm=true,ClaimAchievements=true,ReturnAfterGoal=true,ActiveMode="",ManagedFarm=false,ManagedClaims=false})
    grind.Settings=s
    local pending=app.Config.Features["session/continuation"]
    if not pending or not pending.Pending then s.ActiveMode="";s.ManagedFarm=false;s.ManagedClaims=false end
    function grind.Goal(id)
        assert(f.Modes[id],"Unknown route mode")
        return f.Setting("grind/goal/"..id,{Kind="Collection",Name="",Type="Items",Count=1})
    end
    function grind.Progress(id)
        local goal=grind.Goal(id)
        if goal.Kind=="Item"then
            if goal.Name=="" or not (f.Module("ItemsInfo") or {})[goal.Name]then return false,"Choose a valid item target",false end
            return f.Enough(f.ItemValue(goal.Name),goal.Count),tostring(f.Item(goal.Name)).." / "..goal.Count.." "..goal.Name
        elseif goal.Kind=="Stat"then
            if goal.Name==""then return false,"Choose a GeneralStats field",false end
            local value=f.Data("GeneralStats",goal.Name)
            if value==nil then return false,"GeneralStats field is not present: "..goal.Name,false end
            return f.Enough(value,goal.Count),tostring(value or 0).." / "..goal.Count.." "..goal.Name
        elseif goal.Kind=="Achievement"then
            local defs=f.Module("Achievements") or {};local definition=defs.ACHIEVEMENTS and defs.ACHIEVEMENTS[goal.Name]
            if not definition then return false,"Choose an achievement",false end
            if not definition.Levels or goal.Count>#definition.Levels then return false,"Achievement tier exceeds its catalog",false end
            local tier=tonumber(f.Data("Achievements",goal.Name)) or 0
            return tier>=goal.Count,"Achievement tier "..tier.." / "..goal.Count
        elseif goal.Kind=="Reward"then
            if goal.Name==""then return false,"Choose a reward target",false end
            local owned=f.Owned(goal.Type,goal.Name)
            if owned==nil then return false,"Ownership is not mapped for "..goal.Type,false end
            return owned,goal.Name..(owned and " owned" or " missing")
        elseif goal.Kind=="Collection"then
            local rewards,why=f.Rewards(id)
            if not rewards then return false,tostring(why or "Reward catalog unavailable"),false end
            local count,owned,unknown=0,0,0
            for _,reward in pairs(rewards)do if type(reward)=="table" and reward.Type and reward.Name then
                count+=1;local have=f.Owned(reward.Type,reward.Name)
                if have==nil then unknown+=1 elseif have then owned+=1 end
            end end
            if count==0 then return false,"No collection rewards mapped for this mode",false end
            if unknown>0 then return false,unknown.." reward types need ownership mapping; choose an individual target",false end
            return count==owned,owned.." / "..count.." collection rewards owned"
        end
        return false,"Unsupported objective type",false
    end
    local function stopEntry()
        if s.ActiveMode~=""then f.Enable(s.ActiveMode,false);s.ActiveMode=""end
    end
    function grind.Stop()
        if app.CleanupReason=="replace"then return end
        stopEntry()
        if s.ManagedClaims then f.Enable("claim/Achievements",false);s.ManagedClaims=false end
        if s.ManagedFarm then app.SetFarm(false,"Grind plan paused");s.ManagedFarm=false end
    end
    local function currentMode(id)
        local mode=f.PartyMode(id)
        if mode=="castle"then return ctx.rs:GetAttribute("IsCastle")==true and ctx.rs:GetAttribute("IsHeavenCastle")~=true end
        if mode=="heavenly"then return ctx.rs:GetAttribute("IsHeavenCastle")==true end
        local def=ctx.partyConfig.MODES[mode]
        if def and def.Attr and mode~="key"and ctx.player:GetAttribute(def.Attr)==true then return true end
        if id=="key"and ctx.player:GetAttribute("InDungeonKey")==true then return true end
        return app.LastEntryMode==id
    end
    local function step(j)
        local id=grind.Plan.Order[s.Cursor]
        if not id then
            grind.Stop();f.Enable("grind/controller",false);j.State,j.Reason="Complete","All route objectives completed";return
        end
        local complete,progress,valid=grind.Progress(id)
        if valid==false then grind.Stop();j.State,j.Reason,j.At="Blocked",progress,os.clock()+2;return end
        if complete then
            grind.Stop()
            s.Cursor+=1;j.Used+=1
            assert(ctx.save(),"Could not save route progress")
            if ctx.rs:GetAttribute("Dungeon")==true and s.ReturnAfterGoal then
                assert(app.Config.AutoExecute and app.Continuation and app.Continuation.Settings.ResumeAfterTeleport,"Enable Auto execute and teleport resume before automatic travel")
                j.State,j.Reason,j.At="Waiting","Objective complete; returning to the main place",os.clock()+15
                ctx.teleport:Teleport(ctx.mainPlace,ctx.player)
            else j.State,j.Reason,j.At="Waiting","Objective complete; advancing route",os.clock()+1 end
            return
        end
        if ctx.rs:GetAttribute("Dungeon")==true then
            if not currentMode(id)then grind.Stop();j.State,j.Reason="Blocked","Current instance does not match "..id.."; return to the main place first";return end
            stopEntry()
            if s.AutoFarm and not app.Running then s.ManagedFarm=true;app.SetFarm(true,"Grind objective: "..id)end
            if not s.AutoFarm and s.ManagedFarm then app.SetFarm(false,"Grind farming disabled");s.ManagedFarm=false end
            if s.ClaimAchievements then
                local claim=f.Jobs["claim/Achievements"]
                if not claim then f.ClaimJob("Achievements");claim=f.Jobs["claim/Achievements"]end
                if claim.State=="Off" and claim.Used<(claim.Settings.Limit or 20)then local used=claim.Used;f.Enable("claim/Achievements",true);claim.Used=used;s.ManagedClaims=true end
            end
            if not s.ClaimAchievements and s.ManagedClaims then f.Enable("claim/Achievements",false);s.ManagedClaims=false end
            j.State,j.Reason,j.At="Running",progress,os.clock()+1
            return
        end
        assert(app.Config.AutoExecute and app.Continuation and app.Continuation.Settings.ResumeAfterTeleport and app.Continuation.Available(),"Enable Auto execute and teleport resume for a continuing route")
        local _,child,key=f.PartyRun(id)
        for other,job in pairs(f.Jobs)do if other:sub(1,5)=="mode/"and job.Enabled and other~=s.ActiveMode then
            j.State,j.Reason="Blocked","Another mode entry task is active";return
        end end
        if s.ActiveMode==key then
            j.State,j.Reason,j.At="Waiting",progress.." · "..f.State(key),os.clock()+1
            return
        end
        assert(not child.Enabled,"This mode entry task is already controlled elsewhere")
        assert(child.Used<(child.Settings.Limit or 20),"Mode entry request budget exhausted")
        s.ActiveMode=key;assert(ctx.save(),"Could not save active route entry")
        local used=child.Used;f.Enable(key,true);child.Used=used
        j.State,j.Reason,j.At="Waiting",progress.." · mode entry enabled",os.clock()+1
    end
    grind.Job=f.Register("grind/controller",s,step)
    grind.Job.CounterName="objectives";grind.Job.OnDisable=grind.Stop
    app.Grind=grind
    return grind
end

end
factories["main/init"] = function(requireModule)
-- Select one supported game and serialize concurrent queued/manual startup calls.
return function(import)
    local env=type(getgenv)=="function"and getgenv()or _G
    local key=tostring(game.JobId)
    if env.__SpidyMainLoading==key then return env.SpidyHub end
    env.__SpidyMainLoading=key
    local arrival=env.__SpidyTeleportArrival
    local previousLoading=env.__SpidyLoadingStartup
    local ok,result=xpcall(function()
        local profiles={[7074860883]="games/arise-crossover/App"}
        local target=assert(profiles[game.GameId],"SpidyHub: this game is not supported")
        return import(target)(import,arrival)
    end,debug.traceback)
    env.__SpidyMainLoading=nil
    local loading=env.__SpidyLoadingStartup
    env.__SpidyLoadingStartup=nil
    if not ok then
        if loading and loading~=previousLoading then pcall(loading.Destroy)end
        error(result,0)
    end
    return result
end

end
factories["misc/Keybinds"] = function(requireModule)
return function(env)
    local ctx,f,config=env.ctx,env.f,env.config
    local schema=assert(ctx.inputSchema,"Shortcut schema is missing")
    local defaults=table.clone(schema.Defaults)
    if not config.Features["input/keybinds"]then defaults.HideKey=f.Interface.HideKey end
    local settings=f.Setting("input/keybinds",defaults)
    f.Keybinds=ctx.requireModule("core/Keymap")(schema,settings)
end

end
factories["misc/LoadingScreens"] = function(requireModule)
-- Own rendering changes only; native visibility, countdowns and travel keep running.
return function(ctx)
    local controller={Enabled=false,Destroyed=false,Hidden=0}
    local records=setmetatable({},{__mode="k"})
    local roots=setmetatable({},{__mode="k"})
    local connections={}
    local party,hook,previousHook,nativePanel
    local dedicated=setmetatable({},{__mode="k"})
    local repaired=setmetatable({},{__mode="k"})
    local function connect(signal,fn)
        local connection=signal:Connect(fn);connections[connection]=true;return connection
    end
    local function apply(object,property,value)
        local properties=records[object]
        if not properties then
            properties={};records[object]=properties
            if object.Destroying then
                local cleanup
                cleanup=connect(object.Destroying,function()
                    for _,record in pairs(properties)do
                        record.Connection:Disconnect();connections[record.Connection]=nil;controller.Hidden-=1
                    end
                    cleanup:Disconnect();connections[cleanup]=nil;records[object]=nil
                end)
            end
        end
        local record=properties[property]
        if not record then
            record={Original=object[property],Applied=value};properties[property]=record
            controller.Hidden+=1
            record.Connection=connect(object:GetPropertyChangedSignal(property),function()
                if controller.Enabled and not controller.Destroyed and object[property]~=value then
                    record.Original=object[property];object[property]=value
                end
            end)
        end
        if object[property]~=value then record.Original=object[property];object[property]=value end
    end
    local function appearance(object)
        if object:IsA("GuiObject")then apply(object,"BackgroundTransparency",1);apply(object,"BorderSizePixel",0)end
        if object:IsA("TextLabel")or object:IsA("TextButton")or object:IsA("TextBox")then
            apply(object,"TextTransparency",1);apply(object,"TextStrokeTransparency",1)
        end
        if object:IsA("ImageLabel")or object:IsA("ImageButton")or object:IsA("ViewportFrame")then apply(object,"ImageTransparency",1)end
        if object:IsA("UIStroke")then apply(object,"Transparency",1)end
        if object:IsA("ScrollingFrame")then apply(object,"ScrollBarImageTransparency",1)end
        if object:IsA("CanvasGroup")then apply(object,"GroupTransparency",1)end
    end
    local function panel(object)
        local current,found=object,nil
        while current do
            if dedicated[current]or(current.Name=="TeleportScreen"and current:IsA("ScreenGui"))then return nil end
            if current.Name=="UI_Teleport"and current:IsA("GuiObject")then found=current end
            current=current.Parent
        end
        return found
    end
    local function repairSnapshot(gui)
        if repaired[gui]or not nativePanel then return end
        repaired[gui]=true
        local function copy(source,target)
            for property,record in pairs(records[source]or{})do
                if target[property]==record.Applied then target[property]=record.Original end
            end
            for _,child in ipairs(target:GetChildren())do
                local original=source:FindFirstChild(child.Name)
                if original then copy(original,child)end
            end
        end
        for _,object in ipairs(gui:GetDescendants())do
            if object.Name=="UI_Teleport"and object:IsA("GuiObject")then copy(nativePanel,object)end
        end
    end
    local function inspect(object)
        if not controller.Enabled or controller.Destroyed then return end
        if object.Name=="TeleportScreen"and object:IsA("ScreenGui")then
            dedicated[object]=true;apply(object,"Enabled",false);repairSnapshot(object)
        end
        local source=panel(object)
        if source then nativePanel=source;appearance(object)end
    end
    local function scan(root)
        inspect(root)
        for _,object in ipairs(root:GetDescendants())do inspect(object)end
    end
    local function root(rootObject)
        if not rootObject or roots[rootObject]then return end
        roots[rootObject]=true
        local added=connect(rootObject.DescendantAdded,function(object)
            inspect(object)
            -- A prebuilt subtree can be parented in a single operation.
            if object.Name=="UI_Teleport"or object.Name=="TeleportScreen"then scan(object)end
        end)
        if rootObject.Destroying then
            local cleanup
            cleanup=connect(rootObject.Destroying,function()
                added:Disconnect();connections[added]=nil;cleanup:Disconnect();connections[cleanup]=nil;roots[rootObject]=nil
            end)
        end
        scan(rootObject)
    end
    function controller.Suppress(gui)
        if not controller.Enabled or controller.Destroyed or not gui then return gui end
        if gui:IsA("ScreenGui")then dedicated[gui]=true;apply(gui,"Enabled",false);repairSnapshot(gui)end
        root(gui)
        return gui
    end
    local function detachHook()
        if party and hook and party.TeleportHook==hook then party.TeleportHook=previousHook end
        hook,previousHook=nil,nil
    end
    local function installHook()
        if not party or party.TeleportHook==hook and hook then return end
        local original=party.TeleportHook
        previousHook=original
        hook=function(...)
            if not controller.Enabled or controller.Destroyed then
                if original then return original(...)end
                return nil
            end
            -- Keep the native hook and its countdown/cleanup behavior.
            local gui=original and original(...)or nil
            -- Native Show can add avatars/styles before deferred GUI signals run.
            if nativePanel then scan(nativePanel)end
            if not gui and ctx.newGui then gui=ctx.newGui()end
            return controller.Suppress(gui)
        end
        party.TeleportHook=hook
    end
    function controller.BindParty(value)
        if party~=value then detachHook();party=value end
        if controller.Enabled then installHook();if party then controller.Suppress(party.TeleportGui)end end
    end
    function controller.Refresh()
        if not controller.Enabled or controller.Destroyed then return end
        local player=ctx.player or ctx.players and ctx.players.LocalPlayer
        if player then root(player:FindFirstChildOfClass("PlayerGui"))end
        root(ctx.replicatedFirst)
        installHook()
        if party then controller.Suppress(party.TeleportGui)end
        if ctx.teleport then
            local ok,gui=pcall(function()return ctx.teleport:GetArrivingTeleportGui()end)
            if ok then controller.Suppress(gui)end
        end
    end
    local function release()
        for connection in pairs(connections)do connection:Disconnect()end
        table.clear(connections);table.clear(roots);table.clear(dedicated);table.clear(repaired);nativePanel=nil
        detachHook()
        for object,properties in pairs(records)do
            for property,record in pairs(properties)do
                pcall(function()if object[property]==record.Applied then object[property]=record.Original end end)
            end
            records[object]=nil
        end
        controller.Hidden=0
    end
    function controller.SetEnabled(value)
        if controller.Destroyed then return end
        controller.Enabled=value==true
        if not controller.Enabled then release();return end
        controller.Refresh()
    end
    function controller.Destroy()
        if controller.Destroyed then return end
        controller.Enabled=false;controller.Destroyed=true;release()
        if controller.Heartbeat then controller.Heartbeat:Disconnect();controller.Heartbeat=nil end
    end
    if ctx.runService then
        local elapsed=0
        controller.Heartbeat=ctx.runService.Heartbeat:Connect(function(dt)
            elapsed+=dt
            if elapsed>=.1 then elapsed=0;controller.Refresh()end
        end)
    end
    return controller
end

end
factories["misc/Session"] = function(requireModule)
-- Session factory; also embedded in SpidyHub.lua for single-file execution.
return function(ctx)
    local app, cfg = ctx.app, ctx.app.Config
    local session = {ReconnectStatus = "Off", IdleStatus = "Off", Attempts = 0,
        NextAttempt = nil, LastCode = "OK", IdlePulses = 0, Teleporting = false}
    local retryable = {DisconnectConnectionLost = true, DisconnectTimeout = true,
        DisconnectReceivePacketError = true, DisconnectSendPacketError = true,
        DisconnectRaknetErrors = true, ReplicatorTimeout = true, NetworkTimeout = true,
        DisconnectTransportIoError = true, DisconnectTransportIoInternetError = true}
    local function errorCode()
        local ok, code = pcall(function() return ctx.gui:GetErrorCode() end)
        if not ok then return nil, tostring(code) end
        return code.Name
    end
    local initial, why = errorCode()
    session.ReconnectAvailable = initial ~= nil
    session.ReconnectReason = why
    function session.SetReconnect(value)
        if value then
            local code, err = errorCode()
            assert(code, "Reconnect unavailable: " .. tostring(err))
        end
        cfg.AutoReconnect = value
        session.Attempts, session.NextAttempt = 0, nil
        session.ReconnectStatus = value and "Watching connection" or "Off"
    end
    function session.SetAntiAFK(value)
        assert(not value or (ctx.virtual and ctx.player.Idled), "Idle input service unavailable")
        cfg.AntiAFK = value
        session.IdleStatus = value and "Waiting for idle" or "Off"
    end
    function session.Idle()
        if app.Destroyed or not cfg.AntiAFK or session.Teleporting then return end
        local ok, err = pcall(function()
            ctx.virtual:CaptureController()
            ctx.virtual:ClickButton2(Vector2.new(0, 0))
        end)
        if ok then
            session.IdlePulses += 1
            session.IdleStatus = "Idle input sent (" .. session.IdlePulses .. ")"
        else
            cfg.AntiAFK = false
            session.IdleStatus = "Unavailable: " .. tostring(err):sub(1, 100)
        end
    end
    function session.Step()
        if app.Destroyed or not cfg.AutoReconnect or session.Teleporting then return end
        local code, err = errorCode()
        if not code then
            cfg.AutoReconnect = false
            session.ReconnectStatus = "Unavailable: " .. tostring(err):sub(1, 100)
            return
        end
        session.LastCode = code
        if code == "OK" then
            session.Attempts, session.NextAttempt = 0, nil
            session.ReconnectStatus = "Watching connection"
            return
        end
        if not retryable[code] then
            session.NextAttempt = nil
            session.ReconnectStatus = "No automatic retry: " .. code
            return
        end
        if session.Attempts >= cfg.ReconnectAttempts then
            session.ReconnectStatus = "Retry limit reached; toggle to retry"
            return
        end
        local now = ctx.clock()
        if not session.NextAttempt then session.NextAttempt = now + cfg.ReconnectDelay end
        if now < session.NextAttempt then
            session.ReconnectStatus = "Reconnect in " .. math.ceil(session.NextAttempt - now) .. "s: " .. code
            return
        end
        session.Attempts += 1
        session.NextAttempt = now + math.min(120, cfg.ReconnectDelay * 2 ^ session.Attempts)
        session.ReconnectStatus = "Reconnect requested (" .. session.Attempts .. ")"
        local ok, failure = pcall(function()
            local destination = cfg.ReconnectMain and 131604490933694 or ctx.placeId
            ctx.pause("Reconnecting after " .. code,destination)
            ctx.arm()
            ctx.teleport:Teleport(destination, ctx.player)
        end)
        if not ok then
            if app.Continuation then pcall(app.Continuation.Failed)end
            session.ReconnectStatus = "Reconnect failed: " .. tostring(failure):sub(1, 100)
        end
    end
    if ctx.player.Idled then ctx.connect(ctx.player.Idled, session.Idle) end
    if ctx.teleport and ctx.teleport.TeleportInitFailed then
        ctx.connect(ctx.teleport.TeleportInitFailed, function(player, result, message)
            if player ~= ctx.player then return end
            session.Teleporting = false
            if app.Continuation then local ok,err=pcall(app.Continuation.Failed);if not ok then session.LastFailure=tostring(err)end end
            session.ReconnectStatus = "Teleport failed: " .. tostring(result) .. " / " .. tostring(message):sub(1, 80)
        end)
    end
    return session
end

end
factories["misc/Settings"] = function(requireModule)
return function(env)
    local ctx,f,app,config=env.ctx,env.f,env.app,env.config
    local function mod(id)return f.Module(id)end
    local function request(...)return f.Request(...)end
    function f.SetGameSetting(id,value)
        local m=assert(mod("SettingsMenu"),"Settings definitions unavailable")
        assert(m.Rows and m.Rows[id],"Unknown native setting ID")
        ctx.fire("SettingsSet",{Row=id,Value=value})
    end

end

end
factories["misc/Visual"] = function(requireModule)
return function(env)
    local ctx,f,app,config=env.ctx,env.f,env.app,env.config
    local function mod(id)return f.Module(id)end
    local function request(...)return f.Request(...)end
    f.Visual={FPS=0,Frames=0,Elapsed=0,OriginalNames=setmetatable({},{__mode="k"})}
    f.Interface=f.Setting("interface",{ShowFPS=false,MaskName=false,HideLoading=false,ExtendedZoom=false,WindowWidth=1060,WindowHeight=720,SwapNavigation=false,Theme="Midnight",ShowIcons=true,IconSize=36,Compact=false,HideKey="RightControl",Layout="Horizontal"})
    local visual=f.Visual
    visual.Texts=setmetatable({},{__mode="k"})
    f.LoadingScreens=ctx.loadingScreens
    if not f.LoadingScreens and ctx.requireModule then
        f.LoadingScreens=ctx.requireModule("misc/LoadingScreens")({player=ctx.player,runService=ctx.runService})
    end
    local function alias()
        if not visual.Alias then visual.Alias="player"..tostring(math.random(100000,999999999)) end
        return visual.Alias
    end
    local function restore(records,property)
        for object,record in pairs(records)do
            pcall(function()if object[property]==record.Applied then object[property]=record.Original end end)
            records[object]=nil
        end
    end
    local function apply(object,property,value,records)
        local current=object[property];local record=records[object]
        if current==value then return end
        if not record then record={};records[object]=record end
        record.Original=current;record.Applied=value;object[property]=value
    end
    local function mask(text)
        local result=text
        for _,name in ipairs({ctx.player.Name,ctx.player.DisplayName})do
            if type(name)=="string"and #name>0 then
                result=result:gsub("%f[%w_]"..name:gsub("(%W)","%%%1").."%f[^%w_]",function()return alias()end)
            end
        end
        return result
    end
    function f.RefreshVisuals()
        if not f.Interface.MaskName then return end
        local gui=ctx.player and ctx.player:FindFirstChildOfClass("PlayerGui")
        if gui then
            for _,object in ipairs(gui:GetDescendants())do
                if f.Interface.MaskName and(object:IsA("TextLabel")or object:IsA("TextButton"))then
                    local text=object.Text;local replacement=mask(text)
                    if replacement~=text then apply(object,"Text",replacement,visual.Texts)end
                end

            end
        end
        if f.Interface.MaskName then
            local char=ctx.player and ctx.player.Character
            local hum=char and char:FindFirstChildOfClass("Humanoid")
            if hum then
                if visual.OriginalNames[hum]==nil then visual.OriginalNames[hum]=hum.DisplayName end
                hum.DisplayName=alias()
            end
        end
    end
    function f.SetMaskName(value)
        f.Interface.MaskName=value==true
        if value then alias();f.RefreshVisuals()
        else
            restore(visual.Texts,"Text")
            for hum,name in pairs(visual.OriginalNames)do pcall(function()if hum.DisplayName==visual.Alias then hum.DisplayName=name end end);visual.OriginalNames[hum]=nil end
            visual.Alias=nil
        end
    end
    function f.SetHideLoading(value)
        f.Interface.HideLoading=value==true
        if f.LoadingScreens then f.LoadingScreens.SetEnabled(value)end
    end
    function f.SetZoom(value)
        if value then
            if not f.Visual.Zoom then f.Visual.Zoom={Min=ctx.player.CameraMinZoomDistance,Max=ctx.player.CameraMaxZoomDistance} end
            ctx.player.CameraMaxZoomDistance=2000
        elseif f.Visual.Zoom then
            ctx.player.CameraMaxZoomDistance=f.Visual.Zoom.Max;ctx.player.CameraMinZoomDistance=f.Visual.Zoom.Min;f.Visual.Zoom=nil
        end
        f.Interface.ExtendedZoom=value
    end
    function f.Destroy()
        f.StopAll()
        local maskName,hideLoading,zoom=f.Interface.MaskName,f.Interface.HideLoading,f.Interface.ExtendedZoom
        f.SetMaskName(false);f.SetHideLoading(false)
        if f.LoadingScreens then f.LoadingScreens.Destroy()end
        if f.Visual.Zoom then pcall(f.SetZoom,false) end
        f.Interface.MaskName,f.Interface.HideLoading,f.Interface.ExtendedZoom=maskName,hideLoading,zoom
    end
    if ctx.connect and ctx.runService then
        ctx.connect(ctx.runService.RenderStepped,function(dt)
            local v=f.Visual;v.Frames+=1;v.Elapsed+=dt
            v.RefreshElapsed=(v.RefreshElapsed or 0)+dt
            if v.RefreshElapsed>=.5 then v.RefreshElapsed=0;f.RefreshVisuals()end
            if not f.Interface.ShowFPS then v.Frames,v.Elapsed=0,0;return end
            if v.Elapsed>=.5 then v.FPS=math.floor(v.Frames/v.Elapsed+.5);v.Frames,v.Elapsed=0,0 end
        end)
        ctx.connect(ctx.player.CharacterAdded,function() if f.Interface.MaskName then task.defer(f.SetMaskName,true) end end)
    end
    if ctx.connect and ctx.player then
        local gui=ctx.player:FindFirstChildOfClass("PlayerGui")
        if gui then ctx.connect(gui.DescendantAdded,function(object)
            if f.Interface.MaskName and not visual.RefreshQueued then
                visual.RefreshQueued=true;task.defer(function()visual.RefreshQueued=false;if not app.Destroyed then f.RefreshVisuals()end end)
            end
        end)end
    end
    pcall(f.SetHideLoading,f.Interface.HideLoading)
    if f.Interface.MaskName then pcall(f.SetMaskName,true) end
    if f.Interface.ExtendedZoom then local ok=pcall(f.SetZoom,true);if not ok then f.Interface.ExtendedZoom=false end end

end

end
factories["politicas/Coordinator"] = function(requireModule)
-- Pure priority selection and expiring resource ownership.
return function(settings, clock)
    clock = clock or os.clock
    local policy = {Settings = settings, Leases = {}, Waiting = {}, Last = {}}
    function policy.Family(id)
        local family = id:match("^([^/]+)")
        if family == "stat" then return "progress" end
        if family == "grind" or family == "legacy" then return "mode" end
        if family == "mode" or family == "run" or family == "claim" or family == "farm" or family == "progress" then return family end
        return "utility"
    end
    function policy.Resource(id)
        if id=="progress/rebirth"then return "activity"end
        local family = policy.Family(id)
        if family == "mode" or family == "farm" then return "activity" end
        if family == "claim" then return "rewards" end
        if family == "progress" then return "progression" end
        return "decisions"
    end
    function policy.Owner(resource)
        local lease = policy.Leases[resource]
        if lease and lease.Until <= clock() then policy.Leases[resource] = nil; lease = nil end
        return lease and lease.Id
    end
    function policy.Allow(id, resource)
        local owner = policy.Owner(resource or policy.Resource(id))
        return owner == nil or owner == id, owner
    end
    function policy.Acquire(id, ttl)
        local resource = policy.Resource(id)
        if not policy.Allow(id, resource) then return false end
        policy.Leases[resource] = {Id = id, Until = clock() + (ttl or 16)}
        return true
    end
    function policy.Release(id)
        for resource, lease in pairs(policy.Leases) do
            if lease.Id == id then policy.Leases[resource] = nil end
        end
    end
    function policy.Clear()
        table.clear(policy.Leases); table.clear(policy.Waiting); table.clear(policy.Last)
    end
    function policy.Pick(candidates)
        local now, rank, active, activity = clock(), {}, {}, {}
        for index, family in ipairs(settings.Order) do rank[family] = index end
        for index,id in ipairs(settings.ActivityOrder or{})do activity[id]=index end
        local eligible = {}
        for _, job in ipairs(candidates) do
            if policy.Allow(job.Id) then
                active[job.Id] = true
                policy.Waiting[job.Id] = policy.Waiting[job.Id] or now
                table.insert(eligible, job)
            end
        end
        for id in pairs(policy.Waiting) do if not active[id] then policy.Waiting[id] = nil end end
        local maxWait = settings.MaxWait or 8
        table.sort(eligible, function(a, b)
            if a.HighestPriority~=b.HighestPriority and(a.HighestPriority or b.HighestPriority)then return a.HighestPriority==true end
            local wa, wb = policy.Waiting[a.Id], policy.Waiting[b.Id]
            local agedA, agedB = now - wa >= maxWait, now - wb >= maxWait
            if agedA ~= agedB then return agedA end
            if agedA and wa ~= wb then return wa < wb end
            local aa,ab=activity[a.Id]or 9999,activity[b.Id]or 9999
            if aa~=ab and not agedA then return aa<ab end
            local ra, rb = rank[policy.Family(a.Id)] or 999, rank[policy.Family(b.Id)] or 999
            if ra ~= rb and not agedA then return ra < rb end
            local la, lb = policy.Last[a.Id] or -math.huge, policy.Last[b.Id] or -math.huge
            if la ~= lb then return la < lb end
            return a.Id < b.Id
        end)
        local selected = eligible[1]
        if selected then policy.Waiting[selected.Id] = now; policy.Last[selected.Id] = now end
        return selected
    end
    return policy
end

end
factories["politicas/Scheduler"] = function(requireModule)
return function(env)
    local ctx,f,app,config=env.ctx,env.f,env.app,env.config
    local function mod(id)return f.Module(id)end
    local function request(...)return f.Request(...)end
    local settings=f.Setting("policy/controller",{Order={"run","mode","progress","claim","farm","utility"},ActivityOrder={},MaxWait=8})
    f.Policy=ctx.requireModule("politicas/Coordinator")(settings,ctx.clock)
    function f.Step()
        if app.Destroyed or app.Session and app.Session.Teleporting then return end
        local now=ctx.clock and ctx.clock() or os.clock()
        local candidates={}
        for id,job in pairs(f.Jobs)do
            if job.Enabled and not job.External then
                if job.Pending then
                    local ok,current=pcall(job.Pending.Read)
                    if not ok then f.Enable(id,false);job.State,job.Reason="Error",tostring(current)
                    elseif current~=job.Pending.Before then
                        if id:sub(1,6)=="claim/"and f.ClaimLedger then f.ClaimLedger.Observe(job.ClaimKey or id,current);if ctx.save then ctx.save()end end
                        job.Pending=nil;f.Policy.Release(id)
                    elseif now-job.Pending.At>(job.Pending.Travel and 45 or 15)then
                        local recover=job.Pending.Recover
                        local verified,canRecover=false,false
                        if recover then verified,canRecover=pcall(recover)end
                        if verified and canRecover==true then
                            job.Pending=nil;f.Policy.Release(id)
                            job.State,job.Reason,job.At="Waiting","Gems reset confirmed; waiting to retry native castle join",now+5
                        else f.Enable(id,false);job.State,job.Reason="Blocked","No state acknowledgement; stopped to prevent duplicate spending"end
                    end
                end
                if job.Enabled and not job.Pending and now>=(job.At or 0)then
                    local ok,ready=true,true
                    if job.Ready then ok,ready=pcall(job.Ready)end
                    if not ok then f.Enable(id,false);job.State,job.Reason="Error",tostring(ready)
                    elseif ready then table.insert(candidates,job)
                    else job.State,job.Reason="Waiting","No eligible activity offer" end
                end
            end
        end
        if app.Running then table.insert(candidates,{Id="farm/worker",Farm=true})end
        local job=f.Policy.Pick(candidates)
        if not job then return end
        if job.Farm then return end
        if not job.Unlimited and job.Used >= (tonumber(job.Settings.Limit) or 20) then f.Enable(job.Id,false);job.State,job.Reason="Complete","Session request limit reached"; return end
        if not f.Policy.Acquire(job.Id)then return end
        local ok,err=pcall(job.Step,job)
        if not ok then f.Enable(job.Id,false);job.State,job.Reason="Blocked",tostring(err):sub(1,180) end
        if not job.Pending then f.Policy.Release(job.Id)end
    end
    function f.StopAll()
        for id in pairs(f.Jobs) do f.Enable(id,false) end
        f.Policy.Clear()
    end
    function f.RecreateJob(id)
        if f.Jobs[id] and f.Jobs[id].Step then return f.Jobs[id]end
        local family,name=id:match("^([^/]+)/(.+)$")
        if family=="mode"then f.PartyRun(({dungeon="portal",castle="infernal"})[name] or name)
        elseif family=="stat"then f.Stat(name)
        elseif family=="claim"then if name=="Codes"then f.Codes()elseif name=="Login"then f.Login()elseif name=="Gifts"then f.Gifts()elseif name=="Apex"then f.Apex()else f.ClaimJob(name)end
        else error("No registered job restorer for "..tostring(id))end
        return assert(f.Jobs[id],"Job could not be restored: "..id)
    end

end

end
factories["ui/Assets"] = function(requireModule)
-- Catalog-backed images, including numeric asset IDs and late module loads.
return function(features,clock)
    clock=clock or os.clock
    local names,seen={},{}
    local at=-math.huge
    local function image(value)
        if type(value)=="number"and value>0 then return "rbxassetid://"..tostring(math.floor(value))end
        if type(value)=="string"and value~=""then
            if value:match("^%d+$")then return "rbxassetid://"..value end
            if value:match("^rbxassetid://%d+$")or value:match("^rbxasset://")or value:match("^https://")then return value end
        end
    end
    local function add(value,id,depth)
        if type(value)~="table"or depth>4 or seen[value]then return end
        seen[value]=true
        local icon=image(value.Image)or image(value.Icon)or image(value.ImageId)
        if icon then
            if type(value.Name)=="string"then names[value.Name]=icon end
            if id then names[tostring(id)]=icon end
        end
        for key,child in pairs(value)do if type(child)=="table"then add(child,key,depth+1)end end
    end
    local function refresh()
        at=clock();table.clear(seen)
        for _,id in ipairs({"ItemsInfo","PetsInfo","WeaponsInfo","MountsInfo","RelicsInfo","Acessories","Gachas","Upgrades","ShopInfo"})do
            local ok,value=pcall(features.Module,id);if ok then add(value,nil,0)end
        end
    end
    return {Resolve=function(title)
        local key=tostring(title or ""):gsub("^%d+%.%s*","")
        if not names[key]and clock()-at>=5 then refresh()end
        return names[key]
    end}
end

end
factories["ui/Dropdown"] = function(requireModule)
-- Searchable dropdown with per-view connection cleanup.
return function(ctx)
    local control={};local overlay,connections,rowConnections
    local C=assert(ctx.colors)
    local function disconnect(list)for _,c in ipairs(list or{})do c:Disconnect()end end
    function control.Close()
        disconnect(connections);disconnect(rowConnections);connections={};rowConnections={}
        if overlay then overlay:Destroy();overlay=nil end
    end
    local function create(class,props,parent)
        local x=Instance.new(class);for k,v in pairs(props)do x[k]=v end;x.Parent=parent;return x
    end
    local function bind(signal,fn,list)table.insert(list,signal:Connect(function(...)ctx.safe(fn,...)end))end
    function control.Open(title,options,get,set)
        control.Close();connections={};rowConnections={}
        local list=options();assert(type(list)=="table","Dropdown options must be a list")
        overlay=create("Frame",{Name="SpidyDropdown",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ZIndex=90},ctx.gui)
        local shade=create("TextButton",{Text="",Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(),BackgroundTransparency=.4,BorderSizePixel=0,ZIndex=90},overlay)
        bind(shade.Activated,control.Close,connections)
        local camera=workspace.CurrentCamera
        local viewport=camera and camera.ViewportSize or Vector2.new(800,600)
        local width,height=math.max(1,math.min(430,viewport.X-24)),math.max(1,math.min(480,viewport.Y-40))
        local panel=create("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(width,height),BackgroundColor3=C.Panel,BorderSizePixel=0,ZIndex=91},overlay)
        create("UICorner",{CornerRadius=UDim.new(0,9)},panel)
        create("UIStroke",{Color=C.Cyan,Thickness=1},panel)
        create("TextLabel",{Text=title,Font=Enum.Font.GothamBold,TextSize=16,TextColor3=C.Text,BackgroundTransparency=1,Position=UDim2.fromOffset(14,10),Size=UDim2.new(1,-65,0,30),TextXAlignment=Enum.TextXAlignment.Left,ZIndex=92},panel)
        local close=create("TextButton",{Text="×",TextSize=24,TextColor3=C.Text,BackgroundTransparency=1,Position=UDim2.new(1,-43,0,10),Size=UDim2.fromOffset(32,30),ZIndex=93},panel)
        bind(close.Activated,control.Close,connections)
        local search=create("TextBox",{Name="Search",Text="",PlaceholderText="Search options…",ClearTextOnFocus=false,Font=Enum.Font.Gotham,TextSize=14,TextColor3=C.Text,BackgroundColor3=C.Head,BorderSizePixel=0,Position=UDim2.fromOffset(12,49),Size=UDim2.new(1,-24,0,36),ZIndex=93},panel)
        local host=create("ScrollingFrame",{Name="Options",BackgroundTransparency=1,BorderSizePixel=0,Position=UDim2.fromOffset(12,95),Size=UDim2.new(1,-24,1,-110),CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=4,ZIndex=92},panel)
        create("UIListLayout",{Padding=UDim.new(0,5),SortOrder=Enum.SortOrder.LayoutOrder},host)
        local function render()
            disconnect(rowConnections);rowConnections={}
            for _,x in ipairs(host:GetChildren())do if not x:IsA("UIListLayout")then x:Destroy()end end
            local query=search.Text:lower();local count=0
            for _,option in ipairs(list)do
                local label=tostring(option.label or option.id)
                if query==""or label:lower():find(query,1,true)or tostring(option.id):lower():find(query,1,true)then
                    count+=1
                    local button=create("TextButton",{Text=(option.id==get()and"✓ "or"")..label,TextXAlignment=Enum.TextXAlignment.Left,Font=Enum.Font.Gotham,TextSize=13,TextColor3=C.Text,BackgroundColor3=C.Head,BorderSizePixel=0,Size=UDim2.new(1,-6,0,39),LayoutOrder=count,ZIndex=94},host)
                    create("UIPadding",{PaddingLeft=UDim.new(0,10)},button)
                    local icon=option.image or ctx.assets.Resolve(option.id)or ctx.assets.Resolve(label)
                    if icon and (not ctx.interface or ctx.interface.ShowIcons)then
                        create("ImageLabel",{Image=icon,BackgroundTransparency=1,Position=UDim2.fromOffset(0,3),Size=UDim2.fromOffset(32,32),ZIndex=95},button)
                        button.UIPadding.PaddingLeft=UDim.new(0,38)
                    end
                    bind(button.Activated,function()local value=option.id;control.Close();set(value)end,rowConnections)
                end
            end
            if count==0 then create("TextLabel",{Text="No matching options",TextColor3=C.Muted,BackgroundTransparency=1,Size=UDim2.new(1,0,0,40),ZIndex=94},host)end
        end
        if ctx.input then bind(ctx.input.InputBegan,function(input,processed)
            if not processed and input.KeyCode==Enum.KeyCode.Escape then control.Close()end
        end,connections)end
        bind(search:GetPropertyChangedSignal("Text"),render,connections);render()
    end
    return control
end

end
factories["ui/Icons"] = function(requireModule)
-- Text fallbacks keep navigation readable when no image is available.
local icons={
    {"farm","⚔"},{"combat","⚔"},{"dungeon","🌀"},{"party","👥"},{"quest","📜"},
    {"claim","🎁"},{"reward","🎁"},{"priorit","🎯"},{"stat","📊"},{"attribute","📊"},
    {"pet","🐾"},{"team","👥"},{"guild","🛡"},{"raid","🛡"},{"event","🌟"},
    {"rune","🔮"},{"card","🃏"},{"key","🔑"},{"code","⌨"},{"setting","⚙"},
    {"misc","⚙"},{"interface","🎨"},{"session","🔄"},{"teleport","🔄"},{"theme","🎨"},
}
return function(title)
    local value=tostring(title):lower()
    for _,entry in ipairs(icons)do if value:find(entry[1],1,true)then return entry[2]end end
    return "◆"
end

end
factories["ui/Shell"] = function(requireModule)
-- Lazy page factories and typed route contexts; no third-party hub dependency.
return function(ctx)
    local app, cfg, f = ctx.app, ctx.app.Config, ctx.features
    local navigation, preferences = assert(ctx.navigation), assert(ctx.preferences)
    local ui = {Routes = {}, History = {}, Bindings = {}, BindingErrors={}, PageConnections = {}, Scroll = {}, Current = nil, NavButtons={}}
    local themes=ctx.requireModule("ui/Themes")
    local iconFor=ctx.requireModule("ui/Icons")
    local C=themes.Palette(f.Interface.Theme,Color3.fromRGB)
    local themeBindings=setmetatable({},{__mode="k"})
    local appliedTheme=f.Interface.Theme
    local function remember(x,props)
        local bindings={}
        for property,value in pairs(props)do
            for role,color in pairs(C)do if value==color then bindings[property]=role;break end end
        end
        if next(bindings)then themeBindings[x]=bindings end
    end
    local function node(class, props, parent)
        local x=Instance.new(class); for k,v in pairs(props) do x[k]=v end;x.Parent=parent;remember(x,props);return x
    end
    local function text(parent,value,size,color)
        return node("TextLabel",{Text=value,TextSize=size or 13,Font=Enum.Font.Gotham,TextColor3=color or C.Text,
            BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,TextWrapped=true},parent)
    end
    local function wire(signal,fn,permanent)
        if permanent then return ctx.connect(signal,function(...) ctx.safe(fn,...) end) end
        local c=signal:Connect(function(...) ctx.safe(fn,...) end); table.insert(ui.PageConnections,c); return c
    end
    local root=node("Frame",{Name="SpidyHubMain",AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(1060,720),Position=UDim2.fromScale(.5,.5),BackgroundColor3=C.Bg,BorderSizePixel=0},ctx.gui)
    ui.Frame=root
    node("UIStroke",{Color=C.Muted,Thickness=1},root)
    node("UICorner",{CornerRadius=UDim.new(0,7)},root)
    local scale=node("UIScale",{Scale=1},root)
    local logo=text(root,"🕷",23,C.Cyan);logo.Font=Enum.Font.GothamBold;logo.TextXAlignment=Enum.TextXAlignment.Center;logo.Position=UDim2.fromOffset(14,10);logo.Size=UDim2.fromOffset(35,38)
    node("UIStroke",{Color=C.Cyan,Thickness=1,ApplyStrokeMode=Enum.ApplyStrokeMode.Border},logo)
    local header=text(root,"SPIDY HUB / ARISE",17);header.Font=Enum.Font.GothamBold; header.Position=UDim2.fromOffset(61,9); header.Size=UDim2.fromOffset(270,25)
    local sub=text(root,"A R I S E   /   v"..app.Version,10,C.Muted); sub.Position=UDim2.new(1,-340,0,19);sub.Size=UDim2.fromOffset(240,18)
    local function fixedButton(title,parent,pos,size,fn)
        local b=node("TextButton",{Text=title,Font=Enum.Font.GothamMedium,TextSize=12,TextColor3=C.Text,BackgroundColor3=C.Panel,BorderSizePixel=0,Position=pos,Size=size},parent)
        node("UIStroke",{Color=C.Head,Thickness=1},b);wire(b.Activated,fn,true);return b
    end
    fixedButton("−",root,UDim2.new(1,-80,0,12),UDim2.fromOffset(30,30),function() ui.Toggle() end)
    fixedButton("×",root,UDim2.new(1,-44,0,12),UDim2.fromOffset(30,30),app.Destroy)
    local mini=fixedButton("SPIDY",ctx.gui,UDim2.new(0,15,.5,0),UDim2.fromOffset(76,34),function() ui.Toggle() end);mini.Visible=false
    function ui.Toggle()
        root.Visible=not root.Visible;mini.Visible=not root.Visible
        if root.Visible then ui.Refresh()end
    end
    function ui.StopAll()
        if app.Continuation then app.Continuation.Cancel()end
        for _,key in ipairs({"AutoClaim","AutoParty","AutoEquip","ResetDaily","ResetWeekly","AutoReconnect","AntiAFK","AutoExecute"}) do cfg[key]=false end
        -- Complete each cleanup even if another subsystem reports an error.
        for _,callback in ipairs({function() f.StopAll() end,function() app.SetFarm(false) end,
            function() if app.Session then app.Session.SetReconnect(false) end end,
            function() if app.Session then app.Session.SetAntiAFK(false) end end}) do
            local ok,err=pcall(callback);if not ok then ctx.report(err) end
        end
    end
    local upper=node("Frame",{Name="UtilityNavigation",BackgroundColor3=C.Panel,Position=UDim2.fromOffset(12,57),Size=UDim2.new(1,-24,0,44),BorderSizePixel=0},root)
    local bottom=node("Frame",{Name="PrimaryNavigation",BackgroundColor3=C.Panel,Position=UDim2.new(0,12,1,-65),Size=UDim2.new(1,-24,0,52),BorderSizePixel=0},root)
    local heading=text(root,"FARM",15);heading.Position=UDim2.fromOffset(18,108);heading.Size=UDim2.new(1,-125,0,30)
    fixedButton("‹ Back",root,UDim2.new(1,-96,0,108),UDim2.fromOffset(82,30),function() ui.Back() end)
    local body=node("ScrollingFrame",{Name="PageHost",Position=UDim2.fromOffset(16,147),Size=UDim2.new(1,-32,1,-181),BackgroundTransparency=1,BorderSizePixel=0,
        ScrollBarThickness=3,ScrollBarImageColor3=C.Cyan,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y},root)
    node("UIListLayout",{Padding=UDim.new(0,7),SortOrder=Enum.SortOrder.LayoutOrder},body)
    local status=text(root,"Ready",10,C.Muted);status.Position=UDim2.new(0,15,1,-29);status.Size=UDim2.new(1,-30,0,21);ui.Status=status
    local holding=node("Frame",{Name="PreservedControls",Visible=false,Size=UDim2.fromScale(1,1),BackgroundTransparency=1},ctx.gui)
    for _,page in pairs(ctx.legacy) do
        page.Parent=holding;page.Visible=false
        for _,x in ipairs(page:GetDescendants()) do
            if x:IsA("TextButton") then x.BackgroundColor3=C.Panel;x.TextColor3=C.Text
            elseif x:IsA("TextBox") then x.BackgroundColor3=C.Head;x.TextColor3=C.Text
            elseif x:IsA("TextLabel") then x.TextColor3=C.Muted end
            if x:IsA("GuiObject")then
                local props={BackgroundColor3=x.BackgroundColor3}
                if x:IsA("TextButton")or x:IsA("TextBox")or x:IsA("TextLabel")then props.TextColor3=x.TextColor3 end
                remember(x,props)
            end
        end
    end
    local assets=ctx.requireModule("ui/Assets")(f)
    local controls=ctx.requireModule("ui/Dropdown")({gui=ctx.gui,safe=ctx.safe,report=ctx.report,assets=assets,colors=C,input=ctx.input,interface=f.Interface,iconFor=iconFor})
    local order=0
    local host=body
    function ui.WithHost(target,build,density)
        local previous,old=host,ui.RowHeight
        host=target;ui.RowHeight=density or old
        local ok,value=pcall(build)
        host=previous;ui.RowHeight=old
        if not ok then error(value,2)end
        return value
    end
    function ui.Card(title,build)
        order+=1
        local card=node("Frame",{Name="Card_"..title:gsub("%W",""),BackgroundColor3=C.Panel,BorderSizePixel=0,Size=UDim2.new(1,-7,0,0),AutomaticSize=Enum.AutomaticSize.Y,LayoutOrder=order},host)
        node("UICorner",{CornerRadius=UDim.new(0,4)},card)
        node("UIStroke",{Color=C.Muted,Thickness=1,Transparency=.45},card)
        node("UIPadding",{PaddingTop=UDim.new(0,8),PaddingBottom=UDim.new(0,8),PaddingLeft=UDim.new(0,8),PaddingRight=UDim.new(0,8)},card)
        node("UIListLayout",{Padding=UDim.new(0,5),SortOrder=Enum.SortOrder.LayoutOrder},card)
        ui.WithHost(card,function()if title~=""then ui.Section(title)end;build()end,56)
        return card
    end
    function ui.Columns(left,right)
        order+=1
        local columns=node("Frame",{Name="Columns",BackgroundTransparency=1,Size=UDim2.new(1,-7,0,0),AutomaticSize=Enum.AutomaticSize.Y,LayoutOrder=order},host)
        for index,build in ipairs({left,right})do
            local column=node("Frame",{Name=index==1 and"Left"or"Right",BackgroundTransparency=1,Size=UDim2.new(.5,-7,0,0),Position=UDim2.new((index-1)*.5,(index-1)*7,0,0),AutomaticSize=Enum.AutomaticSize.Y},columns)
            node("UIListLayout",{Padding=UDim.new(0,10),SortOrder=Enum.SortOrder.LayoutOrder},column)
            ui.WithHost(column,build)
        end
        return columns
    end
    function ui.Banner(image,title,caption,callback)
        order+=1
        local banner=node("ImageButton",{Name="ModePreview",Image=image or"",BackgroundColor3=C.Head,BorderSizePixel=0,Size=UDim2.new(1,-7,0,118),ScaleType=Enum.ScaleType.Crop,LayoutOrder=order},host)
        node("UICorner",{CornerRadius=UDim.new(0,4)},banner)
        local shade=node("Frame",{Size=UDim2.new(1,0,0,33),Position=UDim2.new(0,0,1,-33),BackgroundColor3=Color3.new(),BackgroundTransparency=.35,BorderSizePixel=0},banner)
        local label=text(shade,title,14);label.Font=Enum.Font.GothamBold;label.Position=UDim2.fromOffset(9,3);label.Size=UDim2.new(1,-18,0,26)
        if callback then wire(banner.Activated,callback)end
        if caption and caption~=""then ui.Label(caption)end
        return banner
    end
    function ui.Disabled(title,reason)
        return ui.Row(title,reason or"Not available in this build",nil,66,true)
    end
    function ui.Pills(options,get,set)
        order+=1
        local row=node("Frame",{Name="Choices",BackgroundTransparency=1,Size=UDim2.new(1,-7,0,36),LayoutOrder=order},host)
        for index,option in ipairs(options)do
            local button=node("TextButton",{Name="Choice_"..tostring(option.id),Text=option.label,Font=Enum.Font.GothamMedium,TextSize=12,TextColor3=get()==option.id and C.Cyan or C.Text,BackgroundColor3=get()==option.id and C.Head or C.Panel,BorderSizePixel=0,Position=UDim2.new((index-1)/#options,2,0,0),Size=UDim2.new(1/#options,-4,1,0)},row)
            node("UICorner",{CornerRadius=UDim.new(0,4)},button)
            wire(button.Activated,function()set(option.id);ctx.save();if ui.Current then ui.Go(ui.Current.id,ui.Current.params,true)end end)
        end
    end
    function ui.ModeGrid(list,select)
        order+=1
        local grid=node("Frame",{Name="ModeGrid",BackgroundTransparency=1,Size=UDim2.new(1,-7,0,math.ceil(#list/3)*154),LayoutOrder=order},host)
        for index,entry in ipairs(list)do
            local col=(index-1)%3;local row=math.floor((index-1)/3)
            local card=node("ImageButton",{Name="Mode_"..entry.Id,Image=entry.Image or"",ScaleType=Enum.ScaleType.Crop,BackgroundColor3=C.Panel,BorderSizePixel=0,Position=UDim2.new(col/3,3,0,row*154),Size=UDim2.new(1/3,-6,0,144)},grid)
            node("UICorner",{CornerRadius=UDim.new(0,5)},card)
            node("UIStroke",{Color=C.Muted,Thickness=1},card)
            local label=text(card,entry.Name,13);label.Font=Enum.Font.GothamBold;label.BackgroundColor3=C.Bg;label.BackgroundTransparency=.15;label.Position=UDim2.new(0,0,1,-35);label.Size=UDim2.new(1,0,0,35)
            wire(card.Activated,function()select(entry.Id)end)
        end
    end
    function ui.Section(title)
        order+=1
        local x=text(host,"  "..string.upper(title),12,C.Cyan);x.Name="Section";x.BackgroundTransparency=0;x.BackgroundColor3=C.Head;x.Size=UDim2.new(1,-7,0,30);x.LayoutOrder=order;return x
    end
    function ui.Label(value)
        order+=1
        local x=text(host,"",12,C.Muted);x.Size=UDim2.new(1,-10,0,44);x.LayoutOrder=order
        local getter=type(value)=="function" and value or function() return value end
        table.insert(ui.Bindings,function()local value=tostring(getter());if x.Text~=value then x.Text=value end end);return x
    end
    local skipSave = {}
    function ui.Row(title,desc,callback,reserve,hideArrow)
        order+=1
        local height=ui.RowHeight or(f.Interface.Compact and 58 or 68)
        local row=node("TextButton",{Name="Row_"..title:gsub("%W",""),Text="",BackgroundColor3=C.Panel,BorderSizePixel=0,Size=UDim2.new(1,-7,0,height),LayoutOrder=order},host)
        local inset=reserve or 76
        local a=text(row,title,14);a.Font=Enum.Font.GothamMedium;a.Position=UDim2.fromOffset(13,8);a.Size=UDim2.new(1,-inset,0,23)
        local b=text(row,"",12,C.Muted);b.Position=UDim2.fromOffset(13,32);b.Size=UDim2.new(1,-inset,0,height-35)
        if f.Interface.ShowIcons then
            local portrait=assets.Resolve(title)
            local size=math.clamp(f.Interface.IconSize,24,48)
            local props={Name="ItemPortrait",BackgroundTransparency=1,Position=UDim2.fromOffset(9,(height-size)/2),Size=UDim2.fromOffset(size,size)}
            if portrait then props.Image=portrait;node("ImageLabel",props,row)
            else props.Text=iconFor(title);props.TextSize=math.min(size,28);props.TextColor3=C.Cyan;props.Font=Enum.Font.Gotham;node("TextLabel",props,row)end
            a.Position=UDim2.fromOffset(61,8);a.Size=UDim2.new(1,-inset-48,0,23)
            b.Position=UDim2.fromOffset(61,32);b.Size=UDim2.new(1,-inset-48,0,height-35)
        end
        local getter=type(desc)=="function" and desc or function() return desc or "" end
        table.insert(ui.Bindings,function()local value=tostring(getter());if b.Text~=value then b.Text=value end end)
        if callback then
            if not hideArrow then
                local arrow=text(row,"›",23,C.Cyan);arrow.Position=UDim2.new(1,-36,0,14);arrow.Size=UDim2.fromOffset(25,32)
            end
            wire(row.Activated,function() if callback()~=skipSave then ctx.save() end;ui.Refresh() end)
        end
        return row
    end
    function ui.ToggleRow(title,desc,get,set,reserve)
        local row=ui.Row(title,desc,function() set(not get()) end,reserve,true)
        local switch=node("Frame",{Position=UDim2.new(1,-58,0,22),Size=UDim2.fromOffset(44,23),BorderSizePixel=0},row)
        node("UICorner",{CornerRadius=UDim.new(1,0)},switch)
        local dot=node("Frame",{Size=UDim2.fromOffset(17,17),BackgroundColor3=C.Text,BorderSizePixel=0},switch);node("UICorner",{CornerRadius=UDim.new(1,0)},dot)
        table.insert(ui.Bindings,function() local on=get();switch.BackgroundColor3=on and C.Green or C.Red;dot.Position=UDim2.fromOffset(on and 24 or 3,3) end)
        -- The full row owns the hit target, including the switch.
        return row
    end
    function ui.Number(title,t,key,lo,hi)
        local row=ui.Row(title,tostring(lo).." – "..tostring(hi),nil,115)
        local box=node("TextBox",{Text=tostring(t[key]),ClearTextOnFocus=false,TextColor3=C.Text,Font=Enum.Font.Gotham,TextSize=12,BackgroundColor3=C.Head,BorderSizePixel=0,
            Position=UDim2.new(1,-95,0,17),Size=UDim2.fromOffset(82,31)},row)
        wire(box.FocusLost,function()
            local value=tonumber(box.Text)
            if value and value==value and math.abs(value)~=math.huge then
                if ({IconSize=true,WindowWidth=true,WindowHeight=true,Limit=true,Cap=true,Amount=true,Keep=true,Stock=true,Level=true,Floor=true,Rank=true,MinMembers=true,Cursor=true,Count=true,Power=true,UltDamage=true,Speed=true,AtkSpeed=true,PlayerExp=true,PlayerSpeed=true,ShadowDamage=true,ShadowRange=true,ShadowSpeed=true,WeaponDamage=true})[key]then value=math.floor(value)end
                value=math.clamp(value,lo,hi);if value~=t[key] then t[key]=value;ctx.save() end
            end
            box.Text=tostring(t[key]);if key=="IconSize"then ui.Go(ui.Current.id,ui.Current.params,true)else ui.Refresh()end
        end)
    end
    function ui.Text(title,t,key)
        local row=ui.Row(title,"",nil,200)
        local box=node("TextBox",{Text=tostring(t[key]),ClearTextOnFocus=false,TextColor3=C.Text,Font=Enum.Font.Gotham,TextSize=12,BackgroundColor3=C.Head,BorderSizePixel=0,
            Position=UDim2.new(1,-180,0,17),Size=UDim2.fromOffset(165,31)},row)
        wire(box.FocusLost,function()assert(#box.Text<=512,"Setting is too long");if box.Text~=t[key] then t[key]=box.Text;ctx.save();ui.Refresh() end end)
    end
    function ui.Link(title,desc,id,params)
        assert(ui.Routes[id],"Unregistered route "..tostring(id))
        return ui.Row(title,desc,function() ui.Go(id,params);return skipSave end)
    end
    local function alternateTab(title,desc,id,params)
        return ui.Row(title,desc,function() ui.Go(id,params,true);return skipSave end)
    end
    function ui.Native(title,desc,id,...)
        local args={...}
        return ui.Row(title,desc,function() f.Native(id,table.unpack(args)) end)
    end
    function ui.Job(title,key)
        local j=f.Job(key)
        ui.ToggleRow(title,function() return f.State(key) end,function() return j.Enabled end,function(value) f.Enable(key,value) end)
    end
    function ui.PriorityList(params,defs,settings,orderKey,disabledKey,preferredKey)
        local list=settings[orderKey]
        local ids={};for id in pairs(defs) do table.insert(ids,id) end;table.sort(ids)
        for _,id in ipairs(ids) do if not table.find(list,id) then table.insert(list,id) end end
        for index,id in ipairs(list) do if defs[id] then
            local info=defs[id]
            local row
            if preferredKey then row=ui.ToggleRow(index..". "..tostring(info.Name or id),info.PenaltyText or info.Text or info.Desc or id,function()return settings[preferredKey][id]==true end,function(v)settings[preferredKey][id]=v or nil end,142)
            elseif disabledKey then row=ui.ToggleRow(index..". "..tostring(info.Name or id),info.PenaltyText or info.Text or info.Desc or id,function()return settings[disabledKey][id]~=true end,function(v)settings[disabledKey][id]=not v or nil end,142)
            else row=ui.Row(index..". "..tostring(info.Name or id),info.Text or info.Desc or id,nil,142) end
            for _,spec in ipairs({{-1,"↑",-121},{1,"↓",-91}}) do
                local b=node("TextButton",{Text=spec[2],BackgroundColor3=C.Head,TextColor3=C.Cyan,TextSize=13,BorderSizePixel=0,Size=UDim2.fromOffset(25,24),Position=UDim2.new(1,spec[3],0,4)},row)
                wire(b.Activated,function()
                    local i=table.find(list,id);local target=i and i+spec[1]
                    if i and target>=1 and target<=#list then list[i],list[target]=list[target],list[i] end
                    ctx.save();ui.Go(ui.Current.id,params,true)
                end)
            end
        end end
    end
    function ui.Register(id,title,parent,build)
        assert(not ui.Routes[id],"Duplicate route "..id)
        ui.Routes[id]={Title=title,Parent=parent,Build=build}
    end
    local routeKey=navigation.RouteKey
    function ui.Clear()
        controls.Close();host=body;ui.RowHeight=nil
        for _,c in ipairs(ui.PageConnections) do c:Disconnect() end;table.clear(ui.PageConnections);table.clear(ui.Bindings);table.clear(ui.BindingErrors)
        for _,p in pairs(ctx.legacy) do p.Parent=holding;p.Visible=false end
        for _,x in ipairs(body:GetChildren()) do if not x:IsA("UIListLayout") then x:Destroy() end end
        order=0
    end
    function ui.Go(id,params,replace)
        assert(ui.Routes[id],"Unknown route "..tostring(id));params=params or {}
        if ui.Current then
            ui.Scroll[routeKey(ui.Current.id,ui.Current.params)]=body.CanvasPosition
            if not replace and routeKey(ui.Current.id,ui.Current.params)~=routeKey(id,params) then table.insert(ui.History,ui.Current) end
        end
        ui.Clear();ui.Current={id=id,params=params};heading.Text=string.upper(ui.Routes[id].Title)
        local ok,err=pcall(ui.Routes[id].Build,params)
        if not ok then ui.Section("Unavailable");ui.Label(tostring(err));ctx.report(err) end
        local current=ui.Current;local saved=ui.Scroll[routeKey(id,params)] or Vector2.zero
        body.CanvasPosition=saved
        if type(task.defer)=="function" then task.defer(function() task.wait();if body.Parent and ui.Current==current then body.CanvasPosition=saved end end) end
        local ancestor=id
        while ui.Routes[ancestor] and ui.Routes[ancestor].Parent do ancestor=ui.Routes[ancestor].Parent end
        if ui.NavButtons[ancestor] then ui.ActiveRoot=ancestor end
        for key,b in pairs(ui.NavButtons) do b.BackgroundColor3=key==ui.ActiveRoot and C.Head or C.Panel;b.TextColor3=key==ui.ActiveRoot and C.Cyan or C.Text end
        ui.Refresh()
    end
    function ui.Back()
        local previous=table.remove(ui.History)
        if previous then ui.Go(previous.id,previous.params,true)
        elseif ui.Current and ui.Routes[ui.Current.id].Parent then ui.Go(ui.Routes[ui.Current.id].Parent,{},true) end
    end
    function ui.Refresh()
        if not root.Visible then return end
        if f.Interface.Theme~=appliedTheme then ui.SetTheme(f.Interface.Theme);return end
        navigation.Refresh(ui.Bindings,ui.BindingErrors,ctx.report)
        sub.Text="A R I S E   /   v"..app.Version..(f.Interface.ShowFPS and ("   ·   "..f.Visual.FPS.." FPS") or "")
        local width=math.clamp(math.floor(f.Interface.WindowWidth),440,1400)
        local height=math.clamp(math.floor(f.Interface.WindowHeight),460,1100)
        root.Size=UDim2.fromOffset(width,height)
        upper.Position=UDim2.fromOffset(12,57)
        bottom.Visible=false
        local camera=workspace.CurrentCamera
        if camera then scale.Scale=math.clamp(math.min(camera.ViewportSize.X/(width+20),camera.ViewportSize.Y/(height+30)),.05,1) end
    end
    function ui.SetTheme(name)
        assert(themes.Valid(name),"Unknown theme")
        f.Interface.Theme=name;appliedTheme=name
        local palette=themes.Palette(name,Color3.fromRGB)
        for role,color in pairs(palette)do C[role]=color end
        for object,bindings in pairs(themeBindings)do
            if object.Parent then for property,role in pairs(bindings)do object[property]=C[role]end end
        end
        if ui.Current then ui.Go(ui.Current.id,ui.Current.params,true)end
    end
    function ui.Destroy() ui.Clear() end
    function ui.Legacy(key)
        local p=assert(ctx.legacy[key],"Existing controls unavailable")
        order+=1;p.Parent=body;p.Visible=true;p.Position=UDim2.new();p.Size=UDim2.new(1,-7,0,480);p.LayoutOrder=order
    end
    function ui.List(params,entries,render)
        local filter=tostring(params.search or ""):lower();local list={}
        for _,e in ipairs(entries) do if filter=="" or (tostring(e.id).." "..tostring(e.name)):lower():find(filter,1,true) then table.insert(list,e) end end
        table.sort(list,function(a,b) if tostring(a.name)==tostring(b.name) then return tostring(a.id)<tostring(b.id) end
            return tostring(a.name)<tostring(b.name)
        end)
        local page,pages,first,last=navigation.ListWindow(#list,params.page)
        local search=ui.Row("Search",#list.." entries · page "..page.." / "..pages,nil,200)
        local field=node("TextBox",{Text=params.search or "",PlaceholderText="name or ID",ClearTextOnFocus=false,TextColor3=C.Text,PlaceholderColor3=C.Muted,BackgroundColor3=C.Head,
            TextSize=12,Size=UDim2.fromOffset(165,30),Position=UDim2.new(1,-180,0,18),BorderSizePixel=0},search)
        wire(field.FocusLost,function()
            if field.Text==(params.search or "") then return end
            local p=table.clone(params);p.search=field.Text;p.page=1
            ui.Go(ui.Current.id,p,true)
        end)
        if #list==0 then ui.Label(filter=="" and "No entries available" or "No matches. Clear the search to show all entries.") end
        for i=first,last do render(list[i]) end
        local function changePage(target)
            local p=table.clone(params);p.page=target;ui.Go(ui.Current.id,p,true)
        end
        if page>1 then ui.Row("Previous page",page.." / "..pages,function()changePage(page-1);return skipSave end) end
        if page<pages then ui.Row("Next page",page.." / "..pages,function()changePage(page+1);return skipSave end) end
    end
    function ui.Pick(title,options,get,set)
        local row
        row=ui.Row(title,function()
            local value=get()
            for _,option in ipairs(options())do if option.id==value then return option.label or tostring(value)end end
            return tostring(value)
        end,function()
            controls.Open(title,options,get,function(value)
                set(value);ctx.save()
                if ui.Current then ui.Go(ui.Current.id,ui.Current.params,true)end
            end)
            return skipSave
        end)
        return row
    end
    local function entries(t)
        local rows={};for _,id in ipairs(f.Keys(t)) do local v=t[id];table.insert(rows,{id=id,name=v.Name or v.Title or id,info=v}) end;return rows
    end
    local function catalog(name,field)
        local m=f.Module(name) or {};return field and m[field] or m
    end
    local pageContext={ui=ui,f=f,app=app,cfg=cfg,node=node,wire=wire,C=C,root=root,
        entries=entries,catalog=catalog,alternateTab=alternateTab,ctx=ctx,preferences=preferences,skipSave=skipSave}
    ctx.requireModule("ui/abas/claim/AutoClaim")(pageContext)
    ctx.requireModule("ui/abas/claim/Codes")(pageContext)
    ctx.requireModule("ui/abas/claim/ClaimTargets")(pageContext)
    ctx.requireModule("ui/abas/dungeon/Cartas")(pageContext)
    ctx.requireModule("ui/abas/dungeon/Chaves")(pageContext)
    ctx.requireModule("ui/abas/dungeon/DungeonDetail")(pageContext)
    ctx.requireModule("ui/abas/dungeon/DungeonKeys")(pageContext)
    ctx.requireModule("ui/abas/dungeon/DungeonMain")(pageContext)
    ctx.requireModule("ui/abas/dungeon/DungeonModes")(pageContext)
    ctx.requireModule("ui/abas/dungeon/GauntletCards")(pageContext)
    ctx.requireModule("ui/abas/dungeon/PlayParty")(pageContext)
    ctx.requireModule("ui/abas/dungeon/Runas")(pageContext)
    ctx.requireModule("ui/abas/dungeon/RunRules")(pageContext)
    ctx.requireModule("ui/abas/dungeon/RiftSettings")(pageContext)
    ctx.requireModule("ui/abas/dungeon/CastleFloors202")(pageContext)
    ctx.requireModule("ui/abas/farm/Combat")(pageContext)
    ctx.requireModule("ui/abas/farm/Events")(pageContext)
    ctx.requireModule("ui/abas/farm/Farm")(pageContext)
    ctx.requireModule("ui/abas/farm/FarmAttributes")(pageContext)
    ctx.requireModule("ui/abas/farm/FarmGuild")(pageContext)
    ctx.requireModule("ui/abas/farm/FarmQuests")(pageContext)
    ctx.requireModule("ui/abas/farm/LimitBreakerRefill")(pageContext)
    ctx.requireModule("ui/abas/farm/LimitBreakerMissions")(pageContext)
    ctx.requireModule("ui/abas/farm/Pets")(pageContext)
    ctx.requireModule("ui/abas/farm/Priorities")(pageContext)
    ctx.requireModule("ui/abas/farm/StatTarget")(pageContext)
    ctx.requireModule("ui/abas/misc/Interface")(pageContext)
    ctx.requireModule("ui/abas/misc/Keyboard")(pageContext)
    ctx.requireModule("ui/abas/misc/Misc")(pageContext)
    ctx.requireModule("ui/abas/misc/Session")(pageContext)
    ctx.requireModule("ui/abas/misc/ShareSettings")(pageContext)
    -- Register all pages before validating navigation links.
    local navigationItems={{"⚔ Farm","Farm"},{"🌀 Dungeon","DungeonMain"},{"🎁 Auto Claim","AutoClaim"},{"👑 Priorities","Priorities"},{"⚙ Misc","Misc"}}
    for index,item in ipairs(navigationItems)do
        ui.NavButtons[item[2]]=fixedButton(item[1],upper,UDim2.new((index-1)/#navigationItems,2,0,2),UDim2.new(1/#navigationItems,-4,1,-4),function()table.clear(ui.History);ui.Go(item[2],{},true)end)
    end
    local dragging,at,origin
    header.Active=true
    ctx.connect(header.InputBegan,function(input) if input.UserInputType==Enum.UserInputType.MouseButton1 then dragging=true;at=input.Position;origin=root.Position end end)
    ctx.connect(ctx.input.InputEnded,function(input) if input.UserInputType==Enum.UserInputType.MouseButton1 then dragging=false end end)
    ctx.connect(ctx.input.InputChanged,function(input) if dragging and input.UserInputType==Enum.UserInputType.MouseMovement then local delta=input.Position-at;root.Position=UDim2.new(origin.X.Scale,origin.X.Offset+delta.X,origin.Y.Scale,origin.Y.Offset+delta.Y) end end)
    for id,route in pairs(ui.Routes) do assert(not route.Parent or ui.Routes[route.Parent],"Missing parent for "..id) end
    ui.Go("Farm",{},true)
    return ui
end

end
factories["ui/Themes"] = function(requireModule)
-- Palette data is portable; the host supplies Color3 conversion.
local themes = {}
themes.Names = {"Midnight", "Ocean", "Violet", "Amber", "Red neon", "High contrast"}
local palettes = {
    Midnight = {Bg={8,10,12},Panel={12,16,20},Head={18,29,37},Cyan={0,221,238},Text={236,241,244},Muted={144,159,169}},
    Ocean = {Bg={1,17,25},Panel={6,29,39},Head={12,48,61},Cyan={0,205,235},Text={235,246,250},Muted={140,171,183}},
    Violet = {Bg={16,12,28},Panel={29,22,44},Head={45,32,65},Cyan={185,143,255},Text={246,239,255},Muted={177,160,197}},
    Amber = {Bg={24,19,12},Panel={38,30,18},Head={57,43,23},Cyan={255,192,82},Text={255,247,229},Muted={195,173,136}},
    -- Palette adapted from the supplied spidyhub_vykron_ui.lua; optional, not a parity claim.
    ["Red neon"] = {Bg={12,8,12},Panel={22,14,22},Head={35,18,35},Cyan={255,40,90},Text={255,245,250},Muted={160,120,140}},
    ["High contrast"] = {Bg={0,0,0},Panel={16,16,16},Head={40,40,40},Cyan={100,230,255},Text={255,255,255},Muted={211,211,211}},
}
function themes.Palette(name, rgb)
    local result = {}
    for key, value in pairs(palettes[name] or palettes.Ocean) do result[key] = rgb(value[1], value[2], value[3]) end
    result.Green, result.Red = rgb(26,196,103), rgb(213,62,72)
    return result
end
function themes.Valid(name) return palettes[name] ~= nil end
return themes

end
factories["ui/abas/claim/AutoClaim"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("AutoClaim","Auto claim",nil,function()
        ui.Section("Quests")
        for _,category in ipairs({"Daily","Weekly","Normal","PassDaily","PassWeekly"}) do f.ClaimJob(category);ui.Job(category.." quests","claim/"..category) end
        ui.Link("Guild missions","Native guild mission progress and claims","FarmGuild")
        ui.Section("Rewards")
        f.ClaimJob("Achievements");ui.Job("Achievements","claim/Achievements");f.ClaimJob("Pass");ui.Job("Battle Pass","claim/Pass")
        f.Login();ui.Job("Auto daily login","claim/Login")
        f.Gifts();ui.Job("Auto claim inbox gifts","claim/Gifts")
        ui.Link("Gift categories and inbox","Player gifts and game compensation rewards","ClaimTargets",{kind="Gifts"})
        f.Apex();ui.Job("Auto claim Apex tiers","claim/Apex")
        ui.Link("Apex row priorities","Select rows and inspect eligible next tiers","ClaimTargets",{kind="Apex"})
        ui.Native("Daily login details","Current login reward eligibility","daily");ui.Native("Event rewards","Available seasonal rewards","event_cauldron")
        ui.Link("Codes","Redeem an entered code","Codes")
        ui.Section("Claim coordination")
        local settings=f.Setting("claim/coordination",{Cooldown=10,Timeout=15,SentAt={},Receipts={},Blocked={}})
        ui.Number("Duplicate cooldown",settings,"Cooldown",1,120)
        ui.Number("Acknowledgement timeout",settings,"Timeout",5,120)
        ui.Label(function()local waiting,blocked=f.ClaimLedger.Count();return "Pending claims: "..waiting.." · blocked holds: "..blocked end)
        ui.Row("Clear blocked claim holds","Only after checking whether the previous claim succeeded; allows a later retry",function()f.ClaimLedger.ResetBlocked()end)
    end)

end

end
factories["ui/abas/claim/ClaimTargets"] = function(requireModule)
return function(env)
    local ui,f=env.ui,env.f
    ui.Register("ClaimTargets","Reward targets","AutoClaim",function(params)
        if params.kind=="Apex"then
            local job=f.Apex()
            ui.Job("Auto claim Apex tiers","claim/Apex")
            ui.Number("Session Apex claim limit",job.Settings,"Limit",1,1000)
            ui.Label("Claims only the next earned tier. Insignia crafting and purchases are separate and are not performed.")
            ui.Section("Row selection and priority")
            ui.PriorityList(params,f.ApexRows.Definitions(f.ApexDefinitions()),job.Settings,"Order","Disabled")
            ui.Section("Eligible next tiers")
            local candidates=f.ApexCandidates()
            if #candidates==0 then ui.Label("No selected Apex tier is currently ready.")end
            for _,tier in ipairs(candidates)do ui.Row(tier.Name,"Tier "..tier.Level.." · goal "..tier.Goal.." · ID "..tier.Id)end
        else
            local job=f.Gifts();local settings=job.Settings
            ui.Job("Auto claim inbox gifts","claim/Gifts")
            ui.ToggleRow("Player gifts","Items already present in your received-gift inbox",function()return settings.Players end,function(value)settings.Players=value end)
            ui.ToggleRow("Game / compensation rewards","Received server gifts already present in the inbox",function()return settings.Server end,function(value)settings.Server=value end)
            ui.Number("Session gift claim limit",settings,"Limit",1,1000)
            ui.Section("Matching inbox entries")
            local candidates=f.GiftCandidates()
            if #candidates==0 then ui.Label("No gifts match the selected inbox categories.")end
            ui.List(params,(function()local list={};for _,gift in ipairs(candidates)do table.insert(list,{id=tostring(gift.Id),name=gift.Name,info=gift})end;return list end)(),function(entry)
                ui.Row(entry.name,(entry.info.Player and"Player gift"or"Game reward").." · ID "..entry.id)
            end)
        end
        ui.Label("Eligibility is read locally. A request is not a successful claim until the server updates its receipt.")
    end)
end

end
factories["ui/abas/claim/Codes"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("Codes","Codes","AutoClaim",function()
        local j=f.Codes();local s=j.Settings
        local row=ui.Row("Codes","One per line or separated by commas");row.Size=UDim2.new(1,-7,0,165)
        local box=node("TextBox",{Text=s.Text,PlaceholderText="Enter codes",MultiLine=true,ClearTextOnFocus=false,TextColor3=C.Text,BackgroundColor3=C.Head,TextSize=13,
            TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top,Position=UDim2.fromOffset(10,65),Size=UDim2.new(1,-20,1,-75)},row)
        wire(box.FocusLost,function()assert(#box.Text<16000,"Code list is too long");if box.Text~=s.Text then s.Text=box.Text;ctx.save() end end)
        ui.Number("Session code submission limit",s,"Limit",1,1000);ui.Job("Auto submit entered codes","claim/Codes")
        ui.Row("Reset submitted list","Explicitly permits entered codes to be submitted again",function()s.Submitted={};j.Submitted=s.Submitted;j.Used=0 end)
        ui.Label("Submitted is not a successful redemption. The game's response determines valid, expired or already used codes.")
    end)

end

end
factories["ui/abas/dungeon/Cartas"] = function(requireModule)
return function(env)
    local ui,app=env.ui,env.app
    ui.Register("Cartas","Time Trial cards","DungeonMain",function(p)
        local r=assert(app.Runs);local s=r.Settings.Trial
        local curses=p.kind=="Curses"
        ui.Pick("Cards",function()return{{id="Buffs",label="Buffs"},{id="Curses",label="Penalties"}}end,function()return curses and"Curses"or"Buffs"end,function(value)ui.Go("Cartas",{kind=value},true)end)
        ui.Job("Auto Cards","run/trialcards")
        ui.Label("Penalties first; buffs break ties. Selected cards take priority; remaining order is used when none are offered.")
        ui.Number("NPC entry delay (0 = instant)",s,"NPCDelay",0,10)
        ui.Number("Card selection delay (0 = instant)",s,"Delay",0,10)
        ui.ToggleRow("Allow remaining cards as fallback","Keeps mandatory choices moving",function()return s.Fallback end,function(v)s.Fallback=v end)
        ui.Section(curses and"Penalties — least harmful first"or"Buffs — most desired first")
        ui.PriorityList(p,r.Definitions(curses and"Curses"or"Buffs"),s,curses and"CurseOrder"or"Order",nil,curses and"PreferredCurses"or"Preferred")
    end)
end

end
factories["ui/abas/dungeon/CastleFloors202"] = function(requireModule)
return function(env)
    local ui,app=env.ui,env.app
    ui.Register("CastleFloors202","Floors and speed","DungeonMain",function(params)
        local profile=app.Dungeon.Profile(params.mode)
        local settings=assert(app.Dungeon.Entry(profile.Id),"Mode settings unavailable")
        ui.Section(profile.Name)
        if profile.Kind=="castle"then
        ui.ToggleRow("Native next-floor progression","Uses the native AFK castle floor control while Auto Dungeon is active",function()return settings.NativeFloors~=false end,function(value)settings.NativeFloors=value end)
        ui.ToggleRow("Auto Replay with Gems","Reset from inside the finished castle using Gems, then re-enter this checkpoint",function()return settings.AutoReplay end,function(value)
            app.Dungeon.SetCastleReplay(profile.Id,value)
        end)
        ui.Row("Retry native next-floor portal","Retry the current portal after clearing a blocking native dialog",function()if app.NativeAFK then app.NativeAFK.RetryPortal()end end)
        ui.Label(function()return app.NativeAFK and app.NativeAFK.Status or "Native AFK controller unavailable"end)
        end
        if profile.Id=="heavenly"and settings.AllowGroup then ui.Label("Heavenly party checkpoints stop before the final floor. Disable Play in party for solo floor 1000.")end
        ui.Pick("Starting checkpoint",function()return app.Dungeon.Checkpoints(profile.Id)end,function()return settings.Checkpoint end,function(value)settings.Checkpoint=value end)
        if profile.Kind=="castle"then
            ui.ToggleRow("Leave castle at floor","Returns to the world; turn off Gems replay to use this optional exit rule",function()return app.Dungeon.CastleExitEnabled(profile.Id)end,function(value)
                app.Dungeon.SetCastleExit(profile.Id,value);ui.Go("CastleFloors202",{mode=profile.Id},true)
            end)
            if app.Dungeon.CastleExitEnabled(profile.Id)then ui.Number("Leave at floor",settings,"ExitFloor",1,1000)end
            ui.Label("Gems replay resets inside the castle. This separate exit rule is off unless explicitly enabled for this castle.")
        end
        ui.Disabled("Auto Speed","Mode speed control is not available in this build")
        ui.Disabled("Start / exit floor per speed","Per-speed rules are not available in this build")
    end)
end

end
factories["ui/abas/dungeon/Chaves"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("Chaves","Select option",nil,function(p)
        assert(type(p.options)=="function" and type(p.set)=="function","Open this picker from its owning settings page")
        ui.Section(p.title or p.kind or "Options")
        local list={};for _,v in ipairs(p.options()) do table.insert(list,{id=v.id,name=v.label}) end
        ui.List(p,list,function(e) ui.Row(e.name,tostring(e.id),function() p.set(e.id);ui.Back() end) end)
    end)

end

end
factories["ui/abas/dungeon/DungeonDetail"] = function(requireModule)
return function(env)
    env.ui.Register("DungeonDetail","Mode details","DungeonModes",function(params)
        env.app.Dungeon.Select(params.mode)
        env.ui.Go("DungeonMain",{},true)
    end)
end

end
factories["ui/abas/dungeon/DungeonKeys"] = function(requireModule)
return function(env)
    local ui,app=env.ui,env.app
    ui.Register("DungeonKeys","Keys and passes","DungeonMain",function(params)
        local view=app.Dungeon;local profile=view.Profile(params.mode)
        local settings=assert(view.Entry(profile.Id),"Native entry settings unavailable")
        ui.Section(profile.Name)
        ui.Pick("Key / pass",function()return view.Keys(profile.Id)end,function()return settings.Key end,function(value)settings.Key=value end)
        ui.Label("Only native key IDs are used. Ownership, release, season and leader checks still apply when entering.")
        ui.Disabled("Cycle keys automatically","Automatic key rotation is not available in this build")
        ui.Row("Back to selected dungeon","Return to this dungeon's settings",function()view.Select(profile.Id);ui.Go("DungeonMain",{},true)end)
    end)
end

end
factories["ui/abas/dungeon/DungeonMain"] = function(requireModule)
return function(env)
    local ui,f,app,cfg,ctx=env.ui,env.f,env.app,env.cfg,env.ctx
    ui.Register("DungeonMain","Dungeon",nil,function(params)
        local view=assert(app.Dungeon,"Dungeon view unavailable")
        if params.mode then view.Select(params.mode)end
        local profile=view.Profile()
        local settings,job,key=view.Entry(profile.Id)
        ui.Columns(function()
            ui.Card("🛡 DUNGEON",function()
                ui.Banner(profile.Image,profile.Name,nil,function()ui.Go("DungeonModes",{category=profile.Category})end)
                ui.Row("Select Mode",profile.Name,function()ui.Go("DungeonModes",{category=profile.Category})end)
                ui.Link("▦ Open Modes","World and event modes","DungeonModes",{category=profile.Category})
                if settings then
                    if profile.Kind=="key"or profile.Kind=="trick"then
                        ui.Pick("Key / pass",function()return view.Keys(profile.Id)end,function()return settings.Key~=""and settings.Key or cfg.Key end,function(value)settings.Key=value end)
                        ui.Link("Auto Keys","Owned keys, pass variants and entry settings","DungeonKeys",{mode=profile.Id})
                        if profile.Kind=="trick"then ui.Disabled("Automatic choice between rooms","Not available in this build")end
                    elseif profile.Kind=="castle"or profile.Kind=="wave"then
                        ui.Pick(profile.Kind=="castle"and"Starting floor / unlocked only"or"Starting wave / unlocked only",function()return view.Checkpoints(profile.Id)end,function()return settings.Checkpoint end,function(value)settings.Checkpoint=value end)
                    elseif profile.Kind=="difficulty"then
                        ui.Pick("Difficulty",function()return view.Difficulties(profile.Id)end,function()return settings.Difficulty end,function(value)settings.Difficulty=value end)
                    elseif profile.Kind=="gauntlet"then
                        ui.Number("Starting level",settings,"Level",1,100000)
                        ui.Pick("Replay level",function()return{{id="Current",label="Current level"},{id="Next",label="Next available"}}end,function()return app.Runs.Settings.Replay.NextLevel and"Next"or"Current"end,function(value)app.Runs.Settings.Replay.NextLevel=value=="Next"end)
                        ui.Link("Cards & pacts","Gauntlet powers, exclusions and pact choices","GauntletCards",{kind="Cards"})
                        ui.Disabled("Auto Max","Not available in this build")
                    elseif profile.Kind=="rift"then
                        ui.Number("Starting Rift level",settings,"Level",1,100000)
                        ui.Link("Island route and checkpoint options","Rift level and native island entry","RiftSettings",{mode=profile.Id})
                    end
                end
                if profile.Runes then ui.Link("Configure runes","Owned rune copies, order and party slots","Runas")end
                if profile.Cards then ui.Link("Trial cards","Buffs, penalties, priorities and fallback","Cartas",{kind="Buffs"})end
                if profile.Floors then ui.Link("Floors and speed","Starting/exit floors and supported speed controls","CastleFloors202",{mode=profile.Id})end
            end)
            ui.Card("👥 TEAMS",function()
                ui.Pick("Selected saved team",ctx.teamOptions,function()return cfg.Team end,function(value)cfg.Team=value end)
                ui.Row("Equip selected team now","Apply the saved team through the game's team action",app.Actions.EquipTeam)
                ui.Link("Saved teams & pets","Team controls, pets and equipment","Pets")
                ui.Disabled("Switch teams A ↔ B","Timed team alternation is not available in this build")
            end)
        end,function()
            ui.Card("Automation",function()
                if job then
                    ui.ToggleRow("Auto Dungeon",function()return view.Status(profile.Id)end,function()
                        local combat=app.DungeonCombat
                        return job.Enabled or combat and combat.Job.Enabled and combat.Settings.Mode==profile.NativeId
                    end,function(value)view.Enable(profile.Id,value)end)
                    ui.ToggleRow("Farm mobs inside dungeon","Includes dungeon bosses and continues after travel",function()return settings.AutoFarm~=false end,function(value)
                        settings.AutoFarm=value
                        if app.DungeonCombat and(job.Enabled or app.DungeonCombat.Settings.Mode==profile.NativeId and app.DungeonCombat.Job.Enabled)then
                            if value then app.Actions.PrepareContinuation()end
                            app.DungeonCombat.Arm(profile.NativeId,value)
                        end
                    end)
                    ui.Label("Runs while Auto Dungeon is enabled; native entry and acknowledgement checks still apply.")
                else ui.Disabled("Auto Dungeon","Native entry is required for this mode")end
                local replay=view.ReplayKind(profile.Id)
                if profile.Kind=="castle"and settings then
                    ui.ToggleRow("Auto Replay with Gems","Reset a finished castle in place with native Gems cost, then re-enter the selected floor",function()return settings.AutoReplay end,function(value)
                        view.SetCastleReplay(profile.Id,value)
                    end)
                    ui.Label("Gems price follows the native best-floor formula. Resets wait for acknowledgement.")
                elseif replay then
                    ui.ToggleRow("Auto Replay","Responds to the mode's supported replay offer",function()return app.Runs.Settings.Replay[replay]=="Again"and app.Runs.ReplayJob.Enabled end,function(value)view.SetReplay(profile.Id,value and"Again"or"Off")end)
                    if replay~="Gauntlet"then ui.ToggleRow("Auto Leave","Responds to the offered leave/back-to-world option",function()return app.Runs.Settings.Replay[replay]=="Leave"and app.Runs.ReplayJob.Enabled end,function(value)view.SetReplay(profile.Id,value and"Leave"or"Off")end)
                    else ui.Disabled("Auto Leave","Not available for this mode in this build")end
                else ui.Disabled("Auto Replay","Not available for this mode in this build");ui.Disabled("Auto Leave","Use the native result screen")end
                ui.Disabled("Auto Dodge","Not available in this build")
            end)
            ui.Card("👥 Play in party",function()
                if settings and f.CanGroup(profile.NativeId)then
                    ui.ToggleRow("Play in party","Only starts parties you lead, subject to the configured minimum",function()return settings.AllowGroup end,function(value)settings.AllowGroup=value end)
                    ui.Number("Minimum members",settings,"MinMembers",1,profile.MaxMembers)
                else ui.Label("This mode currently uses solo entry.")end
                ui.Link("Party participants","Native party, participants and entry controls","PlayParty",{mode=profile.Id})
            end)
            ui.Card("📊 Dungeon Status",function()
                ui.Label(function()return view.Status(profile.Id)end)
                ui.Label(profile.Line)
                ui.Row("Open native entry","Inspect the game's current eligibility and party settings",function()cfg.Mode=f.PartyMode(profile.NativeId);app.Actions.OpenParty()end)
                ui.Link("Advanced run rules","Replay policies and castle return condition","RunRules")
            end)
        end)
    end)
end

end
factories["ui/abas/dungeon/DungeonModes"] = function(requireModule)
return function(env)
    local ui,app=env.ui,env.app
    ui.Register("DungeonModes","Select Mode","DungeonMain",function(params)
        local view=assert(app.Dungeon)
        local category=params.category or view.Settings.Category
        if category~="events"then category="world"end
        ui.Pills({{id="world",label="World"},{id="events",label="Events"}},function()return category end,function(value)params.category=value;view.Settings.Category=value end)
        local profiles=view.Profiles.Filter(category)
        ui.Label(#profiles.." modes · select a card to open its settings")
        ui.ModeGrid(profiles,function(id)view.Select(id);ui.Go("DungeonMain",{},false)end)
    end)
end

end
factories["ui/abas/dungeon/GauntletCards"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("GauntletCards","Gauntlet cards & pacts","DungeonMain",function(p)
        if p.kind=="Pacts" then
            alternateTab("Cards","Gauntlet card catalog","GauntletCards",{kind="Cards"})
        else
            alternateTab("Pacts","Gauntlet pact catalog","GauntletCards",{kind="Pacts"})
        end
        local r=assert(app.Runs,"Run controller unavailable")
        if p.kind=="Pacts" then
            local s=r.Settings.Pacts;ui.Job("Auto accept selected pacts","run/gauntletpacts");ui.Number("Session pact limit",s,"Limit",1,1000)
            for _,e in ipairs(entries(r.Definitions("Pacts"))) do ui.ToggleRow(e.name,e.info.Desc or e.id,function()return s.Allowed[e.id]==true end,function(v)s.Allowed[e.id]=v or nil end) end
        else
            local s=r.Settings.Gauntlet;ui.Job("Auto choose offered powers","run/gauntletcards");ui.Number("Session power limit",s,"Limit",1,1000)
            ui.ToggleRow("Allow unlisted fallback","Uses rarity after configured priorities",function()return s.Fallback end,function(v)s.Fallback=v end)
            ui.PriorityList(p,r.Definitions("Gauntlet"),s,"Order","Disabled")
        end
    end)

end

end
factories["ui/abas/dungeon/PlayParty"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("PlayParty","Party & run controls","DungeonMain",function() ui.Link("Run automation rules","Replay and exit conditions","RunRules");ui.Legacy("party") end)

end

end
factories["ui/abas/dungeon/RiftSettings"] = function(requireModule)
return function(env)
    local ui,app=env.ui,env.app
    ui.Register("RiftSettings","Island Rifts","DungeonMain",function()
        local settings=assert(app.Dungeon.Entry("rift"),"Rift settings unavailable")
        ui.Number("Starting level",settings,"Level",1,100000)
        ui.Label("The native Rift opens on your current island. The game validates the selected level.")
        ui.Disabled("Auto Next / maximum checkpoint","Not available in this build")
        ui.Disabled("Auto Islands / island route","Not available in this build")
        ui.Row("Open native Rift party","Use the game's current island and level choices",function()env.cfg.Mode="rift";env.app.Actions.OpenParty()end)
    end)
end

end
factories["ui/abas/dungeon/RunRules"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("RunRules","Run rules","DungeonMain",function()
        local r=app.Runs;assert(r,"Run controller unavailable")
        local s=r.Settings.Replay
        ui.Job("Auto respond to replay offers","run/replay")
        for _,kind in ipairs({"Trial","Dungeon","Raid","Gauntlet"}) do ui.Pick(kind.." replay policy",function()
            local opts={{id="Off",label="Off"},{id="Again",label="Play again"}}
            if kind~="Gauntlet" then table.insert(opts,{id="Leave",label="Back to world"}) end
            return opts
        end,function()return s[kind] end,function(v)s[kind]=v end) end
        ui.ToggleRow("Use next offered Gauntlet level","Only uses the level offered by the completed run",function()return s.NextLevel end,function(v)s.NextLevel=v end)
        ui.Number("Decision delay",s,"Delay",.25,10);ui.Number("Session replay decision limit",s,"Limit",1,1000)
        ui.Section("Castle exit")
        local profile=app.Dungeon.Profile()
        if profile.Kind=="castle"then ui.Link("Castle replay and optional floor exit","Configure the selected castle; inside Gems replay takes priority","CastleFloors202",{mode=profile.Id})
        else ui.Label("Select Infernal or Heavenly Castle to configure its optional floor exit.")end
    end)

end

end
factories["ui/abas/dungeon/Runas"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("Runas","Portal runes","DungeonMain",function(p)
        local gate=assert(f.Gates,"Gate setup module unavailable");local s=gate.Settings
        ui.Label(gate.Status)
        ui.Label(function()
            local every,open=gate.Schedule()
            return every and ("Gate interval: "..tostring(every/60).." min · open duration "..tostring(open and open/60 or "unknown").." min") or "Gate interval unavailable in current balance data"
        end)
        ui.Job("Apply selected runes to my portal party","runes/gate")
        ui.Number("Keep copies of each rune",s,"Reserve",0,100000)
        ui.Number("Session rune operation limit",s,"Limit",1,10000)
        ui.ToggleRow("Replace occupied selected slots","Removes a different rune before adding the selected one",function()return s.ReplaceExisting end,function(v)s.ReplaceExisting=v end)
        ui.Section("Selected slots · "..#s.Slots.." / 9")
        local defs=catalog("ItemsInfo")
        for index,id in ipairs(s.Slots)do
            local row=ui.Row(index..". "..tostring(defs[id] and defs[id].Name or id),"Remove this selection",function()gate.Remove(index);ui.Go("Runas",p,true)end)
            for _,spec in ipairs({{-1,"↑",-91},{1,"↓",-61}})do
                local b=node("TextButton",{Text=spec[2],BackgroundColor3=C.Head,TextColor3=C.Cyan,TextSize=13,BorderSizePixel=0,Size=UDim2.fromOffset(25,24),Position=UDim2.new(1,spec[3],0,4)},row)
                wire(b.Activated,function()gate.Move(index,spec[1]);ctx.save();ui.Go("Runas",p,true)end)
            end
        end
        ui.Pick("Add another rune copy",function()
            local opts={};for _,e in ipairs(gate.Catalog())do if e.owned>0 then table.insert(opts,{id=e.id,label=e.name.." · owned "..e.owned})end end;return opts
        end,function()return "Choose an owned rune"end,function(id)gate.Add(id)end)
        ui.Row("Clear rune selections","Stops rune setup and clears the local plan",function()f.Enable("runes/gate",false);table.clear(s.Slots);ui.Go("Runas",p,true)end)
        ui.Section("Owned runes · multi-select")
        ui.List(p,gate.Catalog(),function(e)
            ui.ToggleRow(e.name,function()return "Owned "..f.Item(e.id).." · selected copies "..gate.Count(e.id).." · "..e.id end,
                function()return gate.Count(e.id)>0 end,function(v)gate.Select(e.id,v);ui.Go("Runas",p,true)end)
        end)
        ui.Row("Open portal party","Inspect the game's native slot configuration",function()cfg.Mode="dungeon";app.Actions.OpenParty()end)
        ui.Label("Nine is the selection ceiling. The current gate's server-provided capacity, inventory and leader checks still apply. Opening this page does not apply or consume a rune.")
    end)

end

end
factories["ui/abas/farm/Combat"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("Combat","Combat & targeting","Farm",function() ui.Legacy("farm");ui.Link("Saved teams & pets","Equip best and saved team controls","Pets") end)

end

end
factories["ui/abas/farm/Events"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("Events","Events & raids","Farm",function() ui.Native("Open game modes","Live availability and requirements","modes");ui.Link("Mode catalog","Dungeon, raid and event entries","DungeonModes") end)

end

end
factories["ui/abas/farm/Farm"] = function(requireModule)
return function(env)
    local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
    ui.Register("Farm","Farm",nil,function()
        ui.Columns(function()
            ui.Card("⚔ COMBAT",function()
                ui.ToggleRow("Auto Farm Mobs",function()return app.Status end,function()return app.Running end,app.SetFarm)
                ui.ToggleRow("Fast Click","Use the selected attack-attempt rate",function()return cfg.SwordRate>1 end,function(value)cfg.SwordRate=value and 2 or 1 end)
                ui.Pick("Fast Click rate",function()return{{id=1,label="1×"},{id=2,label="2×"},{id=4,label="4×"}}end,function()return cfg.SwordRate end,function(value)cfg.SwordRate=value end)
                ui.Link("Combat and targeting","Loaded islands, boss filters, highest HP, radius and pets","Combat")
            end)
            ui.Card("📜 PROGRESSION",function()
                ui.Disabled("Auto Quest","Automatic quest-objective targeting is not available in this build")
                ui.Job("Auto Rebirth","progress/rebirth")
                ui.Link("Configure attributes","Targets, Auto Max and stat order","FarmAttributes")
                if app.LimitBreaker then
                    ui.ToggleRow("Limit Breaker",function()return f.State("farm/limitbreaker")end,function()return app.LimitBreaker.Job.Enabled end,app.LimitBreaker.Enable)
                end
                ui.Link("Limit Breaker settings","Quest priorities, ticket resets, refill and fixed island","FarmQuests")
            end)
            ui.Card("📊 STATUS AND ACTIVITY",function()
                ui.Label(function()return app.Status end)
                ui.Label(function()return "Kills "..app.Kills.." · attacks "..app.AttackCalls.." · retries "..app.FarmRetries.." · requests "..f.Requests end)
                ui.Link("Activity priorities","Order current jobs and inspect ownership","Priorities")
            end)
        end,function()
            ui.Card("🛡 RAIDS",function()
                for _,name in ipairs({"Dedu Raid","Winter Raid","Jungle Raid","Giants Raid","Storm","World Boss"})do ui.Disabled(name,"Not available in this build")end
                ui.Link("Guild Boss","Native guild roster, missions and boss controls","FarmGuild")
                ui.Disabled("Arena Summon","Not available in this build")
                ui.Disabled("Auto Gate Sigil","Not available in this build")
                ui.Link("Event dungeon modes","Hospital, Halloween, Architect, Dragon, Eclipse and winter modes","DungeonModes",{category="events"})
            end)
            ui.Card("📖 GEAR TOME",function()ui.Disabled("Gear Tome","Not available in this build")end)
        end)
    end)
end

end
factories["ui/abas/farm/FarmAttributes"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("FarmAttributes","Attributes & rebirth","Farm",function()
        ui.ToggleRow("Auto rebirth (game setting)","Native rebirth and restoration of your stat split",function() return f.Data("Settings","AutoRebirth")==true end,function(v) f.SetGameSetting("AutoRebirth",v) end)
        ui.Label(function() return "Level "..tostring(f.Data("Level")).." · Rebirths "..tostring(f.Data("Rebirths")).." · Free points "..tostring(f.Data("SkillPoints")) end)
        local progression=assert(app.Progression,"Progression controller unavailable")
        ui.Section("Rebirth target")
        ui.Number("Stop at rebirth",progression.Rebirth,"Cap",1,100000)
        ui.Job("Auto rebirth to target","progress/rebirth")
        ui.Section("Attribute priorities")
        local defs=catalog("StatsInfo","Info")
        ui.PriorityList({},defs,progression.Stats,"Order")
        ui.Job("Distribute points in priority order","progress/stats")
        for _,id in ipairs(progression.Stats.Order)do
            local info=defs[id]
            if info then
                local name=info.Name or id
                ui.ToggleRow("Auto max · "..name,"Follows the current rebirth's stat cap",function()return progression.Stats.AutoMax[id]==true end,function(v)progression.Stats.AutoMax[id]=v end)
                ui.Number("Target · "..name,progression.Stats.Targets,id,0,progression.StatCap())
                ui.Link("Individual profile · "..name,info.Desc or id,"StatTarget",{id=id})
            end
        end
        ui.Native("Open attributes","Native stat builds and presets","stats")
    end)

end

end
factories["ui/abas/farm/FarmGuild"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("FarmGuild","Guild bosses","Farm",function() ui.Legacy("guild") end)


end

end
factories["ui/abas/farm/FarmQuests"] = function(requireModule)
return function(env)
    local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
    ui.Register("FarmQuests","Limit Breaker","Farm",function()
        local controller=assert(app.LimitBreaker,"Limit Breaker unavailable")
        local s=controller.Settings
        ui.Columns(function()
            ui.Card("LIMIT BREAKER",function()
                ui.ToggleRow("Limit Breaker",function()return f.State("farm/limitbreaker")end,function()return controller.Job.Enabled end,controller.Enable)
                ui.Label("Highest activity priority. Runs until you switch it off; no session action or reset-ticket budget.")
            end)
            ui.Card("QUESTS AND PRIORITIES",function()
                ui.Pick("Quest / reset scope",function()return{{id="Both",label="Daily and Weekly"},{id="Daily",label="Daily only"},{id="Weekly",label="Weekly only"}}end,
                    function()return s.Daily and s.Weekly and"Both"or s.Weekly and"Weekly"or"Daily"end,
                    function(value)s.Daily=value~="Weekly";s.Weekly=value~="Daily"end)
                ui.Link("Select and organize quests","Daily / Weekly selection, ordering and interleaving","LimitBreakerMissions",{category="Daily"})
                ui.ToggleRow("Claim completed objectives","Independent of the Auto Claim tab",function()return s.AutoClaim end,function(value)s.AutoClaim=value end)
                ui.ToggleRow("Travel for dungeon objectives","Enter supported quest modes; fixed island applies to world mobs",function()return s.AutoTravel end,function(value)s.AutoTravel=value end)
            end)
            ui.Card("TICKET RESETS",function()
                ui.ToggleRow("Reset quests with tickets","Each category resets once its selected quests are finished and claimed",function()return s.ResetWithTickets end,function(value)s.ResetWithTickets=value end)
                ui.Number("Wait after completion (seconds)",s,"CompletionDelay",0,3600)
                ui.Number("Minimum time between resets (seconds)",s,"ResetInterval",0,86400)
                ui.Number("Keep at least this many tickets",cfg,"ResetReserve",0,100000)
                ui.Label("0 seconds means immediate after claims. Unselected quests do not block resets. A reset replaces its entire board.")
            end)
        end,function()
            ui.Card("TICKET REFILL",function()
                ui.ToggleRow("Auto refill tickets","Time Trial detour when reset tickets run low",function()return s.LowTickets=="TimeTrial"end,function(value)s.LowTickets=value and"TimeTrial"or"Wait"end)
                ui.Link("Time Trial refill settings","Difficulty, schedule, card choices and team switching","LimitBreakerRefill")
                ui.Label(function()return app.TicketRefill and app.TicketRefill.Status or"Refill controller unavailable"end)
            end)
            ui.Card("FIXED ISLAND",function()
                ui.ToggleRow("Fixed island","World mobs stay on this island; no island cycling",function()return s.FixedIsland end,function(value)s.FixedIsland=value end)
                ui.Pick("Island — all worlds",function()return app.WorldTravel and app.WorldTravel.Options()or{}end,function()return s.Island end,function(value)s.Island=value end)
                ui.Label("Includes the native island catalog across all worlds. World rank, release and native teleport requirements still apply.")
            end)
            ui.Card("STATUS",function()
                ui.Label(function()return "Tickets: "..f.Item("Ticket").." / "..tostring(app.TicketRefill and app.TicketRefill.Target()or"capacity unavailable").." · spent on resets: "..app.ResetSpent end)
                ui.Label(function()return "Daily reset: "..tostring(app.QuestBoards.Price("Daily")or"unavailable").." · Weekly reset: "..tostring(app.QuestBoards.Price("Weekly")or"unavailable")end)
                ui.Row("Retry selected claims","Recover unconfirmed selected claim holds",function()
                    local count=f.RetrySelectedQuests();controller.Job.At=0
                    controller.Job.State,controller.Job.Reason="Ready","Recovered "..count.." selected claim holds"
                end)
            end)
        end)
    end)
end

end
factories["ui/abas/farm/LimitBreakerMissions"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("LimitBreakerMissions","Quest priorities","FarmQuests",function(p)
        local category=p.category=="Weekly" and "Weekly" or "Daily"
        ui.Pick("Quest board",function()return{{id="Daily",label="Daily"},{id="Weekly",label="Weekly"}}end,function()return category end,function(value)ui.Go("LimitBreakerMissions",{category=value},true)end)
        local controller=app.LimitBreaker
        if controller then
            ui.Pick("Quest strategy",function()return{{id="DailyFirst",label="Daily first"},{id="WeeklyFirst",label="Weekly first"},{id="Interleave",label="Interleave by quest priority"}}end,function()return controller.Settings.Strategy end,function(value)controller.Settings.Strategy=value end)
            ui.Row("Select current board","Include every current "..category.." quest",function()controller.SelectAll(category,true)end)
            ui.Row("Clear current board selection","Remove the current "..category.." quests",function()controller.SelectAll(category,false)end)
        end
        ui.Section(category)
        local defs=catalog("QuestsInfo")[category] or {};local s=f.Setting("priority/"..category,{Order={}})
        for _,id in ipairs(f.Keys(defs)) do if not table.find(s.Order,id) then table.insert(s.Order,id) end end
        for index,id in ipairs(s.Order) do
            local info=defs[id]
            if info then
                local function progress()
                    local q=f.Data("Quests",category,id)
                    if not q then
                        for _,candidate in pairs(f.Data("Quests",category)or{})do
                            if type(candidate)=="table"and candidate.Name==id then q=candidate;break end
                        end
                    end
                    if not q then return f.QuestClaimed and f.QuestClaimed(category,id)and"Claimed"or"Not in current board"end
                    if q.Claimed then return "Claimed" end
                    if q.Completed then return "Completed · ready to claim" end
                    local parts={};for k,v in pairs(q.Progress or {}) do table.insert(parts,k..": "..tostring(v.Current).."/"..tostring(v.Max)) end
                    table.sort(parts);return table.concat(parts," · ")
                end
                local key=category.."."..id
                local row=ui.ToggleRow(index..". "..tostring(info.Name or id),progress,function() return cfg.SelectedQuests[key]==true end,function(v) cfg.SelectedQuests[key]=v or nil end,142)
                for _,spec in ipairs({{-1,"↑",-121},{1,"↓",-91}}) do
                    local b=node("TextButton",{Text=spec[2],BackgroundColor3=C.Head,TextColor3=C.Cyan,TextSize=13,BorderSizePixel=0,Size=UDim2.fromOffset(25,24),Position=UDim2.new(1,spec[3],0,4)},row)
                    wire(b.Activated,function()
                        local i=table.find(s.Order,id);local nextIndex=i and i+spec[1]
                        if i and nextIndex>=1 and nextIndex<=#s.Order then s.Order[i],s.Order[nextIndex]=s.Order[nextIndex],s.Order[i] end
                        ctx.save();ui.Go("LimitBreakerMissions",{category=category},true)
                    end)
                end
            end
        end
        ui.Row("Restore default order","Resets this category's priority order",function() s.Order={};ui.Go("LimitBreakerMissions",{category=category},true) end)
    end)

end

end
factories["ui/abas/farm/LimitBreakerRefill"] = function(requireModule)
return function(env)
    local ui,app,f,ctx=env.ui,env.app,env.f,env.ctx
    ui.Register("LimitBreakerRefill","Time Trial ticket refill","FarmQuests",function()
        local s=app.LimitBreaker.Settings
        local refill=app.TicketRefill
        ui.Card("LOW TICKETS",function()
            ui.Pick("When reset tickets run low",function()return{{id="Wait",label="Keep farming quests; wait for tickets"},{id="TimeTrial",label="Refill in Time Trial"},{id="Pause",label="Pause Limit Breaker"}}end,
                function()return s.LowTickets end,function(value)s.LowTickets=value end)
            ui.Number("Low-ticket threshold",s,"RefillBelow",0,100000)
            ui.Label("A ready reset that costs more than the available tickets also triggers refill. The default low threshold is 60.")
            ui.Label(function()return "Ticket storage: "..f.Item("Ticket").." / "..tostring(refill and refill.Target()or"unavailable")end)
        end)
        ui.Card("TIME TRIAL",function()
            ui.Pick("Difficulty",function()return app.Dungeon.Difficulties("trial")end,function()return s.RefillDifficulty end,function(value)s.RefillDifficulty=value end)
            ui.Label(function()
                if not refill then return"Trial schedule unavailable"end
                local open,left,why=refill.Schedule()
                return why or(open and("Open · closes in "..math.ceil(left).."s")or("Closed · opens in "..math.ceil(left).."s"))
            end)
            ui.Label("Repeat while the Trial window is open. Return to Limit Breaker when storage is full or the window closes; never wait inside for reopening.")
            ui.Link("Cards and penalties","Shared Time Trial card preferences used by the dungeon controller","Cartas",{kind="Buffs"})
            ui.Pick("Trial damage team",ctx.teamOptions,function()return s.RefillTeam end,function(value)s.RefillTeam=value end)
            ui.Pick("Quest farming team on return",ctx.teamOptions,function()return s.ReturnTeam end,function(value)s.ReturnTeam=value end)
            ui.Label(function()return refill and refill.Status or"Refill controller unavailable"end)
        end)
    end)
end

end
factories["ui/abas/farm/Pets"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("Pets","Pets & teams","Farm",function() ui.Legacy("pets") end)

end

end
factories["ui/abas/farm/Priorities"] = function(requireModule)
return function(env)
    local ui,f=env.ui,env.f
    ui.Register("Priorities","Priorities",nil,function(params)
        ui.Section("Activity coordinator")
        ui.Label("Higher entries run first. A waiting job gains priority after the maximum wait. Pending entry requests hold farming until acknowledged or stopped.")
        ui.Number("Maximum wait before promotion",f.Policy.Settings,"MaxWait",2,60)
        ui.Section("Activity order")
        local definitions=env.app.Dungeon and env.app.Dungeon.ActivityDefinitions()or{}
        ui.PriorityList(params,definitions,f.Policy.Settings,"ActivityOrder")
        ui.Section("Fallback family order")
        ui.PriorityList(params,{run={Name="Run decisions"},mode={Name="Mode entry"},progress={Name="Stats and rebirth"},claim={Name="Reward claims"},farm={Name="Farming"},utility={Name="Other jobs"}},f.Policy.Settings,"Order")
        ui.Label(function()return "Activity owner: "..tostring(f.Policy.Owner("activity")or"none").." · rewards owner: "..tostring(f.Policy.Owner("rewards")or"none")end)
        ui.Section("Detailed rules")
        ui.Link("Limit Breaker","One place for quests, resets, refill and fixed island","FarmQuests")
        ui.Link("Stat distribution priorities","Ordered attribute targets and rebirth rules","FarmAttributes")
        ui.Link("Combat target priority","Highest HP, radius, map and bosses","Combat")
        ui.Link("Trial card priorities","Buffs, penalties and fallback","Cartas",{kind="Buffs"})
        ui.Link("Gauntlet priorities","Cards and pacts","GauntletCards",{kind="Cards"})
    end)
end

end
factories["ui/abas/farm/StatTarget"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("StatTarget","Attribute target","FarmAttributes",function(p)
        local info,s,j=f.Stat(p.id);ui.Section(info.Name);ui.Label(info.Desc or p.id)
        ui.Label(function() return "Current "..tostring(f.Data("PlayerStats",p.id) or 0).." · Free points "..tostring(f.Data("SkillPoints") or 0) end)
        ui.Number("Target allocation",s,"Cap",1,100000);ui.Number("Session request limit",s,"Limit",1,1000);ui.Job("Auto allocate points","stat/"..p.id)
    end)

end

end
factories["ui/abas/misc/Interface"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("Interface","Interface","Misc",function()
        ui.Section("Window size & layout")
        ui.Pick("Window layout",function()return{{id="Horizontal",label="Horizontal · 1060 × 720"},{id="Compact",label="Horizontal compact · 720 × 460"}}end,function()return f.Interface.Layout end,function(value)
            f.Interface.Layout=value;f.Interface.WindowWidth=value=="Compact"and 720 or 1060;f.Interface.WindowHeight=value=="Compact"and 460 or 720
        end)
        ui.Number("Window width",f.Interface,"WindowWidth",440,1400)
        ui.Number("Window height",f.Interface,"WindowHeight",460,1100)
        ui.Row("Reset window layout","1060 × 720, centered, horizontal navigation",function()
            f.Interface.WindowWidth=1060;f.Interface.WindowHeight=720;f.Interface.Layout="Horizontal"
            root.Position=UDim2.fromScale(.5,.5);ui.Go("Interface",{},true)
        end)
        ui.Section("Display")
        local themes=ctx.requireModule("ui/Themes")
        ui.Pick("Theme",function()local options={};for _,name in ipairs(themes.Names)do table.insert(options,{id=name,label=name})end;return options end,function()return f.Interface.Theme end,function(value)ui.SetTheme(value)end)
        ui.ToggleRow("Show icons and item portraits","Game images with text-symbol fallbacks",function()return f.Interface.ShowIcons end,function(v)f.Interface.ShowIcons=v;ui.Go("Interface",{},true)end)
        ui.Number("Icon size",f.Interface,"IconSize",24,48)
        ui.ToggleRow("Compact rows","Reduce row spacing",function()return f.Interface.Compact end,function(v)f.Interface.Compact=v;ui.Go("Interface",{},true)end)
        ui.Link("Keyboard shortcuts","Visibility, farming, party, team and stop-all bindings","Keyboard")
        ui.ToggleRow("Show FPS","Live render-frame estimate",function()return f.Interface.ShowFPS end,function(v)f.Interface.ShowFPS=v end)
        ui.ToggleRow("Mask local display name","Random client-side alias in names and game labels",function()return f.Interface.MaskName end,f.SetMaskName)
        ui.ToggleRow("Extended camera zoom","Normal camera controls with zoom up to 2000 studs",function()return f.Interface.ExtendedZoom end,f.SetZoom)
        ui.Row("Minimize hub",function()local key=f.Keybinds.Settings.HideKey;return key=="None"and"Visibility shortcut is unassigned"or(key.." also toggles visibility")end,ui.Toggle)
        ui.Row("Center window","Reset its position",function() root.Position=UDim2.fromScale(.5,.5) end)
        ui.Native("Game settings","Native graphics and game preferences","settings")
    end)

end

end
factories["ui/abas/misc/Keyboard"] = function(requireModule)
return function(env)
    local ui,f=env.ui,env.f
    ui.Register("Keyboard","Keyboard shortcuts","Misc",function()
        local keys=f.Keybinds
        ui.Label("Shortcuts are ignored while typing or when the game handles the input. Each assigned key belongs to one action; choose Unassigned to disable it.")
        for _,field in ipairs(keys.Schema.Fields)do
            ui.Pick(keys.Schema.Names[field],function()return keys.Options(field)end,function()return keys.Settings[field]end,function(value)keys.Set(field,value)end)
        end
        ui.Row("Reset keyboard shortcuts","Farm F1 · Stop all F2 · Party F3/F4 · Team F5 · Visibility RightControl",keys.Reset)
        ui.Label("Stop all pauses current automation and disables automatic resume. It leaves the hub visible for inspection.")
    end)
end

end
factories["ui/abas/misc/Misc"] = function(requireModule)
return function(env)
    local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
    ui.Register("NativeAFK","Native AFK options","Misc",function()
        ui.Section("Native automation controls")
        ui.Label("Auto Dungeon uses the shared castle-floor switch for Infernal and Heavenly Castle. Prior native settings return when it stops.")
        ui.Label("Time Trial refill uses its own schedule and card order so it leaves at full storage or closing time. Native Restart Time Trial waits inside for reopening.")
        for _,option in ipairs(app.NativeAFK and app.NativeAFK.Options()or{})do
            ui.Label(option.Title.." · "..option.Id.." · "..tostring(option.Value).." — "..option.Desc)
        end
        ui.Native("Open native settings","Review native AFK preferences","settings")
    end)
    ui.Register("Misc","Misc",nil,function()
        ui.Columns(function()
            ui.Card("🖥 INTERFACE",function()
                ui.ToggleRow("Show FPS","Live client render-frame estimate",function()return f.Interface.ShowFPS end,function(value)f.Interface.ShowFPS=value end)
                ui.ToggleRow("Horizontal compact","Wide, short window · 720 × 460",function()return f.Interface.Layout=="Compact"end,function(value)
                    f.Interface.Layout=value and"Compact"or"Horizontal";f.Interface.WindowWidth=value and 720 or 1060;f.Interface.WindowHeight=value and 460 or 720
                end)
                ui.Row("Hide entire hub","Use the visibility shortcut or SPIDY button to restore",ui.Toggle)
                ui.Disabled("Language","English is available in this build")
                ui.Link("Keyboard shortcuts","Visibility, farming, party, team and stop-all keys","Keyboard")
                ui.Link("Layout, icon size and themes","Horizontal layout, compact rows and appearance","Interface")
                ui.Link("Share hub settings","Local JSON import and export","ShareSettings")
            end)
            ui.Card("♻ RESTORE",function()
                ui.Row("Restore default size","1060 × 720, centered",function()
                    f.Interface.Layout="Horizontal";f.Interface.WindowWidth=1060;f.Interface.WindowHeight=720
                    if app.UI then app.UI.Frame.Position=UDim2.fromScale(.5,.5)end
                end)
                ui.Row("Unload hub","Disconnect workers and restore owned visual settings",app.Destroy)
            end)
        end,function()
            ui.Card("🔌 SESSION",function()
                ui.Link("Native AFK options","Castle floors, keys, replay costs and native Trial choices","NativeAFK")
                ui.Link("Auto Execute / teleport continuation","Queue status, resume opt-in and snapshot limits","Session")
                if app.Session and app.Session.ReconnectAvailable then
                    ui.ToggleRow("Auto Reconnect",function()return app.Session.ReconnectStatus end,function()return cfg.AutoReconnect end,app.Session.SetReconnect)
                else ui.Disabled("Auto Reconnect","Unavailable in the current client context")end
                if app.Session then ui.ToggleRow("Anti-AFK",function()return app.Session.IdleStatus end,function()return cfg.AntiAFK end,app.Session.SetAntiAFK)end
                ui.Row("Panic Button","Stop all automation and disable automatic resume",ui.StopAll)
                if app.Actions and app.Actions.Diagnostics then
                    ui.Row("Print performance diagnostics","Request counts and callback timings in the console",function()app.Actions.Diagnostics();return env.skipSave end)
                end
                ui.ToggleRow("Mask Name","Random client-side alias in names and game labels",function()return f.Interface.MaskName end,f.SetMaskName)
                ui.ToggleRow("Extended camera zoom","Extended zoom with normal camera controls and gestures",function()return f.Interface.ExtendedZoom end,f.SetZoom)
                ui.ToggleRow("Hide loading screens","Hide native mode and teleport overlays locally",function()return f.Interface.HideLoading end,f.SetHideLoading)
            end)
        end)
    end)
end

end
factories["ui/abas/misc/Session"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("Session","Session","Misc",function()
        if app.Continuation then
            local continuation=app.Continuation;local settings=continuation.Settings
            ui.ToggleRow("Resume automation after teleport","Requires Auto execute; restores active jobs once and preserves their request budgets",function()return settings.ResumeAfterTeleport end,function(v)settings.ResumeAfterTeleport=v end)
            ui.Number("Snapshot maximum age",settings,"MaxAge",30,900)
            ui.Row("Discard saved continuation","Clear the destination snapshot and disable resume",continuation.Cancel)
            ui.Label(function()return continuation.Status end)
        end
        ui.Legacy("misc")
    end)

end

end
factories["ui/abas/misc/ShareSettings"] = function(requireModule)
return function(env)
local ui,f,app,cfg=env.ui,env.f,env.app,env.cfg
local node,wire,C,root=env.node,env.wire,env.C,env.root
local entries,catalog,alternateTab=env.entries,env.catalog,env.alternateTab
local ctx,preferences,skipSave=env.ctx,env.preferences,env.skipSave
    ui.Register("ShareSettings","Share settings","Misc",function()
        ui.Label("Local JSON settings only. Import changes preferences; it does not enable spending jobs.")
        local row=ui.Row("Settings JSON","Paste or copy settings below");row.Size=UDim2.new(1,-7,0,180)
        local box=node("TextBox",{Text="",MultiLine=true,ClearTextOnFocus=false,TextWrapped=true,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top,
            TextColor3=C.Text,BackgroundColor3=C.Head,TextSize=11,Position=UDim2.fromOffset(10,62),Size=UDim2.new(1,-20,1,-72)},row)
        ui.Row("Export preferences","Copies current settings into this field",function() box.Text=ctx.http:JSONEncode(cfg);return skipSave end)
        ui.Row("Import preferences","Validates everything before applying; automation remains paused",function()
            local data=ctx.http:JSONDecode(box.Text)
            local staged=preferences.Stage(cfg,data)
            if staged.Features["session/continuation"]then
                local continuation=staged.Features["session/continuation"]
                continuation.CastleResets={};continuation.EntryJobs={};continuation.Pending=false;continuation.ResumeAfterTeleport=false;continuation.Farm=false;continuation.Jobs={};continuation.Used={};continuation.Legacy={};continuation.ResetSpent=0;continuation.EntryMode=""
            end
            if staged.Features["grind/controller"]then local controller=staged.Features["grind/controller"];controller.ActiveMode="";controller.ManagedFarm=false;controller.ManagedClaims=false end
            for _,key in ipairs({"AutoClaim","AutoParty","AutoEquip","ResetDaily","ResetWeekly","AutoReconnect","AntiAFK","AutoExecute"}) do staged[key]=false end
            ui.StopAll()
            preferences.Apply(cfg,staged)
            if ctx.save()==false then ctx.status("Preferences applied for this session; saving failed or is unavailable")
            else ctx.status("Preferences imported; all automation paused") end
            return skipSave
        end)
    end)

end

end
local createLoader = factories["core/Loader"]()
local import = createLoader(function(id) return factories[id] end)
return import("main/init")(import)
