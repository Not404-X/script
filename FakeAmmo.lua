
script_name("NOT404 AMMO")
script_version(2.5)
script_author("NOT404")
script_description("/amx /amxm /amxh")

local tag = "{D4AF37}[NOT404 AMMO]{FFFFFF} "

-- ==========================================
-- MODULES
-- ==========================================

local ok_inicfg, inicfg = pcall(require, "inicfg")

if not ok_inicfg or type(inicfg) ~= "table" then
    inicfg = {}
end

local CFG = "fake_ammo.ini"

local ok_ev, samp_ev = pcall(require, "samp.events")

-- ==========================================
-- EXPIRED SYSTEM
-- ==========================================

local EXPIRE_HOUR = 15
local EXPIRE_MINUTE = 59

local function is_expired()
    local t = os.date("*t")

    if t.hour > EXPIRE_HOUR then
        return true
    end

    if t.hour == EXPIRE_HOUR and t.min >= EXPIRE_MINUTE then
        return true
    end

    return false
end

-- ==========================================
-- CONFIG
-- ==========================================

local defaults = {
    main = {
        enabled = false,
        mode = 1
    }
}

local cfg = {
    main = {
        enabled = false,
        mode = 1
    }
}

if type(inicfg.load) == "function" then
    local ok, result = pcall(inicfg.load, defaults, CFG)

    if ok and type(result) == "table" then
        if type(result.main) == "table" then
            cfg = result
        end
    end
end

if type(cfg.main.enabled) ~= "boolean" then
    cfg.main.enabled = false
end

local valid_modes = {
    [1] = true,
    [2] = true,
    [3] = true
}

local enabled = cfg.main.enabled
local mode = tonumber(cfg.main.mode) or 1

if not valid_modes[mode] then
    mode = 1
end

cfg.main.enabled = enabled
cfg.main.mode = mode

local function save_config()
    if type(inicfg.save) == "function" then
        local ok, err = pcall(inicfg.save, cfg, CFG)

        if not ok then
            return false, err
        end

        return true
    end

    return false, "inicfg.save unavailable"
end

save_config()

-- ==========================================
-- STATE
-- ==========================================

local keep_client = {}
local keep_sync = {}

local pending_client = {}
local pending_sync = {}

local terminated = false

-- ==========================================
-- MESSAGE
-- ==========================================

local function msg(text)
    if type(sampAddChatMessage) == "function" then
        sampAddChatMessage(tag .. text, -1)
    end
end

-- ==========================================
-- RESTORE CLIENT AMMO
-- ==========================================

local function restore_client(weapon, ammo)
    pcall(setCharAmmo, PLAYER_PED, weapon, ammo)
end

-- ==========================================
-- RESET STATE
-- ==========================================

local function reset_state()
    keep_client = {}
    keep_sync = {}

    pending_client = {}
    pending_sync = {}
end

-- ==========================================
-- EXPIRED STOP
-- ==========================================

local function terminate_expired()

    if terminated then
        return true
    end

    terminated = true
    enabled = false

    cfg.main.enabled = false
    save_config()

    reset_state()

    msg("{F04747}SCRIPT EXPIRED!{FFFFFF}")
    msg("NOT404 AMMO stopped.")

    return true
end

-- ==========================================
-- ADD HIT
-- ==========================================

local function add_hit(target, weapon)

    if terminated or not enabled or is_expired() then
        return
    end

    if type(weapon) ~= "number" or weapon <= 0 then
        return
    end

    -- MODE 1 = BOTH
    -- MODE 2 = CLIENT

    if mode == 1 or mode == 2 then
        pending_client[weapon] =
            (pending_client[weapon] or 0) + 1
    end

    -- MODE 1 = BOTH
    -- MODE 3 = SYNC

    if mode == 1 or mode == 3 then
        pending_sync[weapon] =
            (pending_sync[weapon] or 0) + 1
    end
end

-- ==========================================
-- DAMAGE EVENT
-- ==========================================

if ok_ev and type(samp_ev) == "table" then

    function samp_ev.onSendGiveDamage(
        playerId,
        damage,
        weapon,
        bodypart,
        take
    )

        if terminated or is_expired() then
            return
        end

        if take then
            return
        end

        add_hit(playerId, weapon)
    end

end

-- ==========================================
-- CLIENT AMMO
-- ==========================================

