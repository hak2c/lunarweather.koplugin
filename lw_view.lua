-- Dựng màn hình: thời tiết ở trên, lịch tháng ở giữa, sách đang đọc kèm bìa ở dưới.
local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local DataStorage = require("datastorage")
local Device = require("device")
local DocSettings = require("docsettings")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local ImageWidget = require("ui/widget/imagewidget")
local ProgressWidget = require("ui/widget/progresswidget")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local ReadHistory = require("readhistory")
local util = require("util")

math.randomseed(os.time())

local Lunar = require("lw_lunar")
local Weather = require("lw_weather")

local Screen = Device.screen
local BLACK, WHITE, GRAY = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE, Blitbuffer.COLOR_DARK_GRAY

local WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }
local SHORT = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local MONTHS = { "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December" }

local function px(n) return Screen:scaleBySize(n) end

local function text(s, size, bold, color, max_width)
    return TextWidget:new{
        text = s,
        face = Font:getFace("cfont", size),
        bold = bold,
        fgcolor = color or BLACK,
        max_width = max_width,
    }
end

local function gap(n) return VerticalSpan:new{ width = px(n) } end

local function box(width, content)
    local inner = width - 2 * (px(8) + px(2))
    return FrameContainer:new{
        bordersize = px(2), radius = px(6), padding = px(8), margin = 0,
        CenterContainer:new{
            dimen = Geom:new{ w = inner, h = content:getSize().h },
            content,
        },
    }
end

