-- Âm lịch Việt Nam (múi giờ +7), theo thuật toán thiên văn của Hồ Ngọc Đức, và các ngày lễ.
local floor, sin, pi = math.floor, math.sin, math.pi
local TZ = 7

local CAN = { "Giáp", "Ất", "Bính", "Đinh", "Mậu", "Kỷ", "Canh", "Tân", "Nhâm", "Quý" }
local CHI = { "Tý", "Sửu", "Dần", "Mão", "Thìn", "Tỵ", "Ngọ", "Mùi", "Thân", "Dậu", "Tuất", "Hợi" }

local Lunar = {}

local function julianDay(d, m, y)
    local a = floor((14 - m) / 12)
    local yy, mm = y + 4800 - a, m + 12 * a - 3
    return d + floor((153 * mm + 2) / 5) + 365 * yy + floor(yy / 4) - floor(yy / 100) + floor(yy / 400) - 32045
end

-- Ngày (số ngày Julius, giờ địa phương) chứa điểm sóc thứ k tính từ 1/1/1900.
local function newMoonDay(k)
    local t = k / 1236.85
    local t2, dr = t * t, pi / 180
    local t3 = t2 * t
    local jd1 = 2415020.75933 + 29.53058868 * k + 0.0001178 * t2 - 0.000000155 * t3
        + 0.00033 * sin((166.56 + 132.87 * t - 0.009173 * t2) * dr)
    local m = 359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3
    local mpr = 306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3
    local f = 21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3
    local c1 = (0.1734 - 0.000393 * t) * sin(m * dr) + 0.0021 * sin(2 * dr * m)
        - 0.4068 * sin(mpr * dr) + 0.0161 * sin(dr * 2 * mpr)
        - 0.0004 * sin(dr * 3 * mpr)
        + 0.0104 * sin(dr * 2 * f) - 0.0051 * sin(dr * (m + mpr))
        - 0.0074 * sin(dr * (m - mpr)) + 0.0004 * sin(dr * (2 * f + m))
        - 0.0004 * sin(dr * (2 * f - m)) - 0.0006 * sin(dr * (2 * f + mpr))
        + 0.0010 * sin(dr * (2 * f - mpr)) + 0.0005 * sin(dr * (2 * mpr + m))
    local delta
    if t < -11 then
        delta = 0.001 + 0.000839 * t + 0.0002261 * t2 - 0.00000845 * t3 - 0.000000081 * t * t3
    else
        delta = -0.000278 + 0.000265 * t + 0.000262 * t2
    end
    return floor(jd1 + c1 - delta + 0.5 + TZ / 24)
end

-- Kinh độ mặt trời lúc đầu ngày, chia 12 cung (0..11).
local function sunSector(day)
    local t = (day - 0.5 - TZ / 24 - 2451545.0) / 36525
    local t2, dr = t * t, pi / 180
    local m = 357.52910 + 35999.05030 * t - 0.0001559 * t2 - 0.00000048 * t * t2
    local l0 = 280.46645 + 36000.76983 * t + 0.0003032 * t2
    local dl = (1.914600 - 0.004817 * t - 0.000014 * t2) * sin(dr * m)
        + (0.019993 - 0.000101 * t) * sin(dr * 2 * m) + 0.000290 * sin(dr * 3 * m)
    local l = (l0 + dl) * dr
    l = l - pi * 2 * floor(l / (pi * 2))
    return floor(l / pi * 6)
end

-- Ngày bắt đầu tháng 11 âm (tháng chứa Đông chí) của năm dương y.
local function month11(y)
    local k = floor((julianDay(31, 12, y) - 2415021) / 29.530588853)
    local nm = newMoonDay(k)
    if sunSector(nm) >= 9 then nm = newMoonDay(k - 1) end
    return nm
end

-- Trong năm âm có 13 tháng: vị trí (tính từ tháng 11) của tháng nhuận.
local function leapMonthOffset(a11)
    local k = floor((a11 - 2415021.076998695) / 29.530588853 + 0.5)
    local i = 1
    local arc, last = sunSector(newMoonDay(k + i))
    repeat
        last = arc
        i = i + 1
        arc = sunSector(newMoonDay(k + i))
    until arc == last or i >= 14
    return i - 1
end

--- Trả về ngày, tháng, năm âm và true nếu là tháng nhuận.
function Lunar.fromSolar(d, m, y)
    local day = julianDay(d, m, y)
    local k = floor((day - 2415021.076998695) / 29.530588853)
    local monthStart = newMoonDay(k + 1)
    if monthStart > day then monthStart = newMoonDay(k) end
    local a11 = month11(y)
    local b11, year = a11, nil
    if a11 >= monthStart then
        year = y
        a11 = month11(y - 1)
    else
        year = y + 1
        b11 = month11(y + 1)
    end
    local diff = floor((monthStart - a11) / 29)
    local month, leap = diff + 11, false
    if b11 - a11 > 365 then
        local leapDiff = leapMonthOffset(a11)
        if diff >= leapDiff then
            month = diff + 10
            leap = diff == leapDiff
        end
    end
    if month > 12 then month = month - 12 end
    if month >= 11 and diff < 4 then year = year - 1 end
    return day - monthStart + 1, month, year, leap
end

function Lunar.dayName(d, m, y)
    local day = julianDay(d, m, y)
    return CAN[(day + 9) % 10 + 1] .. " " .. CHI[(day + 1) % 12 + 1]
end

function Lunar.monthName(month, year)
    return CAN[(year * 12 + month + 3) % 10 + 1] .. " " .. CHI[(month + 1) % 12 + 1]
end

function Lunar.yearName(year)
    return CAN[(year + 6) % 10 + 1] .. " " .. CHI[(year + 8) % 12 + 1]
end

-- Ngày lễ, khoá "ngày/tháng".
local SOLAR = {
    ["1/1"] = "New Year's Day", ["30/4"] = "Reunification Day",
    ["1/5"] = "Labour Day", ["2/9"] = "National Day",
}
local LUNAR = {
    ["1/1"] = "Lunar New Year", ["2/1"] = "2nd day of Tet", ["3/1"] = "3rd day of Tet",
    ["15/1"] = "First Full Moon", ["10/3"] = "Hung Kings' Day", ["5/5"] = "Doan Ngo Festival",
    ["15/7"] = "Ghost Festival", ["15/8"] = "Mid-Autumn Festival", ["23/12"] = "Kitchen Gods' Day",
}

--- Tên ngày lễ rơi vào ngày dương này, hoặc nil.
function Lunar.holiday(d, m, y)
    local ld, lm, _, leap = Lunar.fromSolar(d, m, y)
    if not leap and LUNAR[ld .. "/" .. lm] then return LUNAR[ld .. "/" .. lm] end
    return SOLAR[d .. "/" .. m]
end

--- Ngày lễ kế tiếp sau hôm nay: số ngày còn lại và tên.
function Lunar.nextHoliday(d, m, y)
    for n = 1, 400 do
        local t = os.date("*t", os.time{ year = y, month = m, day = d + n, hour = 12 })
        local name = Lunar.holiday(t.day, t.month, t.year)
        if name then return n, name end
    end
end

return Lunar
