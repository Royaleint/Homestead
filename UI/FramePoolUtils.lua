--[[
    Homestead - FramePoolUtils
    Shared frame-pool primitives used by the map providers and
    HomesteadMinimapOverlay.

    Pure utility module — no events, no SavedVariables, no Initialize().
]]

local _, HA = ...

local FramePoolUtils = {}
HA.FramePoolUtils = FramePoolUtils

local pairs = pairs
local math_max = math.max

function FramePoolUtils.BoolToKey(value)
    return value and "1" or "0"
end

-- createFunc(arg) builds a frame on a pool miss; passing the one value it
-- needs as arg lets callers hand over a shared creator instead of a closure.
function FramePoolUtils.AcquirePooledFrame(poolByKey, poolKey, createFunc, arg)
    local bucket = poolByKey[poolKey]
    if bucket then
        local idx = #bucket
        if idx > 0 then
            local frame = bucket[idx]
            bucket[idx] = nil
            frame.__hsInPool = false
            frame.__hsPoolKey = poolKey
            return frame
        end
    end

    local frame = createFunc(arg)
    frame.__hsInPool = false
    frame.__hsPoolKey = poolKey
    return frame
end

function FramePoolUtils.ReleasePooledFrame(poolByKey, frame, cleanupFunc)
    if not frame or frame.__hsInPool then
        return
    end

    if cleanupFunc then
        cleanupFunc(frame)
    end

    local poolKey = frame.__hsPoolKey
    if not poolKey then
        return
    end

    local bucket = poolByKey[poolKey]
    if not bucket then
        bucket = {}
        poolByKey[poolKey] = bucket
    end

    frame.__hsInPool = true
    bucket[#bucket + 1] = frame
end

function FramePoolUtils.FlushPoolBuckets(poolByKey, cleanupFunc)
    for poolKey, bucket in pairs(poolByKey) do
        for i = #bucket, 1, -1 do
            local frame = bucket[i]
            if frame then
                if cleanupFunc then
                    cleanupFunc(frame)
                end
                frame.__hsInPool = false
                frame.__hsPoolKey = nil
            end
            bucket[i] = nil
        end
        poolByKey[poolKey] = nil
    end
end

-------------------------------------------------------------------------------
-- Canvas wrapper pools
-- Plain frames parented to a map canvas and placed with manual math, never
-- through Blizzard's managed pin lifecycle (its protected setters are the
-- taint path). Each instance owns its active and free tables: two canvases
-- that can show at once (world map, HybridMinimap) must never share frames.
-------------------------------------------------------------------------------

-- The wrapper's counter-scale: its content keeps real screen pixels whatever
-- the canvas scale.
function FramePoolUtils.ApplyWrapperScale(wrapper, canvas)
    local canvasEffectiveScale = canvas:GetEffectiveScale() or 1
    local uiEffectiveScale = UIParent:GetEffectiveScale() or 1
    if canvasEffectiveScale > 0 then
        wrapper:SetScale(uiEffectiveScale / canvasEffectiveScale)
    else
        wrapper:SetScale(1)
    end
end

-- The wrapper is as large as its content frame draws, so hover and click
-- follow the icon.
function FramePoolUtils.SizeWrapperToIcon(wrapper, frame)
    local iconW = frame and frame.GetWidth and frame:GetWidth() or 1
    local iconH = frame and frame.GetHeight and frame:GetHeight() or 1
    local iconScale = frame and frame.GetScale and frame:GetScale() or 1
    wrapper:SetSize(math_max(1, iconW * iconScale), math_max(1, iconH * iconScale))
end

-- opts.getCanvas() returns canvas, container (both needed to place).
-- opts.applyLayer(wrapper, canvas) sets the wrapper's strata and level.
-- opts.storeNormBeforeSizeCheck keeps a pin's normalized position even while
-- the canvas has no size yet, so a later restyle can place it.
-- Returns { active, Acquire, Position, ReleaseAll, Place }.
function FramePoolUtils.NewCanvasWrapperPool(opts)
    local getCanvas = opts.getCanvas
    local applyLayer = opts.applyLayer
    local storeBefore = opts.storeNormBeforeSizeCheck
    local active = {}
    local free = {}
    local pool = { active = active }

    function pool.Acquire()
        local canvas, container = getCanvas()
        if not canvas or not container then return nil end

        local wrapper = table.remove(free)
        if not wrapper then
            wrapper = CreateFrame("Frame", nil, canvas)
        end
        wrapper:SetParent(canvas)
        if wrapper.SetIgnoreParentScale then
            wrapper:SetIgnoreParentScale(false)
        end
        FramePoolUtils.ApplyWrapperScale(wrapper, canvas)
        applyLayer(wrapper, canvas)
        wrapper:Show()
        active[#active + 1] = wrapper
        return wrapper
    end

    -- Match Blizzard's map-pin placement model: full canvas coordinates,
    -- divided by the wrapper's counter-scale.
    function pool.Position(wrapper, normX, normY)
        if storeBefore then
            wrapper.__hsNormX = normX
            wrapper.__hsNormY = normY
        end
        local canvas = wrapper:GetParent()
        if not canvas then
            wrapper:Hide()
            return false
        end
        local width = canvas:GetWidth()
        local height = canvas:GetHeight()
        if not width or not height or width <= 0 or height <= 0 then
            wrapper:Hide()
            return false
        end
        if not storeBefore then
            wrapper.__hsNormX = normX
            wrapper.__hsNormY = normY
        end
        local pinScale = wrapper:GetScale()
        if not pinScale or pinScale <= 0 then pinScale = 1 end
        wrapper:ClearAllPoints()
        wrapper:SetPoint("CENTER", canvas, "TOPLEFT",
            (width * normX) / pinScale,
            -(height * normY) / pinScale)
        wrapper:Show()
        return true
    end

    function pool.ReleaseAll()
        for i = #active, 1, -1 do
            local wrapper = active[i]
            if wrapper.icon then
                wrapper.icon:Hide()
                wrapper.icon:SetParent(UIParent)
                wrapper.icon:ClearAllPoints()
                wrapper.icon = nil
            end
            wrapper.__hsNormX = nil
            wrapper.__hsNormY = nil
            wrapper:Hide()
            wrapper:ClearAllPoints()
            wrapper:SetParent(UIParent)
            free[#free + 1] = wrapper
            active[i] = nil
        end
    end

    -- The wrapper is anchored to the canvas at (x, y); the content frame is
    -- reparented onto it, offset by a screen-pixel nudge, so its hit-rect
    -- stays glued to the visible icon.
    function pool.Place(frame, x, y, iconOffsetX, iconOffsetY)
        local wrapper = pool.Acquire()
        if not wrapper then return nil end

        FramePoolUtils.SizeWrapperToIcon(wrapper, frame)

        wrapper.icon = frame
        frame:SetParent(wrapper)
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", wrapper, "CENTER", iconOffsetX or 0, iconOffsetY or 0)
        if frame.SetFrameStrata then frame:SetFrameStrata(wrapper:GetFrameStrata()) end
        if frame.SetFrameLevel then frame:SetFrameLevel(wrapper:GetFrameLevel() + 1) end
        frame:Show()

        pool.Position(wrapper, x, y)
        return wrapper
    end

    return pool
end
