# Experimental idle power saving

This combined branch includes the contactor-powered RS485 EV meter fix as well as the experimental idle power-saving changes. Build from the SmartEVSE-3 directory with `pio run -e low-power-idle`. The normal `release` build has no idle-power changes enabled. See [Docker build instructions](docker-build.md) for a containerized build of both fixes.

## Implemented

After 60 continuous seconds in State A with CP at 12 V, CP enabled, both contactor commands off, no errors and the display backlight timer expired, the opt-in firmware reduces a 240 MHz CPU to 160 MHz and enables minimum Wi-Fi modem sleep if it was previously disabled. Existing network, watchdog, control pilot, LCD/backlight, temperature, RCM, Modbus and charging logic remain active. The original CPU and changed Wi-Fi setting are restored when eligibility ends (checked in the main loop every 100 ms when it is running). Standalone only; load balancing, OCPP, Wi-Fi provisioning, CP override, update and reboot activity exclude idle mode.

## Ethernet boot power saving

On EtherLCD-equipped controllers, the low-power-idle build powers up the CH390D PHY and checks its negotiated link for up to five seconds (plus 250 ms settling) before installing the Ethernet driver. If no link is seen and the PHY power-down register readback succeeds, the firmware masks Ethernet interrupts, disables MAC reception, and powers down the PHY using GPR.PHYPD (CH390DS1 section 5.19). No Ethernet driver, receive task or DHCP interface is created. The SPI bus, chip-select configuration, EthPresent flag, CH32V003 LCD/button interface and display remain operational.

WiFi station mode is selected at boot if WiFi was disabled in settings; an existing provisioning portal selection is preserved. Valid WiFi credentials are required for MQTT/API connectivity. The setting is changed in RAM, not explicitly saved at boot (subsequent normal settings saves may persist it). With no negotiated link, a connected cable to an unpowered or slow switch is indistinguishable from an unplugged cable. The PHY stays asleep until reboot; plug in the cable and reboot to restore Ethernet. If the boot probe or power-down readback fails, normal Ethernet initialization is attempted instead. With a link at boot, existing Ethernet priority over WiFi is unchanged. The release environment retains the original Ethernet behaviour.

The status API exposes `eth.disabled_at_boot` in the experimental build. This is PHY sleep, not physical supply disconnection; measure power savings on the actual add-on. Verify cold boot and ESP32-only reboot with a working link, no cable, slow switch, WiFi credentials, LCD and button operation, and MQTT/API connectivity.

## Remote power-saving diagnostics

The experimental firmware exposes a read-only `power_saving` object through `GET /settings`:
```json
{
  "power_saving": {
    "cpu_frequency_mhz": 160,
    "lcd_sleeping": true,
    "idle_active": true,
    "mains_meter_suspended": true,
    "mains_meter_fresh": false,
    "rs485_suspended": true,
    "rs485_precharge_ready": true
  }
}
```
`cpu_frequency_mhz` is read from the ESP32 CPU clock API, not inferred from the idle request. `lcd_sleeping` reports the LCD driver's commanded sleep state, not measured display current. `idle_active` reports the qualified idle-power request; the actual CPU frequency may differ if a clock transition fails. The display can be asleep independently of this request, for example during charging or while waiting for solar surplus. Polling this endpoint does not reset the LCD backlight timer or change idle eligibility, but frequent network traffic can reduce WiFi power savings.

The example assumes the optional RS485 saving is enabled and no wired mains or circuit meter is required before charging. If wired precharge inputs are suspended, `rs485_precharge_ready` is false until valid new measurements arrive.

Example: `curl -fsS http://CHARGER_IP/settings | jq '{power_saving, eth, backlight, rs485_idle_save: .settings.rs485_idle_save}'`.

## API mains meter idle suspension

For standalone chargers (LoadBl=0) using an API mains meter and the default ESP-MQTT backend, with OCPP disabled, a valid unplugged State A suspends the local mains-meter watchdog and unsubscribes only from `/Set/MainsMeter`. Other supported command topics remain subscribed. The local MQTT connection and status publishing remain active. The main loop retries subscription requests that cannot be enqueued and reconstructs the subscription set after reconnect; a subscription request is not a broker acknowledgement.

On vehicle connection, the mains topic is subscribed again, old freshness is invalidated and the normal 11-second watchdog grace window starts. Smart/Solar cannot enter State B or C until a valid new reading arrives; the existing watchdog resumes and stops charging on loss of data. Retained MQTT readings are rejected for this configuration, including on reconnect. A live, non-retained message is assumed to contain a current measurement (the protocol contains no source timestamp). A valid HTTP POST /currents can also establish freshness while connected; HTTP stays available when unplugged, but an unplugged reading cannot authorize the next session. Normal mode retains its existing mains-independent charging behaviour. Load-balanced chargers, OCPP and the alternate Mongoose MQTT backend retain the existing watchdog and do not suspend meter updates.

`mains_meter_suspended` reports the local suspension decision, not a broker subscription acknowledgement. `mains_meter_fresh` means a valid sample accepted in the current active generation within the communication timeout, and is false when suspended or this optimization is not applicable. A genuine communication fault is not cleared by the grace timer; valid data is required. The CPU target stays at 160 MHz.

