import Toybox.Application;
import Toybox.Lang;
import Toybox.Time;
import Toybox.System;
import Toybox.Background;
import Toybox.Application.Storage;
import Toybox.Communications;

(:background)
class BackgroundServiceDelegate extends System.ServiceDelegate {
    function initialize() {
        debugInfo("BackgroundServiceDelegate initialize");
        ServiceDelegate.initialize();
    }

    public function onTemporalEvent() as Void {
        debugInfo("onTemporalEvent start");
        checkMemory();

        // Check if the network is actually ready before spamming a request
        if (!System.getDeviceSettings().phoneConnected) {
            debugInfo("No phone connection, exiting background service");
            Background.exit(0);
            return;
        }

        var ws = Storage.getValue("weatherDataSource");
        if (ws != null && ws instanceof Number && ws == wsGarminOnly) {
            debugInfo("Background weather disabled - wsGarminOnly");
            Background.exit(0);
            return;
        }
        //debugInfo("Background service starting " + ws);
        var error = 0;
        if (
            ws != null &&
            ws instanceof Number &&
            (ws == wsOpenMeteoFirst ||
                ws == wsOpenMeteoOnly ||
                ws == wsGarminFirstOM)
        ) {
            error = handleOpenMeteo();
            debugInfo("handleOpenMeteo with result code " + error);
        } else {
            error = handleOWM();
            debugInfo("handleOWM with result code " + error);
        }

        if (error != 0) {
            Background.exit(error);
        }
    }

    function handleOpenMeteo() as Number {
        try {
            var location = Storage.getValue("latest_latlng");
            if (location == null) {
                return CustomErrors.ERROR_BG_NO_POSITION;
            }
            var lat = (location as Array)[0] as Double;
            var lon = (location as Array)[1] as Double;
            if (
                (lat >= 179.99 || lat <= -179.99) &&
                (lon >= 179.99 || lon <= -179.99)
            ) {
                debugInfo(
                    "Invalid location lat[" +
                        lat +
                        "] lon[" +
                        lon +
                        "] exit background service"
                );
                return CustomErrors.ERROR_BG_NO_POSITION;
            }

            var maxhours = Storage.getValue("openWeatherMaxHours");
            if (maxhours == null) {
                maxhours = 8;
            }
            var forecastHours = maxhours as Number;
            if (forecastHours < 1) {
                forecastHours = 1;
            }
            var minutely = Storage.getValue("openWeatherMinutely");
            if (minutely == null) {
                minutely = true;
            }

            var apiUrl = "https://api.open-meteo.com/v1/forecast";
            var latStr = replaceCommaWithDot(lat.format("%.6f"));
            var lonStr = replaceCommaWithDot(lon.format("%.6f"));
            debugInfo(
                Lang.format("OpenMeteo url[$1$] lat[$2$] lon[$3$] hours[$4$]", [
                    apiUrl,
                    latStr,
                    lonStr,
                    forecastHours,
                ])
            );

            var params =
                ({
                    "latitude" => latStr,
                    "longitude" => lonStr,
                    "hourly"
                    =>
                    "temperature_2m,relative_humidity_2m,dew_point_2m,precipitation_probability,rain,showers,snowfall,weather_code,pressure_msl,cloud_cover,sunshine_duration,wind_speed_10m,wind_direction_10m,wind_gusts_10m,uv_index",
                    "wind_speed_unit" => "ms",
                    "past_hours" => "0",
                    "forecast_hours" => forecastHours.toString(),
                    "timezone" => "auto",
                    "timeformat" => "unixtime",
                }) as Lang.Dictionary<Lang.Object, Lang.Object>;

            if (minutely instanceof Lang.Boolean && minutely) {
                params["minutely_15"] = "rain,showers,snowfall";
                params["forecast_minutely_15"] = "4";
            }

            var options = {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :headers => {
                    "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON,
                    "Accept" => "application/json",
                },
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON,
            };

            Communications.makeWebRequest(
                apiUrl,
                params,
                options,
                method(:onReceiveWeatherResponse)
            );
            debugInfo("OpenMeteo request sent");
            return 0;
        } catch (ex) {
            debugInfo(ex.getErrorMessage());
            ex.printStackTrace();
            return CustomErrors.ERROR_BG_EXCEPTION;
        }
    }

