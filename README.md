SmartEVSE v3
=========

Smart Electric Vehicle Charge Controller

![Image of SmartEVSE](/pictures/SmartEVSEv3.png)

# What is it?

It's an open source EVSE (Electric Vehicle Supply Equipment). It supports 1-3 phase charging, fixed charging cable or charging socket. Locking actuator support (5 different types). And it can directly drive a mains contactor for supplying power to the EV. It features a display from which all module parameters can be configured.<br>
Up to 8 modules can be connected together to charge up to eight EV's from one mains connection without overloading it.<br>
The mains connection can be monitored by the (optional) sensorbox or a modbus kWh meter. This allows smart charging.
Communication between the SmartEVSE(s) / Sensorbox or kWh meters is done over RS485(modbus).


# Features

- Works with all EV's or plugin hybrids.
- Measures the current consumption of other appliances, and automatically lowers or increases the charging current to the EV. (sensorbox required)
- The power sharing feature let's you connect up to 8 SmartEVSE's to one mains supply.
- Two switched 230VAC outputs, for contactors. Switch between 1 or 3 phase charging.
- Powered RS485 communication bus for sensorbox / Modbus kWh Meters.
- Can be used with fixed cable, or socket and charging cable.
- Automatically selects current capacity of the connected cable (13/16/32A)
- Locking actuator support, locks the charging cable in the socket.
- RFID reader support, restrict the use of the charging station to max 100 RFID cards.
- An optional modbus or networked kWh meter will measure power and energy, and display this on the LCD.
- Built-in temperature sensor.
- RGB led output for status information while charging.
- All module parameters can be configured using the display and buttons.
- WiFi status page.
- Firmware upgradable through USB-C port or through the built in webserver.
- MQTT API for communication with external software (e.g. HomeAssistant)
- REST API
- Remote control with Smartphone App 
- Rudimentary support for home batteries
- Supports delayed charging
- OCPP 1.6j support
- Operating voltage: 110-240 Vac
- Dimensions (W x D x H):  52 x 91 x 58 mm (width: 3 DIN modules)

# New in the combined low-power firmware

This fork's [combined branch](https://github.com/KrustyCoder/SmartEVSE-3/tree/feature/idle-power-and-ev-meter-fix) adds a contactor-powered EV meter fix and experimental standby optimizations for SmartEVSE v3. The Docker build defaults to the `low-power-idle` environment; `release` includes the EV meter fix without the additional power-saving features.

| Feature | Behaviour |
| --- | --- |
| Contactor-powered RS485 EV meter | Suspend local EV meter requests and its watchdog while contactor 1 is off; wait five seconds after closing before polling. Intended for a meter supplied downstream of contactor 1. |
| CPU and Wi-Fi idle | After 60 seconds of eligible unplugged idle with the backlight expired, reduce a 240 MHz CPU to 160 MHz and enable minimum Wi-Fi modem sleep if previously disabled. Restore the original settings on activity. MQTT, HTTP and safety monitoring continue. |
| LCD power saving | Put the LCD controller into sleep after inactivity, including during charging and solar-surplus waiting. Buttons, faults and relevant UI operations wake it. The RGB LED is off during fault-free unplugged CPU idle, not during charging. |
| Ethernet boot power saving | On EtherLCD hardware, put the CH390D PHY to sleep if no negotiated link is detected at boot. Use Wi-Fi; reboot with a working cable/link to restore Ethernet. |
| API mains-meter MQTT suspension | For standalone ESP-MQTT installations with an API mains meter and OCPP disabled, unsubscribe from the mains topic while unplugged, keep other control topics available, and require a fresh valid reading before Smart/Solar charging resumes. |
| Optional RS485 idle power saving | Enable in **System → RS485 idle power saving**. Wired mains or circuit meters resume on vehicle connection; with only network/disabled mains and circuit meters, RS485 traffic resumes when contactor 1 closes. Includes hover help and a persistent setting. Defaults to off. |

The optional RS485 setting suspends traffic, not the physical transceiver supply. Load balancing and OCPP are excluded from the optional RS485 and API mains-meter suspension. CPU idle also requires standalone operation and excludes OCPP. These changes do not implement ESP32 deep sleep or guarantee a particular energy saving. The contactor-powered EV meter fix assumes the stated wiring, including in the `release` build.

## Build the combined firmware

See the [step-by-step Docker build guide](docs/docker-build.md) for cloning the branch, prerequisites, compile logs, build options, artifact verification and firmware update instructions.

```sh
git clone --branch feature/idle-power-and-ev-meter-fix https://github.com/KrustyCoder/SmartEVSE-3.git
cd SmartEVSE-3
docker buildx build --platform linux/amd64 --progress=plain --output type=local,dest=./dist/low-power-idle .
```

The unsigned application firmware is exported to `dist/low-power-idle/firmware.bin`.

## Monitor power saving

```sh
curl -fsS http://CHARGER_IP/settings | jq '{power_saving, eth, backlight, rs485_idle_save: .settings.rs485_idle_save}'
```

The experimental API exposes CPU frequency, LCD sleep, CPU idle request, API mains-meter suspension/freshness, RS485 traffic suspension and precharge readiness, plus Ethernet boot PHY status. The [power-saving documentation](docs/idle-power-saving.md) explains the fields, setting, limitations and bench tests.

**Experimental firmware:** an earlier combined revision compiled successfully; the current feature set still needs a successful rebuild and controlled hardware validation. Do not rely on it for unattended charging until the applicable tests pass. Keep known-good firmware available for rollback.

# Privacy first

- SmartEVSE will work perfectly fine without a internet connection.
- The controller does not collect or store usage statistics. Your data remains yours.
- No vendor lock-in. History has shown this can result in non-functional EV chargers.
- Open Source Firmware. Fork it, modify it, contribute to make it even better.

# Connecting the SmartEVSE to WiFi

For connecting your device to your WiFi, follow the detailed instructions
on the [Configuration page](docs/configuration.md#wifi) page, WIFI section.

# Updating Firmware

Connect the SmartEVSE controller to your WiFi network (using the menu of the SmartEVSE), and then browse to http://IPaddress/update where IPaddress is the IP which is shown on the display.
You can also use http://smartevse-xxxx.local/update where xxxx is the serial nr of your controller.<br>
Here you can select the firmware.bin and press update to update the firmware.<br>
After updating the firmware, you can access the status page again using the normal url: http://smartevse-xxxx.local  (replace xxxx with the serial nr of your controller)<br>

# Documentation

[Hardware installation](docs/installation.md)<br>
[Configuration](docs/configuration.md)<br>
[Operation](docs/operation.md)<br>
[Building and Flashing the firmware](docs/building_flashing.md)<br>
[Docker build guide for the combined branch](docs/docker-build.md)<br>
[Low-power features, API and bench tests](docs/idle-power-saving.md)<br>

# SmartEVSE App

The SmartEVSE-app can be found [here](https://github.com/SmartEVSE/SmartEVSE-app) or on Google Play
