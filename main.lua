-- Lịch & thời tiết: màn hình gồm thời tiết, lịch âm dương và sách đang đọc.
local Blitbuffer = require("ffi/blitbuffer")
local DataStorage = require("datastorage")
local Device = require("device")
local Dispatcher = require("dispatcher")
local FrameContainer = require("ui/widget/container/framecontainer")
local GestureRange = require("ui/gesturerange")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local ButtonDialog = require("ui/widget/buttondialog")
local InputContainer = require("ui/widget/container/inputcontainer")
local LuaSettings = require("luasettings")
local NetworkMgr = require("ui/network/manager")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local View = require("lw_view")
local Weather = require("lw_weather")

local Screen = Device.screen
local settings = LuaSettings:open(DataStorage:getSettingsDir() .. "/lunarweather.lua")

-- Màn xem trong KOReader: chạm bất kỳ đâu để đóng.
local FullScreen = InputContainer:extend{
    covers_fullscreen = true,
    content = nil,
}

function FullScreen:init()
    self.dimen = Screen:getSize()
    if Device:isTouchDevice() then
        self.ges_events.TapClose = { GestureRange:new{ ges = "tap", range = self.dimen } }
    end
    if Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
    end
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0,
        self.content,
    }
end

function FullScreen:onTapClose()
    UIManager:close(self)
    return true
end
FullScreen.onClose = FullScreen.onTapClose

function FullScreen:onShow()
    UIManager:setDirty(self, "full")
end

function FullScreen:onCloseWidget()
    UIManager:setDirty(nil, "full")
end

-- Chen vào màn hình ngủ của KOReader khi người dùng bật tuỳ chọn.
local function patchScreensaver()
    local Screensaver = require("ui/screensaver")
    if Screensaver.lunarweather_patched then return end
    Screensaver.lunarweather_patched = true
    local original = Screensaver.show
    Screensaver.show = function(self, ...)
        if not settings:isTrue("sleep_screen") or not self.ui then
            return original(self, ...)
        end
        local ok, err = pcall(function()
            local ScreenSaverWidget = require("ui/widget/screensaverwidget")
            local content = View.build(self.ui, settings)
            if self.screensaver_widget then
                UIManager:close(self.screensaver_widget)
            end
            Device.screen_saver_mode = true
            self.screensaver_widget = ScreenSaverWidget:new{
                widget = content,
                background = Blitbuffer.COLOR_WHITE,
                covers_fullscreen = true,
            }
            self.screensaver_widget.modal = true
            self.screensaver_widget.dithered = true
            UIManager:show(self.screensaver_widget, "full")
        end)
        if not ok then
            logger.warn("lunarweather: không vẽ được màn hình ngủ", err)
            return original(self, ...)
        end
    end
end

-- Boox và nhiều máy Android tự vẽ màn hình ngủ, nên xuất ra một ảnh để chọn làm ảnh ngủ trong cài đặt máy.
local IMAGE_DIR = "/storage/emulated/0/Pictures/CalendarWeather"
local IMAGE_PATH = IMAGE_DIR .. "/calendar-weather.png"

-- File do KOReader ghi không tự vào thư viện ảnh: báo Android quét thì màn chọn ảnh ngủ mới thấy.
local function scanImage()
    local ok, err = pcall(function()
        local android = require("android")
        android.jni:context(android.app.activity.vm, function(jni)
            local env = jni.env
            local String = env[0].FindClass(env, "java/lang/String")
            local path = env[0].NewStringUTF(env, IMAGE_PATH)
            local paths = env[0].NewObjectArray(env, 1, String, path)
            local Scanner = env[0].FindClass(env, "android/media/MediaScannerConnection")
            local scanFile = env[0].GetStaticMethodID(env, Scanner, "scanFile",
                "(Landroid/content/Context;[Ljava/lang/String;[Ljava/lang/String;"
                .. "Landroid/media/MediaScannerConnection$OnScanCompletedListener;)V")
            env[0].CallStaticVoidMethod(env, Scanner, scanFile, android.app.activity.clazz, paths, nil, nil)
            if env[0].ExceptionCheck(env) ~= 0 then env[0].ExceptionClear(env) end
            env[0].DeleteLocalRef(env, Scanner)
            env[0].DeleteLocalRef(env, paths)
            env[0].DeleteLocalRef(env, path)
            env[0].DeleteLocalRef(env, String)
        end)
    end)
    if not ok then logger.warn("lunarweather: không báo được thư viện ảnh", err) end
end

local function exportImage(ui)
    local ok, err = pcall(function()
        lfs.mkdir(IMAGE_DIR)
        local bb = Blitbuffer.new(Screen:getWidth(), Screen:getHeight(), Screen.bb:getType())
        bb:fill(Blitbuffer.COLOR_WHITE)
        local content = View.build(ui, settings)
        content:paintTo(bb, 0, 0)
        content:free()
        bb:writeToFile(IMAGE_PATH, "png")
        bb:free()
        assert(lfs.attributes(IMAGE_PATH, "mode") == "file", "image not written")
    end)
    if ok then
        scanImage()
    else
        logger.warn("lunarweather: không xuất được ảnh", err)
    end
    return ok
end

local LunarWeather = WidgetContainer:extend{
    name = "lunarweather",
    is_doc_only = false,
}

function LunarWeather:init()
    Dispatcher:registerAction("lunarweather_show", {
        category = "none", event = "ShowLunarWeather", title = "Calendar & Weather", general = true,
    })
    self.ui.menu:registerToMainMenu(self)
    patchScreensaver()
end

function LunarWeather:refreshImage()
    if Device:isAndroid() and settings:isTrue("export_image") then
        return exportImage(self.ui)
    end