local function weatherBox(settings, width)
    local city = Weather.location(settings).name
    local w = Weather.cached(settings)
    local col = VerticalGroup:new{ align = "center" }
    local today
    if w then
        local key = os.date("%Y-%m-%d")
        for n, d in ipairs(w.days) do
            if d.date == key then today = n end
        end
    end
    if not today then
        table.insert(col, text(city .. (w and ": weather data is out of date" or ": no weather yet (turn on Wi-Fi and reopen)"), 16))
        return box(width, col)
    end
    local d = w.days[today]
    table.insert(col, text(string.format("%s · %.0f° · %s", city, w.temp, Weather.describe(w.code)), 22, true,
        BLACK, width - px(24)))
    table.insert(col, text(string.format("High %.0f° · Low %.0f° · Rain %d%%", d.max, d.min, d.rain), 14))
    local row = HorizontalGroup:new{ align = "top" }
    local cell = math.floor((width - px(24)) / 3)
    for n = today + 1, math.min(today + 3, #w.days) do
        local f = w.days[n]
        local y, m, dd = f.date:match("(%d+)-(%d+)-(%d+)")
        local wday = os.date("*t", os.time{ year = y, month = m, day = dd, hour = 12 }).wday
        local item = VerticalGroup:new{
            align = "center",
            text(string.format("%.0f°/%.0f°", f.max, f.min), 18, true),
            text(SHORT[wday] .. " · " .. Weather.describe(f.code), 12, false, GRAY, cell),
        }
        table.insert(row, CenterContainer:new{ dimen = Geom:new{ w = cell, h = item:getSize().h }, item })
    end
    table.insert(col, gap(6))
    table.insert(col, row)
    table.insert(col, text("Updated " .. os.date("%H:%M %d/%m", w.at), 10, false, GRAY))
    return box(width, col)
end

-- Số giây đã đọc mỗi ngày trong tháng này, lấy từ plugin Thống kê của KOReader.
local function readingThisMonth(now)
    local days = {}
    local path = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
    if lfs.attributes(path, "mode") ~= "file" then return days end
    local ok, err = pcall(function()
        local SQ3 = require("lua-ljsqlite3/init")
        local conn = SQ3.open(path)
        local from = os.time{ year = now.year, month = now.month, day = 1, hour = 0 }
        local res = conn:exec(string.format(
            "SELECT CAST(strftime('%%d', start_time, 'unixepoch', 'localtime') AS INTEGER), sum(duration) "
            .. "FROM page_stat_data WHERE start_time >= %d GROUP BY 1", from))
        conn:close()
        if res then
            for i = 1, #res[1] do days[tonumber(res[1][i])] = tonumber(res[2][i]) end
        end
    end)
    if not ok then logger.warn("lunarweather: không đọc được thống kê", err) end
    return days
end

local function calendarBox(width, row_h)
    local now = os.date("*t")
    local col = VerticalGroup:new{ align = "center" }
    local ld, lm, ly, leap = Lunar.fromSolar(now.day, now.month, now.year)
    table.insert(col, text(string.format("%s %d", MONTHS[now.month], now.year), 18, true))
    table.insert(col, text(string.format("%s %d/%d · Lunar %d/%d%s", WEEKDAYS[now.wday], now.day, now.month,
        ld, lm, leap and " (leap)" or ""), 15, true))
    table.insert(col, text(string.format("Day %s · Month %s · Year %s", Lunar.dayName(now.day, now.month, now.year),
        Lunar.monthName(lm, ly), Lunar.yearName(ly)), 12, false, GRAY, width - px(24)))
    table.insert(col, gap(4))

    local cell_w = math.floor((width - px(24)) / 7)
    local head = HorizontalGroup:new{}
    for _, name in ipairs({ "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }) do
        local t = text(name, 12, false, GRAY)
        table.insert(head, CenterContainer:new{ dimen = Geom:new{ w = cell_w, h = t:getSize().h }, t })
    end
    table.insert(col, head)

    local read = readingThisMonth(now)
    local first = os.date("*t", os.time{ year = now.year, month = now.month, day = 1, hour = 12 })
    local offset = (first.wday + 5) % 7 -- T2 = 0
    local count = os.date("*t", os.time{ year = now.year, month = now.month + 1, day = 0, hour = 12 }).day
    local line
    for i = 0, offset + count - 1 do
        if i % 7 == 0 then
            line = HorizontalGroup:new{}
            table.insert(col, line)
        end
        local day = i - offset + 1
        if day < 1 then
            table.insert(line, HorizontalSpan:new{ width = cell_w })
        else
            local d_lunar, m_lunar = Lunar.fromSolar(day, now.month, now.year)
            local is_today = day == now.day
            local fg = is_today and WHITE or BLACK
            local star = Lunar.holiday(day, now.month, now.year) and "★" or ""
            local label = VerticalGroup:new{
                align = "center",
                text(day .. star, 13, is_today, fg),
                -- Ngày âm; mùng 1 ghi kèm tháng, mùng 1 và rằm in đậm.
                text(d_lunar == 1 and ("1/" .. m_lunar) or tostring(d_lunar), 9,
                    d_lunar == 1 or d_lunar == 15, fg),
            }
            local border = (read[day] and not is_today) and px(2) or 0
            local margin = px(1)
            local inner_w, inner_h = cell_w - 2 * (border + margin), row_h - 2 * (border + margin)
            table.insert(line, FrameContainer:new{
                bordersize = border, radius = px(4), padding = 0, margin = margin,
                background = is_today and BLACK or WHITE,
                CenterContainer:new{ dimen = Geom:new{ w = inner_w, h = inner_h }, label },
            })
        end
    end

    -- Tuần cuối thiếu ngày thì chèn ô trống, nếu không hàng đó bị canh vào giữa.
    for _ = 1, (7 - (offset + count) % 7) % 7 do
        table.insert(line, HorizontalSpan:new{ width = cell_w })
    end

    local today_name = Lunar.holiday(now.day, now.month, now.year)
    local note
    if today_name then
        note = "★ Today: " .. today_name
    else
        local n, name = Lunar.nextHoliday(now.day, now.month, now.year)
        note = n and string.format("★ %d %s until %s", n, n == 1 and "day" or "days", name) or ""
    end
    table.insert(col, gap(4))
    table.insert(col, text(note, 12, true, BLACK, width - px(24)))
    local minutes = math.floor((read[now.day] or 0) / 60)
    table.insert(col, text(string.format("%d min read today · □ reading days", minutes), 11, false, GRAY))
    return box(width, col)
end

-- Thời gian đọc, số trang, số ngày đọc của một cuốn, theo plugin Thống kê.
local function bookStats(md5, title)
    local path = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
    if lfs.attributes(path, "mode") ~= "file" then return end
    local result
    local ok, err = pcall(function()
        local SQ3 = require("lua-ljsqlite3/init")
        local conn = SQ3.open(path)
        local stmt = conn:prepare("SELECT id, total_read_time, total_read_pages, pages, last_open FROM book WHERE "
            .. (md5 and "md5" or "title") .. " = ? ORDER BY last_open DESC LIMIT 1")
        local row = stmt:reset():bind(md5 or title):step()
        stmt:close()
        if row then
            local days = conn:rowexec(string.format(
                "SELECT count(DISTINCT date(start_time, 'unixepoch', 'localtime')) FROM page_stat_data WHERE id_book = %d",
                tonumber(row[1])))
            result = {
                seconds = tonumber(row[2]) or 0,
                read_pages = tonumber(row[3]) or 0,
                pages = tonumber(row[4]) or 0,
                last = tonumber(row[5]),
                days = tonumber(days) or 0,
            }
        end
        conn:close()
    end)
    if not ok then logger.warn("lunarweather: không đọc được thống kê sách", err) end
    return result
end

local function duration(seconds)
    local h, m = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
    if h > 0 then return string.format("%d h %d min", h, m) end
    return string.format("%d min", m)
end

-- Sách đang mở, hoặc cuốn mở gần nhất.
local function currentBook(ui)
    local file = ui.document and ui.document.file or G_reader_settings:readSetting("lastfile")
    if not file or lfs.attributes(file, "mode") ~= "file" then return end
    local book = { file = file }
    local ds = ui.document and ui.doc_settings or DocSettings:open(file)
    local props = ds:readSetting("doc_props") or {}
    book.title = (props.title and props.title ~= "") and props.title
        or file:match("([^/]+)$"):gsub("%.[^.]+$", "")
    book.authors = props.authors
    book.series = props.series
    book.pages = ds:readSetting("doc_pages")
    book.stats = bookStats(ds:readSetting("partial_md5_checksum"), book.title)
    book.percent = ds:readSetting("percent_finished")
    if ui.document then
        -- Đang đọc: lấy vị trí hiện tại, bản đã lưu có thể chậm hơn.
        local reader = ui.rolling or ui.paging
        local ok, p = pcall(function() return reader:getLastPercent() end)
        if ok and p then book.percent = p end
    end
    local ok, cover = pcall(function() return ui.bookinfo:getCoverImage(ui.document, file) end)
    if ok then book.cover = cover end
    return book
end

local function bookBox(ui, width, height)
    local book = currentBook(ui)
    if not book then
        return box(width, text("No book opened yet", 16))
    end
    local inner = width - px(24)
    local row = HorizontalGroup:new{ align = "center" }
    local text_w = inner
    if book.cover then
        -- Bìa cao hết phần trống, nhưng không rộng quá nửa khung để còn chỗ cho chữ.
        local ratio = book.cover:getWidth() / book.cover:getHeight()
        local cover_w = math.floor(math.min(height * ratio, inner * 0.54))
        table.insert(row, ImageWidget:new{
            image = book.cover, image_disposable = true,
            width = cover_w, height = math.floor(math.min(height, cover_w / ratio)), scale_factor = 0,
        })
        table.insert(row, HorizontalSpan:new{ width = px(10) })
        text_w = inner - cover_w - px(10)
    end
    local info = VerticalGroup:new{ align = "left" }
    table.insert(info, TextBoxWidget:new{
        text = book.title, face = Font:getFace("cfont", 18), bold = true, width = text_w,
    })
    if book.authors and book.authors ~= "" then
        table.insert(info, gap(3))
        table.insert(info, text(book.authors:gsub("\n", ", "), 14, false, GRAY, text_w))
    end
    if book.series and book.series ~= "" then
        table.insert(info, text(book.series, 12, false, GRAY, text_w))
    end
    if book.percent then
        table.insert(info, gap(10))
        table.insert(info, ProgressWidget:new{ width = text_w, height = px(12), percentage = book.percent })
        table.insert(info, gap(4))
        table.insert(info, text(string.format("%.0f%% read", book.percent * 100), 16, true))
    end

    local function field(label, value)
        table.insert(info, gap(7))
        table.insert(info, text(label, 11, false, GRAY, text_w))
        table.insert(info, text(value, 15, true, BLACK, text_w))
    end
    local st = book.stats
    local pages = book.pages or (st and st.pages > 0 and st.pages) or nil
    if pages and book.percent then
        field("Page", string.format("%d / %d", math.floor(book.percent * pages + 0.5), pages))
    end
    if st and st.seconds > 0 then
        field("Time read", duration(st.seconds))
        if st.read_pages > 0 and st.pages > 0 and book.percent and book.percent < 0.99 then
            field("Time left", duration(st.seconds / st.read_pages * st.pages * (1 - book.percent)))
        end
        field("Days read", tostring(st.days))
        if st.last then field("Last read", os.date("%d/%m %H:%M", st.last)) end
    end
    table.insert(row, info)
    return box(width, row)
end

local QUOTE_MAX = 180 -- số ký tự, dài hơn thì cắt và thêm "..."

local function shorten(s)
    s = s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    local chars = util.splitToChars(s) -- cắt theo ký tự, không cắt đôi chữ có dấu
    if #chars <= QUOTE_MAX then return s end
    local cut = table.concat(chars, "", 1, QUOTE_MAX)
    -- Lùi về hết từ cuối cùng, trừ chữ viết không có dấu cách (như tiếng Trung).
    local at_space = cut:match("^(.*) ")
    if at_space and #at_space > #cut / 2 then cut = at_space end
    return cut .. "..."
end

-- Một highlight ngẫu nhiên trong sách đang mở và các sách trong lịch sử đọc.
local function randomQuote(ui)
    local quotes, seen = {}, {}
    local function add(annotations, title, file)
        for _, a in ipairs(annotations or {}) do
            -- Có drawer mới là highlight, không có là đánh dấu trang.
            if a.drawer and a.text and a.text:match("%S") then
                table.insert(quotes, { text = a.text, title = title, file = file })
            end
        end
    end
    local function titleOf(ds, file)
        local props = ds:readSetting("doc_props") or {}
        if props.title and props.title ~= "" then return props.title end
        return (file:match("([^/]+)$"):gsub("%.[^.]+$", ""))
    end
    local ok, err = pcall(function()
        if ui.document and ui.annotation then
            local file = ui.document.file
            seen[file] = true
            add(ui.annotation.annotations, titleOf(ui.doc_settings, file), file)
        end
        for _, item in ipairs(ReadHistory.hist) do
            local file = item.file
            if file and not seen[file] and DocSettings:hasSidecarFile(file) then
                seen[file] = true
                local ds = DocSettings:open(file)
                add(ds:readSetting("annotations"), titleOf(ds, file), file)
            end
        end
    end)
    if not ok then logger.warn("lunarweather: không đọc được highlight", err) end
    if #quotes == 0 then return end
    return quotes[math.random(#quotes)]
end

local function quoteBox(quote, width)
    local inner = width - px(24)
    local col = VerticalGroup:new{
        align = "center",
        TextBoxWidget:new{
            text = "“" .. shorten(quote.text) .. "”",
            face = Font:getFace("cfont", 20), width = inner, alignment = "center",
        },
        gap(4),
        text("— " .. quote.title, 14, false, GRAY, inner),
    }
    return box(width, col)
end

local View = {}

--- Toàn bộ nội dung, vừa đúng một màn hình.
function View.build(ui, settings)
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local width = sw - 2 * px(12)
    local weather = weatherBox(settings, width)
    -- Màn thấp thì thu hàng lịch lại để còn chỗ cho bìa sách.
    local row_h = math.max(px(30), math.min(px(46), math.floor(sh * 0.04)))
    local calendar = calendarBox(width, row_h)
    local quote = randomQuote(ui)
    local highlight = quote and quoteBox(quote, width)
    local rest = sh - weather:getSize().h - calendar:getSize().h - 2 * px(10) - px(36)
    if highlight then rest = rest - highlight:getSize().h - px(10) end
    local cover_h = math.max(px(70), math.min(px(460), rest))
    local col = VerticalGroup:new{
        align = "center",
        weather, gap(10), calendar, gap(10), bookBox(ui, width, cover_h),
    }
    if highlight then
        table.insert(col, gap(10))
        table.insert(col, highlight)
    end
    return CenterContainer:new{ dimen = Geom:new{ w = sw, h = sh }, col }
end

return View
