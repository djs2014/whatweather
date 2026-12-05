import Toybox.Lang;
import Toybox.Weather;
import Toybox.Time;
import Toybox.Time.Gregorian;

//! Converts an Open-Meteo /v1/forecast response dictionary into the flat
//! weather dictionary expected by WhatWeatherView.
(:typecheck(disableBackgroundCheck))
function toOpenMeteoDataFlat(data as Dictionary?) as Dictionary {
    if (data == null) {
        return {};
    }

    var flatData = {} as Dictionary;
    var isCompact = data.hasKey("om");
    var lat = (
        $.getDictionaryValue(data, isCompact ? "lat" : "latitude", 0.0d) as
        Numeric
    ).toDouble();
    var lon = (
        $.getDictionaryValue(data, isCompact ? "lon" : "longitude", 0.0d) as
        Numeric
    ).toDouble();

    flatData[:lat] = lat;
    flatData[:lon] = lon;
    flatData[:observationLocationName] =
        "OM " + lat.format("%.2f") + "," + lon.format("%.2f");
    flatData[:observationTime] = Time.now();

    var times = null as Array?;
    var airTemps = null as Array?;
    var humidities = null as Array?;
    var dewPoints = null as Array?;
    var precipProbs = null as Array?;
    var rains = null as Array?;
    var showers = null as Array?;
    var snows = null as Array?;
    var weatherCodes = null as Array?;
    var pressures = null as Array?;
    var clouds = null as Array?;
    var sunshines = null as Array?;
    var windSpeeds = null as Array?;
    var windDirections = null as Array?;
    var windGusts = null as Array?;
    var uvis = null as Array?;

    if (isCompact && data["om"] instanceof Array) {
        var om = data["om"] as Array;
        if (om.size() >= 16) {
            times = om[0] as Array?;
            airTemps = om[1] as Array?;
            humidities = om[2] as Array?;
            dewPoints = om[3] as Array?;
            precipProbs = om[4] as Array?;
            rains = om[5] as Array?;
            showers = om[6] as Array?;
            snows = om[7] as Array?;
            weatherCodes = om[8] as Array?;
            pressures = om[9] as Array?;
            clouds = om[10] as Array?;
            sunshines = om[11] as Array?;
            windSpeeds = om[12] as Array?;
            windDirections = om[13] as Array?;
            windGusts = om[14] as Array?;
            uvis = om[15] as Array?;
        }
    } else if (data["hourly"] instanceof Dictionary) {
        var omHourly = data["hourly"] as Dictionary;
        times = omHourly.get("time") as Array?;
        airTemps = omHourly.get("temperature_2m") as Array?;
        humidities = omHourly.get("relative_humidity_2m") as Array?;
        dewPoints = omHourly.get("dew_point_2m") as Array?;
        precipProbs = omHourly.get("precipitation_probability") as Array?;
        rains = omHourly.get("rain") as Array?;
        showers = omHourly.get("showers") as Array?;
        snows = omHourly.get("snowfall") as Array?;
        weatherCodes = omHourly.get("weather_code") as Array?;
        pressures = omHourly.get("pressure_msl") as Array?;
        clouds = omHourly.get("cloud_cover") as Array?;
        sunshines = omHourly.get("sunshine_duration") as Array?;
        windSpeeds = omHourly.get("wind_speed_10m") as Array?;
        windDirections = omHourly.get("wind_direction_10m") as Array?;
        windGusts = omHourly.get("wind_gusts_10m") as Array?;
        uvis = omHourly.get("uv_index") as Array?;
    }

    if (times != null) {

        var nowSeconds = Time.now().value() - 3600;
        var cutOffTime = new Time.Moment(nowSeconds);
        var maxHoursDisplayed =
            ($.getStorageValue("openWeatherMaxHours", 1) as Number) + 1;

        var hrDtArray = [] as Array<Time.Moment>;
        var hrHourArray = [] as Array<Lang.Number>;
        var hrCloudsArray = [] as Array<Lang.Number>;
        var hrSunshineArray = [] as Array<Lang.Number>;
        var hrPrecipitationChanceArray = [] as Array<Lang.Number>;
        var hrConditionArray = [] as Array<Lang.Number>;
        var hrUviArray = [] as Array<Lang.Float>;
        var hrWindSpeedArray = [] as Array<Lang.Float>;
        var hrWindBearingArray = [] as Array<Lang.Number>;
        var hrTemperatureArray = [] as Array<Lang.Numeric>;
        var hrPressureArray = [] as Array<Lang.Number>;
        var hrRelativeHumidityArray = [] as Array<Lang.Number>;
        var hrDewPointArray = [] as Array<Lang.Float>;
        var hrRain1hrArray = [] as Array<Lang.Float>;
        var hrSnow1hrArray = [] as Array<Lang.Float>;
        var hrWindGustArray = [] as Array<Lang.Float>;

        var max = times != null ? times.size() : 0;
        for (var idx = 0; idx < max; idx++) {
            if (hrDtArray.size() > maxHoursDisplayed) {
                break;
            }

            var epoch = getOmNumber(times, idx, 0);
            if (epoch <= 0) {
                continue;
            }
            var fcTime = new Time.Moment(epoch);
            if (fcTime.lessThan(cutOffTime)) {
                continue;
            }

            hrDtArray.add(fcTime);
            var today = Gregorian.info(fcTime, Time.FORMAT_MEDIUM);
            hrHourArray.add(today.hour);

            hrCloudsArray.add(getOmNumber(clouds, idx, 0));

            // sunshine_duration is seconds in the hour (0..3600) -> 0..100%
            var sunPct = ((getOmFloat(sunshines, idx, 0.0f) / 36.0f) + 0.5f).toNumber();
            if (sunPct < 0) {
                sunPct = 0;
            } else if (sunPct > 100) {
                sunPct = 100;
            }
            hrSunshineArray.add(sunPct);

            hrPrecipitationChanceArray.add(getOmNumber(precipProbs, idx, 0));
            hrConditionArray.add(
                mapWmoCodeToGarminCondition(getOmNumber(weatherCodes, idx, -1))
            );
            hrUviArray.add(getOmFloat(uvis, idx, 0.0f));
            hrWindSpeedArray.add(getOmFloat(windSpeeds, idx, 0.0f));
            hrWindBearingArray.add(getOmNumber(windDirections, idx, 0));
            hrTemperatureArray.add(getOmFloat(airTemps, idx, 0.0f));
            hrPressureArray.add(
                (getOmFloat(pressures, idx, 0.0f) + 0.5f).toNumber()
            );
            hrRelativeHumidityArray.add(getOmNumber(humidities, idx, 0));
            hrDewPointArray.add(getOmFloat(dewPoints, idx, 0.0f));
            hrRain1hrArray.add(
                getOmFloat(rains, idx, 0.0f) + getOmFloat(showers, idx, 0.0f)
            );
            hrSnow1hrArray.add(getOmFloat(snows, idx, 0.0f));
            hrWindGustArray.add(getOmFloat(windGusts, idx, 0.0f));
        }

        flatData[:hr_dt] = hrDtArray;
        flatData[:hr_hour] = hrHourArray;
        flatData[:hr_clouds] = hrCloudsArray;
        flatData[:hr_sunshine] = hrSunshineArray;
        flatData[:hr_precipitationChance] = hrPrecipitationChanceArray;
        flatData[:hr_condition] = hrConditionArray;
        flatData[:hr_uvi] = hrUviArray;
        flatData[:hr_windSpeed] = hrWindSpeedArray;
        flatData[:hr_windBearing] = hrWindBearingArray;
        flatData[:hr_temperature] = hrTemperatureArray;
        flatData[:hr_pressure] = hrPressureArray;
        flatData[:hr_relativeHumidity] = hrRelativeHumidityArray;
        flatData[:hr_dewPoint] = hrDewPointArray;
        flatData[:hr_rain1hr] = hrRain1hrArray;
        flatData[:hr_snow1hr] = hrSnow1hrArray;
        flatData[:hr_windGust] = hrWindGustArray;
    }

    // Expand minutely_15 (4 x 15-min mm totals) into 60 x 1-min mm/h rates
    flatData[:minutely_pops] = [] as Array<Numeric>;
    flatData[:minutely_max] = 0.0f;
    flatData[:minutely_dt] = null;

    var mmTimes = null as Array?;
    var mmRains = null as Array?;
    var mmShowers = null as Array?;
    if (data["m15"] instanceof Array) {
        var m15 = data["m15"] as Array;
        if (m15.size() >= 3) {
            mmTimes = m15[0] as Array?;
            mmRains = m15[1] as Array?;
            mmShowers = m15[2] as Array?;
        }
    } else if (data["minutely_15"] instanceof Dictionary) {
        var omMin = data["minutely_15"] as Dictionary;
        mmTimes = omMin.get("time") as Array?;
        mmRains = omMin.get("rain") as Array?;
        mmShowers = omMin.get("showers") as Array?;
    }

    if (mmTimes != null) {

        var slots = mmTimes != null ? mmTimes.size() : 0;
        if (slots > 4) {
            slots = 4;
        }

        var mmPops = [] as Array<Numeric>;
        var maxRate = 0.0f;
        for (var s = 0; s < slots; s++) {
            var mm15 =
                getOmFloat(mmRains, s, 0.0f) + getOmFloat(mmShowers, s, 0.0f);
            var rateMmh = mm15 * 4.0f;
            if (rateMmh > maxRate) {
                maxRate = rateMmh;
            }
            for (var m = 0; m < 15; m++) {
                mmPops.add(rateMmh);
            }
        }

        if (maxRate > 0.0f && slots > 0) {
            flatData[:minutely_pops] = mmPops;
            flatData[:minutely_max] = maxRate;
            flatData[:minutely_dt] = new Time.Moment(
                getOmNumber(mmTimes, 0, 0)
            );
        }
    }

    flatData[:alerts] = [] as Array<WeatherAlert>;
    flatData[:changed] = true;
    return flatData;
}