end

-- Máy sắp ngủ hoặc KOReader xuống nền: vẽ lại ảnh cho đúng ngày và tiến độ đọc.
function LunarWeather:onSuspend()
    self:refreshImage()
end

-- Đánh thức máy hoặc vừa có mạng: nếu đang dùng ảnh/màn hình ngủ mà thời tiết đã cũ thì tải lại.
-- Không tự bật Wi-Fi.
function LunarWeather:autoUpdate()
    if not (settings:isTrue("export_image") or settings:isTrue("sleep_screen")) then return end
    -- Chờ vài giây cho Wi-Fi nối lại sau khi thức dậy.
    UIManager:scheduleIn(5, function()
        if Weather.isStale(settings) and NetworkMgr:isConnected() and Weather.fetch(settings) then
            self:refreshImage()
        end
    end)
end

function LunarWeather:onResume()
    self:autoUpdate()
end

function LunarWeather:onNetworkConnected()
    self:autoUpdate()
end

function LunarWeather:show()
    local screen = FullScreen:new{ content = View.build(self.ui, settings) }
    UIManager:show(screen)
    -- Có mạng sẵn mà dữ liệu cũ thì tải rồi vẽ lại; không tự bật Wi-Fi.
    if Weather.isStale(settings) and NetworkMgr:isConnected() then
        UIManager:scheduleIn(0.5, function()
            if UIManager:isWidgetShown(screen) and Weather.fetch(settings) then
                UIManager:close(screen)
                UIManager:show(FullScreen:new{ content = View.build(self.ui, settings) })
                self:refreshImage()
            end
        end)
    end
end

function LunarWeather:onShowLunarWeather()
    self:show()
    return true
end

function LunarWeather:updateWeather()
    NetworkMgr:runWhenOnline(function()
        local ok = Weather.fetch(settings)
        if ok then self:refreshImage() end
        UIManager:show(InfoMessage:new{
            text = ok and "Weather updated" or "Could not get the weather",
            timeout = 2,
        })
    end)
end

function LunarWeather:setCity(index, custom)
    if custom then
        settings:saveSetting("custom_city", custom)
    else
        settings:delSetting("custom_city")
        settings:saveSetting("city", index)
    end
    settings:flush()
    self:updateWeather()
end

function LunarWeather:searchCity()
    local dialog
    dialog = InputDialog:new{
        title = "City name",
        input_hint = "e.g. Tokyo",
        buttons = {{
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            {
                text = "Search",
                is_enter_default = true,
                callback = function()
                    local query = dialog:getInputText():gsub("^%s+", ""):gsub("%s+$", "")
                    if query == "" then return end
                    UIManager:close(dialog)
                    NetworkMgr:runWhenOnline(function() self:chooseCity(query) end)
                end,
            },
        }},
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function LunarWeather:chooseCity(query)
    local found = Weather.search(query)
    if not found or #found == 0 then
        UIManager:show(InfoMessage:new{ text = found and "No city found" or "Could not search for the city" })
        return
    end
    local dialog
    local buttons = {}
    for _, city in ipairs(found) do
        table.insert(buttons, {{
            text = city.label,
            callback = function()
                UIManager:close(dialog)
                self:setCity(nil, { name = city.name, lat = city.lat, lon = city.lon })
            end,
        }})
    end
    dialog = ButtonDialog:new{ title = "Choose a city", buttons = buttons }
    UIManager:show(dialog)
end

function LunarWeather:cityMenu()
    local items = {
        { text = "Search for a city…", keep_menu_open = true, callback = function() self:searchCity() end },
    }
    local custom = settings:readSetting("custom_city")
    if custom then
        table.insert(items, {
            text = custom.name,
            radio = true,
            checked_func = function() return settings:readSetting("custom_city") ~= nil end,
            callback = function() end,
        })
    end
    for i, city in ipairs(Weather.CITIES) do
        table.insert(items, {
            text = city[1],
            radio = true,
            checked_func = function()
                return not settings:readSetting("custom_city") and Weather.city(settings) == i
            end,
            callback = function() self:setCity(i) end,
        })
    end
    return items
end

function LunarWeather:addToMainMenu(menu_items)
    local item = {
        text = "Calendar & Weather",
        sorting_hint = "tools",
        sub_item_table = {
            { text = "Open", callback = function() self:show() end },
            { text = "Update weather", callback = function() self:updateWeather() end },
            {
                text_func = function() return "City: " .. Weather.location(settings).name end,
                sub_item_table_func = function() return self:cityMenu() end,
            },
        },
    }
    -- Trên Android hệ thống tự vẽ màn hình ngủ nên dùng cách xuất ảnh; máy khác chen thẳng vào KOReader.
    if Device:isAndroid() then
        table.insert(item.sub_item_table, {
            text = "Save sleep screen image",
            checked_func = function() return settings:isTrue("export_image") end,
            callback = function()
                local on = not settings:isTrue("export_image")
                settings:saveSetting("export_image", on)
                settings:flush()
                if not on then return end
                UIManager:show(InfoMessage:new{
                    text = exportImage(self.ui)
                        and ("Image saved to Pictures/CalendarWeather.\n\nChoose it once as the screensaver in your device settings. "
                            .. "It is redrawn when KOReader goes to sleep.")
                        or "Could not save the image",
                })
            end,
        })
    else
        table.insert(item.sub_item_table, {
            text = "Use as sleep screen",
            checked_func = function() return settings:isTrue("sleep_screen") end,
            callback = function()
                settings:saveSetting("sleep_screen", not settings:isTrue("sleep_screen"))
                settings:flush()
            end,
        })
    end
    menu_items.lunarweather = item
end

return LunarWeather