Bench tests: verify topic unsubscribe/resubscribe at broker, plug-in without a sample (contactors stay open in Smart/Solar), retained-only and invalid readings (no charge), valid live sample (normal start), unplug/replug, loss of readings during charging (normal watchdog stop), reconnect and mode changes. Check HTTP fallback, load balancing, ordinary control topics and solar-wait operation. Monitor the API fields and actual mains data traffic.

## Optional RS485 idle power saving

Enable **RS485 idle power saving** in the web interface's System settings while unplugged, or use `curl -fsS -X POST 'http://CHARGER_IP/settings?rs485_idle_save=1'`. The toggle has a hover explanation and visible short help for touch devices. The setting is stored in NVS and defaults to off for compatibility. Set it to 0 to restore the previous polling behaviour. It is effective only on standalone chargers with OCPP disabled.

- If a mains **or circuit** meter uses RS485, suppress traffic and the respective watchdog while genuinely unplugged. Resume when the vehicle connects, including while waiting for solar. Require a fresh valid wired current sample from each configured wired precharge meter before Smart/Solar charging; allow 500 ms for the previous RTU transaction to drain. Normal mode retains existing mains-independent behaviour.
- If neither mains nor circuit meter needs RS485 (API, HomeWizard or disabled), suppress RS485 traffic until contactor 1 is commanded closed. The existing downstream EV meter five-second startup delay remains. Current regulation and network meter inputs continue while waiting for solar.
- Load balancing and OCPP are excluded; their bus remains available. A controlled stop keeps the bus available until the contactor opens.

This change suppresses Modbus transmission and meter requests; the shared UART, eModbus worker and transceiver power supply remain initialized. Physical transceiver power-off is not implemented. The API reports `settings.rs485_idle_save`, `power_saving.rs485_suspended` (traffic suppression, not supply state) and `power_saving.rs485_precharge_ready` (all required wired inputs are fresh, or none required). Verify bus traffic, fresh-data interlock, unplug/replug, network meter solar waiting, contactor transitions and load balancing before deployment.

## Display and LED idle behaviour

The LCD has an independent 120-second inactivity timeout, including with a vehicle connected, charging or waiting for power. When the backlight expires, the LCD task puts the ST7565 into power-save mode (0xAE then 0xA5) and stops refreshes. Ordinary plug-in, charging, mode and contactor transitions do not wake it. The RGB status LED is off only during the separate fault-free unplugged CPU idle mode; charging and fault indications remain active. Any button press resets the display timer even with LCD lock enabled; the existing menu lock is unchanged. Real faults (not LESS_6A waiting for power), a button, backlight API request or a UI operation requiring visibility wake the LCD. OCPP and modem UI and CP overrides are excluded from display sleep. LCD reset requests during sleep are deferred until wake, with the original 200 ms transient settling interval checked without blocking. Both direct SPI and Ethernet/LCD bridge paths need bench validation. The web LCD preview may show the last frame during sleep. The LCD controller is in power-save mode, not physically disconnected from its supply.

This is not deep sleep. Wi-Fi can already use minimum modem sleep by default; measure whole-device power to establish actual savings. CPU clock switching is experimental: APB remains at 80 MHz at 160/240 MHz, but ISR latency and timing must still be measured. A blocking main-loop operation can delay restoring the CPU clock. Do not deploy before bench testing.

## True deep sleep follow-up (not implemented)

- Keep static +12 V CP available with GPIO19 retained, GPIO15 low and both contactor outputs GPIO32/27 safely low. Verify all levels on the actual board throughout sleep, reset and GPIO hold release.
- Use ESP32 ULP ADC1 channel 3 (GPIO39) to sample the pilot every 100–250 ms, using calibrated raw thresholds derived from the existing Pilot() 3055 mV boundary; debounce plug detection and wake on unexpected pilot values.
- Validate RCM behavior, temperature supervision and wake on relevant faults/buttons; preserve lock outputs and fail-safe behavior. Do not sleep with an EV attached, pending operations, active faults, load balancing or OCPP.
- Deep sleep disconnects Wi-Fi/API/MQTT. After waking, require a fresh valid mains current sample before Smart/Solar charging; do not rely on the startup watchdog grace interval.
- Validate the ULP build/link configuration and physical CP, contactor and wake signals before introducing any sleep entry code.

## Bench validation checklist

1. Build normal release and low-power-idle environments. Compare standby watts at the AC input.
2. Keep the external API mains publisher running while idle; verify the charger unsubscribes only from its mains topic in the supported configuration, resumes on plug-in, and rejects stale/retained readings for charging. Verify MQTT, HTTP, watchdogs, scheduling and Wi-Fi reconnect/provisioning.
3. Confirm no change to CP waveform or contactor commands with an oscilloscope; plug/unplug repeatedly, including during CPU clock transitions.
4. Verify State B/C, phase switching, controlled stop, RCM/temperature faults and API mains timeout responses.
5. Check clock restore, fault/status indications, display/button response, OTA and long-running stability. Confirm no idle entry for connected cars or excluded operating modes.
6. Check actual LCD power-save current on both display interfaces, wake by each button with lock on and off, stay asleep on plug-in and charging transitions (including MQTT access denied), time out during a long charge, and show RCM/temperature/communications faults during idle or charging. Confirm LCD refresh stops while asleep and resumes with a fresh frame.
