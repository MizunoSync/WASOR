local VH = _G.WASOR
local State = VH.State
local Lists = {}

function Lists.query(text)
    return (text or ""):lower():match("^%s*(.-)%s*$")
end

function Lists.matches(entry, name, query, tr)
    if query == "" then return true end
    entry.original = entry.original or name:lower()
    if entry.original:find(query, 1, true) then return true end
    local language = State.S.UILanguage or State.S.TutorialLanguage or "EN"
    if entry.language ~= language then
        entry.localized = tr(name):lower()
        entry.language = language
    end
    return entry.localized:find(query, 1, true) ~= nil
end

function Lists.filterWindow(window, query, UI, tr)
    local visible, changed = 0, false
    local hideDisabled = State.S.DisabledModuleStyle == "Invisible" and State.S.ModuleDisableMode ~= true

    for name, entry in pairs(window.ModuleRows) do
        local row = entry.row
        if row.Parent ~= window.List then
            window.ModuleRows[name] = nil
        else
            local show = not (hideDisabled and UI.isModuleDisabled(name)) and Lists.matches(entry, name, query, tr)
            if row.Visible ~= show then
                row.Visible = show
                changed = true
            end
            if show then visible += 1 end
        end
    end
    return visible, changed
end

function Lists.newRowPool(create)
    local rows = {}
    local used = 0
    local function acquire()
        used += 1
        local row = rows[used]
        if not row then
            row = create(used)
            rows[used] = row
        end
        if not row.root.Visible then row.root.Visible = true end
        return row
    end
    local function finish()
        local limit = math.max(16, used + 8)
        for i = #rows, used + 1, -1 do
            local row = rows[i]
            row.target = nil
            if i > limit then
                rows[i] = nil
                row.root:Destroy()
            else
                if row.root.Visible then row.root.Visible = false end
            end
        end
        local empty = used == 0
        used = 0
        return empty
    end
    return acquire, finish
end

function Lists.filterBinds(bindItems, bindsFilterMode, q, keys, tr)
    local shown = 0
    table.clear(keys)
    for _, item in ipairs(bindItems) do
        local key = item.Opt.GetKey()
        item.currentKey = key
        if key and key ~= Enum.KeyCode.Unknown then keys[key] = (keys[key] or 0) + 1 end
    end
    for _, item in ipairs(bindItems) do
        local key = item.currentKey
        local isBound = key ~= nil and key ~= false and key ~= Enum.KeyCode.Unknown
        local duplicate = isBound and keys[key] > 1 or false
        local matchesText = Lists.matches(item, item.Name, q, tr)
        if isBound and not matchesText then
            if item.captionKey ~= key then
                item.captionKey = key
                item.keyName = key.Name:lower()
                item.caption = key.Name:gsub("^Left", "L "):gsub("^Right", "R "):gsub("Control", "Ctrl"):lower()
            end
            matchesText = item.keyName:find(q,1,true) ~= nil or item.caption:find(q,1,true) ~= nil
        end
        if item.Opt.hasConflict ~= duplicate then
            item.Opt.hasConflict = duplicate
            if item.Opt.paint then item.Opt.paint() end
        end
        local matchesCat = (bindsFilterMode == "All")
            or (bindsFilterMode == "Bound" and isBound)
            or (bindsFilterMode == "Conflicts" and isBound and keys[key] > 1)
            or (bindsFilterMode == item.Group)
        if item.Opt and item.Opt.Row then
            local visible = matchesText and matchesCat
            if item.Opt.Row.Visible ~= visible then item.Opt.Row.Visible = visible end
            if visible then shown += 1 end
        end
    end
    return shown
end

VH.UILists = Lists
return Lists