    //! Strips Open-Meteo unit/metadata strings and replaces verbose hourly/minutely
    //! key strings with compact positional arrays so Background.exit() fits within
    //! the Connect IQ exit data size and heap limits.
    function compactOpenMeteoData(raw as Dictionary) as Dictionary {
        var out =
            ({
                "lat" => raw["latitude"],
                "lon" => raw["longitude"],
            }) as Dictionary;

        var h = raw["hourly"] as Dictionary;
        out["om"] = [
            h["time"],
            h["temperature_2m"],
            h["relative_humidity_2m"],
            h["dew_point_2m"],
            h["precipitation_probability"],
            h["rain"],
            h["showers"],
            h["snowfall"],
            h["weather_code"],
            h["pressure_msl"],
            h["cloud_cover"],
            h["sunshine_duration"],
            h["wind_speed_10m"],
            h["wind_direction_10m"],
            h["wind_gusts_10m"],
            h["uv_index"],
        ];

        var m = raw["minutely_15"];
        if (m != null && m instanceof Lang.Dictionary) {
            var md = m as Dictionary;
            var mRain = md["rain"] as Array?;
            var mShowers = md["showers"] as Array?;
            if (hasNonZeroPrecip(mRain) || hasNonZeroPrecip(mShowers)) {
                out["m15"] = [md["time"], mRain, mShowers];
            }
        }
        return out;
    }

    function hasNonZeroPrecip(arr as Array?) as Boolean {
        if (arr == null) {
            return false;
        }
        for (var i = 0; i < arr.size(); i++) {
            var v = arr[i];
            if (
                v != null &&
                (v instanceof Lang.Float ||
                    v instanceof Lang.Number ||
                    v instanceof Lang.Double) &&
                (v as Numeric).toFloat() > 0.0f
            ) {
                return true;
            }
        }
        return false;
    }

    function replaceCommaWithDot(str as String?) as String {
        if (str == null) {
            return "";
        }
        var chars = (str as String).toCharArray();
        var result = "";
        for (var i = 0; i < chars.size(); i++) {
            if (chars[i] == ',') {
                result += ".";
            } else {
                result += chars[i];
            }
        }
        return result;
    }

    function handleOWM() as Number {
        try {
            var ws = Storage.getValue("weatherDataSource");
            if (ws != null && ws instanceof Number) {
                if (ws == wsGarminOnly) {
                    debugInfo("OWM disabled - wsGarminOnly");
                    Background.exit(0);
                    return 0;
                }
            }

            var location = Storage.getValue("latest_latlng");
            var apiKey = Storage.getValue("openWeatherAPIKey");
            var apiVersion = "2.5";
            var apiV = Storage.getValue("openWeatherAPIVersion");
            if (apiV != null && apiV instanceof Number) {
                if (apiV == owmOneCall30) {
                    apiVersion = "3.0";
                }
            }
            var proxyUrl = Storage.getValue("openWeatherProxy");
            var proxyApiKey = Storage.getValue("openWeatherProxyAPIKey");
            var maxhours = Storage.getValue("openWeatherMaxHours");
            var minutely = Storage.getValue("openWeatherMinutely");
            var testScenario = Storage.getValue("testScenario");

            debugInfo(
                Lang.format(
                    "Proxyurl[$1$] location [$2$] apiKey[$3$] apiVersion[$4$] maxhours[$5$] openWeatherMinutely[$6$] testScenario[$7$] openWeatherAlerts[$8$]",
                    [
                        proxyUrl,
                        location,
                        "****",
                        apiVersion,
                        maxhours,
                        minutely,
                        testScenario,
                        true,
                    ]
                )
            );

            if (testScenario == null) {
                testScenario = 0;
            } else if ((testScenario as Number) > 0) {
                // Reset so next request will be normal, unless user sets it again
                Storage.setValue("testScenario", 0);
            }
            // No apikey needed for test scenarios
            var doApiKeyCheck = (testScenario as Number) == 0;

            if (apiKey == null) {
                apiKey = "";
            }
            if (proxyUrl == null) {
                proxyUrl = "";
            }
            if (proxyApiKey == null) {
                proxyApiKey = "";
            }

            if (location == null) {
                return CustomErrors.ERROR_BG_NO_POSITION;
            }
            if (doApiKeyCheck && (apiKey as String).length() == 0) {
                return CustomErrors.ERROR_BG_NO_API_KEY;
            }
            if ((proxyUrl as String).length() == 0) {
                return CustomErrors.ERROR_BG_NO_PROXY;
            }
            if (maxhours == null) {
                maxhours = 8;
            }
            if (minutely == null) {
                minutely = true;
            }

            var lat = (location as Array)[0] as Double;
            var lon = (location as Array)[1] as Double;
            if (
                (lat >= 179.99 || lat <= -179.99) &&
                (lon >= 179.99 || lon <= -179.99)
            ) {
                debugInfo(
                    "Invalid location lat[" +
                        lat +
                        "] lon[" +
                        lon +
                        "] exit background service"
                );
                return CustomErrors.ERROR_BG_NO_POSITION;
            }

            var params =
                ({
                    "proxy" => "2.0",
                    "version" => apiVersion as String,
                    "lat" => lat,
                    "lon" => lon,
                    "alerts" => true as Boolean,
                    "maxhours" => maxhours as Number,
                    "minutely" => minutely as Boolean,
                    "testScenario" => testScenario as Number,
                    "appid" => apiKey as String,
                }) as Lang.Dictionary<Lang.Object, Lang.Object>;
            requestOWMData(proxyUrl as String, proxyApiKey as String, params);
            return 0;
        } catch (ex) {
            debugInfo(ex.getErrorMessage());
            ex.printStackTrace();
            return CustomErrors.ERROR_BG_EXCEPTION;
        }
    }

