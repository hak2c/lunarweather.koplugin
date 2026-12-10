-- Thời tiết từ Open-Meteo (miễn phí, không cần khoá). Chỉ gửi toạ độ thành phố đã chọn.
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

--- Dữ liệu đã tải cho thành phố đang chọn, hoặc nil.
function Weather.cached(settings)
    local w = settings:readSetting("weather")
    if w and w.city == Weather.city(settings) then return w end
end

function Weather.isStale(settings)
    local w = Weather.cached(settings)
    return not w or os.time() - w.at > MAX_AGE
end

--- Tải mới. Trả về true nếu thành công. Cần có mạng.
function Weather.fetch(settings)
    local http = require("socket.http")
    local ltn12 = require("ltn12")
    local socket = require("socket")
    local socketutil = require("socketutil")
    local JSON = require("json")

    local i = Weather.city(settings)
    local url = string.format("https://api.open-meteo.com/v1/forecast?latitude=%.2f&longitude=%.2f"
        .. "&current=temperature_2m,weather_code"
        .. "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
        .. "&timezone=Asia%%2FBangkok&forecast_days=4", Weather.CITIES[i][2], Weather.CITIES[i][3])
    local sink = {}
    socketutil:set_timeout(5, 10)
    local ok, code = pcall(function()
        return socket.skip(1, http.request{ url = url, sink = ltn12.sink.table(sink) })
    end)
    socketutil:reset_timeout()
    if not ok or code ~= 200 then
        logger.warn("lunarweather: không lấy được thời tiết", tostring(code))
        return false
    end
    local parsed, data = pcall(JSON.decode, table.concat(sink))
    if not parsed or type(data) ~= "table" or not data.daily or not data.current then return false end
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
        city = i,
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
