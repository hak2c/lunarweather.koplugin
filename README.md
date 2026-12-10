# Calendar & Weather for KOReader

A one-screen dashboard for KOReader: weather, a Vietnamese lunar calendar and the book you are reading, with its cover. It appears in the menu as **Calendar & Weather**.

<img src="screenshots/dashboard.png" alt="Dashboard with weather, monthly lunar calendar and current book" width="360">

## Features

- **Weather**: current conditions and a 3-day forecast from [Open-Meteo](https://open-meteo.com/) (no API key needed), for any city: pick a Vietnamese city from the list or search by name.
- **Calendar**: monthly view with lunar dates, Can Chi names, holidays and a countdown to the next one. Days with reading activity are outlined.
- **Current book**: large cover, progress, page number, time read, estimated time left, number of reading days and last read time.
- **Random highlight**: one of the passages you highlighted, picked at random from your reading history, with the book title. Long passages are shortened. Hidden if you have no highlights yet.
- **Gesture support**: assign the screen to a gesture. Tap anywhere to close it.
- **Sleep screen**: on Android (Boox etc.) the dashboard is saved as an image you can use as the device screensaver. On other devices KOReader can show it directly when sleeping (untested).

## Install

Install it from the Storefront plugin, or by hand:

1. Download the source code from the [latest release](https://github.com/hak2c/lunarweather.koplugin/releases/latest).
2. Unzip it into `koreader/plugins/` and name the folder `lunarweather.koplugin`.
3. Restart KOReader.

## Usage

Open the **Tools** menu and choose **Calendar & Weather**:

| Menu item | What it does |
|---|---|
| Open | Open the dashboard |
| Update weather | Update the weather now |
| City | Pick a city or search for any city by name |
| Save sleep screen image | Android only: keep a sleep screen image up to date |
| Use as sleep screen | Other devices: show the dashboard when sleeping |

## Sleep screen on Android / Boox

1. Turn on **Save sleep screen image**.
2. In the device settings (Boox: Settings → Screensaver), choose `Pictures/CalendarWeather/calendar-weather.png`.

The image is redrawn when KOReader goes to sleep or to the background. After waking up with Wi-Fi connected, weather older than 2 hours is refreshed too. If you do not open KOReader for a while, the date on it will be out of date.

When you open the dashboard while connected, weather older than 2 hours is refreshed automatically. The plugin never turns Wi-Fi on by itself when you open the dashboard.

## Notes

- Tested on a Boox Palma (Android) with KOReader v2026.07.1.
- Reading time and reading days come from KOReader's built-in **Reading statistics** plugin.
- Only the coordinates of the selected city are sent to the weather service, plus the city name when you search for one.
- The lunar calendar uses Hồ Ngọc Đức's algorithm for the UTC+7 time zone.