    function requestOWMData(
        proxy as String,
        proxyApiKey as String,
        params as Lang.Dictionary<Lang.Object, Lang.Object>
    ) as Void {
        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => {
                "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON,
                "Accept" => "application/json",
                "Authorization" => proxyApiKey,
            },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON,
        };
        var responseCallBack = method(:onReceiveWeatherResponse);

        // API DOC: https://openweathermap.org/api/one-call-api
        // OWM json is too big for connect IQ background app, so proxy needed to minify the json
        var url = proxy;
        Communications.makeWebRequest(url, params, options, responseCallBack);
        debugInfo("OWM request sent");
    }

    function onReceiveWeatherResponse(
        responseCode as Lang.Number,
        data as Lang.Dictionary or Null or Lang.String
    ) as Void {
        try {
            debugInfo("onReceiveWeatherResponse responseCode " + responseCode);
            //System.println(data);
            checkMemory();

            if (
                responseCode == 200 &&
                data != null &&
                data instanceof Lang.Dictionary
            ) {
                var rawData = data as Dictionary;
                if (
                    rawData.hasKey("hourly") &&
                    rawData["hourly"] instanceof Lang.Dictionary
                ) {
                    data = compactOpenMeteoData(rawData);
                    rawData = null;
                }
                checkMemory();
                debugInfo(
                    "Weather data received successfully, exiting background with data"
                );
                // System.println("Compacted Data:");
                // System.println(data);

                Background.exit(data as Application.PropertyValueType);
            } else {
                debugInfo(
                    "Failed to receive weather data, exiting background with error code " +
                        responseCode
                );
                Background.exit(responseCode);
            }
        } catch (ex instanceof Background.ExitDataSizeLimitException) {
            debugInfo(ex.getErrorMessage());
            ex.printStackTrace();
            Background.exit(CustomErrors.ERROR_BG_EXIT_DATA_SIZE_LIMIT);
        } catch (ex) {
            debugInfo(ex.getErrorMessage());
            ex.printStackTrace();
            Background.exit(CustomErrors.ERROR_BG_EXCEPTION);
        }
    }

    function debugInfo(info) as Void {
        var clockTime = System.getClockTime();

        var timeString = Lang.format("$1$:$2$:$3$ - background - $4$", [
            clockTime.hour.format("%02d"),
            clockTime.min.format("%02d"),
            clockTime.sec.format("%02d"),
            info,
        ]);

        System.println(timeString);
    }

    function checkMemory() {
        var stats = System.getSystemStats();

        // SystemStats returns bytes, so dividing by 1024 converts it to Kilobytes (KB)
        debugInfo("Used Memory: " + stats.usedMemory / 1024 + " KB");
        debugInfo("Free Memory: " + stats.freeMemory / 1024 + " KB");
        debugInfo("Total Memory: " + stats.totalMemory / 1024 + " KB");
    }
}
