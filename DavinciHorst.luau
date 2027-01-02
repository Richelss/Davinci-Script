--!strict
-- Davinci.dev • Lightweight Horst Rejoin Telemetry Bridge
-- Configured exclusively via getgenv().DavinciHorst (zero _G/shared/PlayerGui/console footprint)

local print = function(...) end
local warn = function(...) end

do
    if not game:IsLoaded() then
        pcall(function() game.Loaded:Wait() end)
    end

    local Players = game:GetService("Players")
    local HttpService = game:GetService("HttpService")
    local LocalPlayer = Players.LocalPlayer or Players.PlayerAdded:Wait()

    local ge: { [string]: any } = {}
    if type(getgenv) == "function" then
        local okG, envTbl = pcall(getgenv)
        if okG and type(envTbl) == "table" then
            ge = envTbl
        end
    end

    -- Single-instance generation token (re-running cleanly replaces previous loop)
    local myGen = (tonumber(rawget(ge, "__dvn_horst_bridge_gen")) or 0) + 1
    pcall(rawset, ge, "__dvn_horst_bridge_gen", myGen)

    local function readCfg(): { [string]: any }
        local c = rawget(ge, "DavinciHorst")
        return (type(c) == "table") and c or {}
    end

    local function resolveHorstFn(name: string): any
        local fn = (type(_G) == "table") and rawget(_G, name) or nil
        if type(fn) == "function" then return fn end
        local gfn = rawget(ge, name)
        if type(gfn) == "function" then return gfn end
        return nil
    end

    local function cleanHorstText(s: string): string
        -- Horst Documentation rule: strictly forbid '|' and ';' characters
        return tostring(s or ""):gsub("[|;\r\n]+", ",")
    end

    local function formatCash(n: number): string
        local v = math.max(0, math.floor(tonumber(n) or 0))
        if v >= 1000000 then
            return string.format("฿%.2fM", v / 1000000)
        elseif v >= 1000 then
            return string.format("฿%.1fK", v / 1000)
        end
        return "฿" .. tostring(v)
    end

    local function parseRodLevel(): number
        local best = tonumber(LocalPlayer:GetAttribute("RodLevel")) or 1
        local containers = {}
        if LocalPlayer.Character then table.insert(containers, LocalPlayer.Character) end
        local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
        if bp then table.insert(containers, bp) end
        for _, c in ipairs(containers) do
            for _, it in ipairs(c:GetChildren()) do
                if it:IsA("Tool") then
                    local lv = tonumber(it:GetAttribute("RodLevel"))
                    if lv and lv > best then
                        best = lv
                    end
                end
            end
        end
        return best
    end

    local function parseMaxBoatLevel(): number
        local bLv = tonumber(LocalPlayer:GetAttribute("BoatLevel")) or 1
        local owned = tostring(LocalPlayer:GetAttribute("BoatsOwned") or "")
        for numStr in string.gmatch(owned, "(%d+)") do
            local n = tonumber(numStr) or 0
            if n > bLv and n <= 5 then
                bLv = n
            end
        end
        return bLv
    end

    local startTime = os.clock()
    local startMoney = math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("Money") or LocalPlayer:GetAttribute("Cash")) or 0))
    local doneSent = false

    task.spawn(function()
        task.wait(2.5)
        while rawget(ge, "__dvn_horst_bridge_gen") == myGen and LocalPlayer and LocalPlayer.Parent do
            local cfg = readCfg()
            local interval = math.clamp(tonumber(cfg.Interval) or 12, 5, 60)

            -- If main Davinci script pushed recently, yield cleanly to avoid duplicate updates
            local mainTs = tonumber(rawget(ge, "__dvn_horst_main_ts")) or 0
            local mainFresh = mainTs > 0 and (os.clock() - mainTs) < math.max(18, interval * 1.8)

            if cfg.Enabled ~= false and not mainFresh then
                local setDesc = resolveHorstFn("Horst_SetDescription")
                if type(setDesc) == "function" then
                    local isKontai = (game.PlaceId == 129481103505596)
                    local cash = math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute(isKontai and "Money" or "Cash")) or 0))
                    local elapsedH = math.max(1 / 60, (os.clock() - startTime) / 3600)
                    local gained = math.max(0, cash - startMoney)
                    local rate = (os.clock() - startTime >= 90) and math.floor(gained / elapsedH) or 0
                    local rateTxt = (rate > 0) and string.format(" (+%s/h)", formatCash(rate)) or ""

                    local desc: string
                    local payload: { [string]: any }
                    local rodLv = parseRodLevel()
                    local boatLv = parseMaxBoatLevel()
                    local raftLv = tonumber(LocalPlayer:GetAttribute("RaftLevel")) or 1
                    local rebirths = math.max(0, math.floor(tonumber(LocalPlayer:GetAttribute("Rebirths")) or 0))

                    if isKontai then
                        local zoneStr = tostring(LocalPlayer:GetAttribute("SeaZone") or "-")
                        payload = {
                            Cash = cash,
                            CashPerHour = rate,
                            Rod = rodLv,
                            Boat = boatLv,
                            Raft = raftLv,
                            Rebirth = rebirths,
                            Zone = zoneStr,
                        }
                        desc = cleanHorstText(string.format(
                            "💰 %s%s, 🎣 Rod %d, ⛵ Boat %d, 🏝️ Raft %d, 👑 RB %d, 📍 %s",
                            formatCash(cash), rateTxt, rodLv, boatLv, raftLv, rebirths, zoneStr
                        ))
                    else
                        payload = {
                            Cash = cash,
                            CashPerHour = rate,
                            PlaceId = game.PlaceId,
                        }
                        desc = cleanHorstText(string.format("💰 %s%s", formatCash(cash), rateTxt))
                    end

                    if cfg.SendSheetJson ~= false then
                        local okJ, jsonStr = pcall(HttpService.JSONEncode, HttpService, payload)
                        pcall(setDesc, desc, (okJ and type(jsonStr) == "string") and jsonStr or "{}")
                    else
                        pcall(setDesc, desc)
                    end

                    if not doneSent then
                        local targetCash = math.max(0, math.floor(tonumber(cfg.DoneCash) or 0))
                        local targetRb = math.max(0, math.floor(tonumber(cfg.DoneRebirth) or 0))
                        local targetBoat = math.max(0, math.floor(tonumber(cfg.DoneBoat) or 0))
                        local targetRod = math.max(0, math.floor(tonumber(cfg.DoneRod) or 0))
                        local hit = ((targetCash > 0) and cash >= targetCash)
                            or (isKontai and (targetRb > 0) and rebirths >= targetRb)
                            or (isKontai and (targetBoat > 0) and boatLv >= targetBoat)
                            or (isKontai and (targetRod > 0) and rodLv >= targetRod)
                        if hit then
                            local doneFn = resolveHorstFn("Horst_AccountChangeDone")
                            if type(doneFn) == "function" then
                                local okD, resD = pcall(doneFn)
                                if okD and resD ~= false then
                                    doneSent = true
                                end
                            end
                        end
                    end
                end
            end

            task.wait(interval)
        end
    end)
end
