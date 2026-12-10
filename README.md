# Calendar & Weather for KOReader

A one-screen dashboard for KOReader: weather, a Vietnamese lunar calendar and the book you are reading, with its cover. It appears in the menu as **Lịch & thời tiết**. The interface is in Vietnamese.

<img src="screenshots/dashboard.png" alt="Dashboard with weather, monthly lunar calendar and current book" width="360">

## Features

- **Weather**: current conditions and a 3-day forecast from [Open-Meteo](https://open-meteo.com/) (no API key needed), for 10 cities in Vietnam.
- **Calendar**: monthly view with lunar dates, Can Chi names, holidays and a countdown to the next one. Days with reading activity are outlined.
- **Current book**: large cover, progress, page number, time read, estimated time left, number of reading days and last read time.
- **Gesture support**: assign the screen to a gesture. Tap anywhere to close it.
- **Sleep screen** (non-Android only, untested): optionally show the dashboard when the device sleeps. Android devices such as Boox draw their own sleep screen, so the option is hidden there.

## Install

Install it from the Storefront plugin, or by hand:

1. Download the source code from the [latest release](https://github.com/hak2c/lunarweather.koplugin/releases/latest).
2. Unzip it into `koreader/plugins/` and name the folder `lunarweather.koplugin`.
3. Restart KOReader.

## Usage

Open the **Tools** menu and choose **Lịch & thời tiết**:

| Menu item | Meaning |
|---|---|
| Mở | Open the dashboard |
| Cập nhật thời tiết | Update the weather now |
| Thành phố | Choose a city |
| Dùng làm màn hình ngủ | Use as sleep screen (not shown on Android) |

When you open the dashboard while connected, weather older than 2 hours is refreshed automatically. The plugin never turns Wi-Fi on by itself when you open the dashboard.

## Notes

- Tested on a Boox Palma (Android) with KOReader v2026.07.1.
- Reading time and reading days come from KOReader's built-in **Reading statistics** plugin.
- Only the coordinates of the selected city are sent to the weather service.
- The lunar calendar uses Hồ Ngọc Đức's algorithm for the UTC+7 time zone.