(:typecheck(disableBackgroundCheck))
function isOmNumeric(val as Object?) as Boolean {
    return (
        val instanceof Lang.Number ||
        val instanceof Lang.Float ||
        val instanceof Lang.Double ||
        val instanceof Lang.Long
    );
}

(:typecheck(disableBackgroundCheck))
function getOmFloat(
    arr as Array?,
    idx as Number,
    def as Float
) as Float {
    if (arr == null || idx < 0 || idx >= arr.size()) {
        return def;
    }
    var val = arr[idx];
    if (val == null || !isOmNumeric(val as Object?)) {
        return def;
    }
    return (val as Numeric).toFloat();
}

(:typecheck(disableBackgroundCheck))
function getOmNumber(
    arr as Array?,
    idx as Number,
    def as Number
) as Number {
    if (arr == null || idx < 0 || idx >= arr.size()) {
        return def;
    }
    var val = arr[idx];
    if (val == null || !isOmNumeric(val as Object?)) {
        return def;
    }
    return (val as Numeric).toNumber();
}

//! Maps Open-Meteo WMO weather interpretation codes to Garmin Weather.CONDITION_*
(:typecheck(disableBackgroundCheck))
function mapWmoCodeToGarminCondition(wmoCode as Number) as Number {
    switch (wmoCode) {
        case 0:
            return Weather.CONDITION_CLEAR;
        case 1:
            return Weather.CONDITION_MOSTLY_CLEAR;
        case 2:
            return Weather.CONDITION_PARTLY_CLOUDY;
        case 3:
            return Weather.CONDITION_CLOUDY;
        case 45:
        case 48:
            return Weather.CONDITION_FOG;
        case 51:
        case 53:
        case 55:
            return Weather.CONDITION_DRIZZLE;
        case 56:
        case 57:
            return Weather.CONDITION_FREEZING_RAIN;
        case 61:
            return Weather.CONDITION_LIGHT_RAIN;
        case 63:
            return Weather.CONDITION_RAIN;
        case 65:
            return Weather.CONDITION_HEAVY_RAIN;
        case 66:
        case 67:
            return Weather.CONDITION_FREEZING_RAIN;
        case 71:
            return Weather.CONDITION_LIGHT_SNOW;
        case 73:
            return Weather.CONDITION_SNOW;
        case 75:
            return Weather.CONDITION_HEAVY_SNOW;
        case 77:
            return Weather.CONDITION_ICE_SNOW;
        case 80:
            return Weather.CONDITION_LIGHT_SHOWERS;
        case 81:
            return Weather.CONDITION_SHOWERS;
        case 82:
            return Weather.CONDITION_HEAVY_SHOWERS;
        case 85:
            return Weather.CONDITION_LIGHT_SNOW;
        case 86:
            return Weather.CONDITION_HEAVY_SNOW;
        case 95:
            return Weather.CONDITION_THUNDERSTORMS;
        case 96:
        case 99:
            return Weather.CONDITION_HAIL;
        default:
            return Weather.CONDITION_UNKNOWN;
    }
}
