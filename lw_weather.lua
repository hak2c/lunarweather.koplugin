-- Thời tiết từ Open-Meteo (miễn phí, không cần khoá). Chỉ gửi toạ độ thành phố đã chọn,
-- và tên thành phố khi người dùng tìm kiếm.
local logger = require("logger")

local Weather = {}

Weather.CITIES = {
    { "Hanoi", 21.03, 105.85 }, { "Hai Phong", 20.86, 106.68 }, { "Ha Long", 20.95, 107.08 },
    { "Vinh", 18.68, 105.68 }, { "Hue", 16.46, 107.59 }, { "Da Nang", 16.07, 108.22 },
    { "Nha Trang", 12.24, 109.19 }, { "Da Lat", 11.94, 108.44 }, { "Ho Chi Minh City", 10.82, 106.63 },
    { "Can Tho", 10.04, 105.75 },
}

local MAX_AGE = 2 * 3600

function Weather.city(settings)
    local i = settings:readSetting("city") or 1
    return Weather.CITIES[i] and i or 1
end

--- Nơi đang chọn: thành phố tự tìm nếu có, không thì một thành phố trong danh sách.
function Weather.location(settings)
    local custom = settings:readSetting("custom_city")
    if custom then return custom end
    local c = Weather.CITIES[Weather.city(settings)]
    return { name = c[1], lat = c[2], lon = c[3] }
end

local function key(place)
    return string.format("%.2f,%.2f", place.lat, place.lon)
end

--- Dữ liệu đã tải cho nơi đang chọn, hoặc nil.
function Weather.cached(settings)
    local w = settings:readSetting("weather")
    if w and w.key == key(Weather.location(settings)) then return w end
end

function Weather.isStale(settings)
    local w = Weather.cached(settings)
    return not w or os.time() - w.at > MAX_AGE
end

local function getJSON(url)
    local http = require("socket.http")
    local ltn12 = require("ltn12")
    local socket = require("socket")
    local socketutil = require("socketutil")
    local JSON = require("json")

    local sink = {}
    socketutil:set_timeout(5, 10)
    local ok, code = pcall(function()
        return socket.skip(1, http.request{ url = url, sink = ltn12.sink.table(sink) })
    end)
    socketutil:reset_timeout()
    if not ok or code ~= 200 then
        logger.warn("lunarweather: không tải được", tostring(code))
        return
    end
    local parsed, data = pcall(JSON.decode, table.concat(sink))
    if parsed and type(data) == "table" then return data end
end

--- Tìm thành phố theo tên. Trả về danh sách (có thể rỗng), hoặc nil nếu lỗi mạng.
function Weather.search(name)
    local escape = require("socket.url").escape
    local data = getJSON("https://geocoding-api.open-meteo.com/v1/search?count=8&language=en&format=json&name="
        .. escape(name))
    if not data then return end
    local found = {}
    for _, r in ipairs(type(data.results) == "table" and data.results or {}) do
        local label = { r.name }
        -- Trường thiếu có thể được giải mã thành giá trị null riêng, nên chỉ nhận chuỗi.
        if type(r.admin1) == "string" and r.admin1 ~= r.name then table.insert(label, r.admin1) end
        if type(r.country) == "string" then table.insert(label, r.country) end
        table.insert(found, {
            name = r.name,
            label = table.concat(label, ", "),
            lat = tonumber(r.latitude),
            lon = tonumber(r.longitude),
        })
    end
    return found
end

--- Tải mới. Trả về true nếu thành công. Cần có mạng.
function Weather.fetch(settings)
    local place = Weather.location(settings)
    local data = getJSON(string.format("https://api.open-meteo.com/v1/forecast?latitude=%.2f&longitude=%.2f"
        .. "&current=temperature_2m,weather_code"
        .. "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
        .. "&timezone=auto&forecast_days=4", place.lat, place.lon))
    if not data or not data.daily or not data.current then return false end
    -- Chỉ giữ những gì cần vẽ.
    local days = {}
    for n, date in ipairs(data.daily.time) do
        days[n] = {
            date = date,
            code = tonumber(data.daily.weather_code[n]) or 0,
            max = tonumber(data.daily.temperature_2m_max[n]) or 0,
            min = tonumber(data.daily.temperature_2m_min[n]) or 0,
            rain = tonumber(data.daily.precipitation_probability_max[n]) or 0,
        }
    end
    settings:saveSetting("weather", {
        key = key(place),
        at = os.time(),
        temp = tonumber(data.current.temperature_2m) or 0,
        code = tonumber(data.current.weather_code) or 0,
        days = days,
    })
    settings:flush()
    return true
end

--- Mô tả ngắn cho mã thời tiết WMO.
function Weather.describe(code)
    if code == 0 then return "Clear" end
    if code <= 2 then return "Partly cloudy" end
    if code == 3 then return "Cloudy" end
    if code <= 48 then return "Fog" end
    if code <= 57 then return "Drizzle" end
    if code <= 67 then return "Rain" end
    if code <= 77 then return "Snow" end
    if code <= 82 then return "Showers" end
    if code <= 86 then return "Snow showers" end
    return "Thunderstorm"
end

return Weather
