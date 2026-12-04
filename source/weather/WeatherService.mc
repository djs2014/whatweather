import Toybox.Lang;
import Toybox.System;

(:background)
enum WeatherSource {
  wsGarminFirst = 0,
  wsOWMFirst = 1,
  wsGarminOnly = 2,
  wsOWMOnly = 3,
  wsOpenMeteoFirst = 4,
  wsOpenMeteoOnly = 5,
  wsGarminFirstOM = 6,
}

const WS_COUNT as Number = 7;

(:background)
enum apiVersion {
  owmOneCall25 = 0,
  owmOneCall30 = 1,
}