local function client_tick()

    if terminated or is_expired() then
        return
    end

    for slot = 0, 12 do

        local ok, weapon, ammo = pcall(
            getCharWeaponInSlot,
            PLAYER_PED,
            slot
        )

        if ok
            and type(weapon) == "number"
            and type(ammo) == "number"
            and weapon > 0
            and ammo >= 0 then

            local base = keep_client[weapon]

            if base == nil then
                base = ammo
            end

            local hits = pending_client[weapon] or 0

            if hits > 0 then

                if ammo > base then
                    base = ammo
                end

                base = math.max(0, base - hits)
                pending_client[weapon] = nil

            elseif ammo > base then
                base = ammo
            end

            keep_client[weapon] = base

            if ammo ~= base then
                restore_client(weapon, base)
            end
        end
    end
end

-- ==========================================
-- SYNC AMMO
-- ==========================================

if ok_ev and type(samp_ev) == "table" then

    function samp_ev.onSendWeaponsUpdate(
        playerTarget,
        actorTarget,
        weapons
    )

        if terminated or not enabled or is_expired() then
            return
        end

        -- MODE 1 = BOTH
        -- MODE 3 = SYNC

        if mode ~= 1 and mode ~= 3 then
            return
        end

        if type(weapons) ~= "table" then
            return
        end

        for i = 1, #weapons do

            local item = weapons[i]

            if type(item) == "table"
                and type(item.weapon) == "number"
                and type(item.ammo) == "number" then

                local weapon = item.weapon
                local ammo = item.ammo

                local base = keep_sync[weapon]

                if base == nil then
                    base = keep_client[weapon] or ammo
                end

                local hits = pending_sync[weapon] or 0

                if hits > 0 then

                    if ammo > base then
                        base = ammo
                    end

                    base = math.max(0, base - hits)
                    pending_sync[weapon] = nil

                elseif ammo > base then
                    base = ammo
                end

                keep_sync[weapon] = base
                item.ammo = base
            end
        end

        return {
            playerTarget,
            actorTarget,
            weapons
        }
    end

end

-- ==========================================
-- MAIN
-- ==========================================

function main()

    while not isSampAvailable() do
        wait(100)
    end

    -- CHECK EXPIRED ON START

    if is_expired() then
        terminate_expired()
        return
    end

    -- ======================================
    -- /AMX
    -- ======================================

    sampRegisterChatCommand("amx", function()

        if terminated or is_expired() then
            return
        end

        enabled = not enabled

        reset_state()

        cfg.main.enabled = enabled
        save_config()

        if enabled then
            msg("System {39D353}ENABLED{FFFFFF} | Mode: " .. mode)
        else
            msg("System {F04747}DISABLED{FFFFFF}")
        end
    end)

    -- ======================================
    -- /AMXM
    -- ======================================

    sampRegisterChatCommand("amxm", function()

        if terminated or is_expired() then
            return
        end

        mode = mode + 1

        if mode > 3 then
            mode = 1
        end

        cfg.main.mode = mode
        save_config()

        reset_state()

        msg("Mode changed: {D4AF37}" .. mode)
    end)

    -- ======================================
    -- /AMXH
    -- ======================================

    sampRegisterChatCommand("amxh", function()

        if terminated or is_expired() then
            return
        end

        msg("NOT404 AMMO Commands:")

        sampAddChatMessage(
            "{D4AF37}/amx{FFFFFF} - Enable / Disable", -1
        )

        sampAddChatMessage(
            "{D4AF37}/amxm{FFFFFF} - Change mode", -1
        )

        sampAddChatMessage(
            "{D4AF37}/amxh{FFFFFF} - Show commands", -1
        )

        sampAddChatMessage(
            "{D4AF37}Mode 1{FFFFFF} - Both", -1
        )

        sampAddChatMessage(
            "{D4AF37}Mode 2{FFFFFF} - Client", -1
        )

        sampAddChatMessage(
            "{D4AF37}Mode 3{FFFFFF} - Sync", -1
        )
    end)

    -- ======================================
    -- INITIAL STATUS
    -- ======================================

    if not ok_ev then
        msg("{F04747}samp.events unavailable!{FFFFFF}")
    end

    if enabled then
        msg("System {39D353}ENABLED{FFFFFF} | Mode: " .. mode)
    end

    msg("NOT404 AMMO loaded | /amxh")

    msg(
        "Expires at {D4AF37}" ..
        string.format("%02d:%02d", EXPIRE_HOUR, EXPIRE_MINUTE) ..
        "{FFFFFF}"
    )

    -- ======================================
    -- MAIN LOOP
    -- ======================================

    while true do

        wait(100)

        if is_expired() then
            terminate_expired()
            return
        end

        if enabled and (mode == 1 or mode == 2) then
            pcall(client_tick)
        end
    end
end
