# Experimental idle power saving

This branch is independent of the contactor-powered EV meter fix. Build from the SmartEVSE-3 directory with `pio run -e low-power-idle`. The normal `release` build has no idle-power changes enabled.

## Implemented

After 60 continuous seconds in State A with CP at 12 V, CP enabled, both contactor commands off, no errors and the display backlight timer expired, the opt-in firmware reduces a 240 MHz CPU to 160 MHz and enables minimum Wi-Fi modem sleep if it was previously disabled. Existing network, watchdog, control pilot, LCD/backlight, temperature, RCM, Modbus and charging logic remain active. The original CPU and changed Wi-Fi setting are restored when eligibility ends (checked in the main loop every 100 ms when it is running). Standalone only; load balancing, OCPP, Wi-Fi provisioning, CP override, update and reboot activity exclude idle mode.

## Display and LED idle behaviour

The existing 120-second backlight timeout is unchanged. After the additional 60-second idle qualification, the LCD task puts the ST7565 into its power-save mode (0xAE then 0xA5), stops display refreshes and turns off the RGB status LED only during fault-free unplugged idle. The same driver works through the direct SPI path and the Ethernet/LCD bridge; both need bench validation. Any button press resets the backlight timer even with LCD lock enabled; the existing menu lock is unchanged. A detected vehicle, fault, button or other loss of eligibility exits display sleep (0xA4 then 0xAF), restores the backlight and refreshes the screen. The LED resumes its ordinary status and fault indications. The web LCD preview may show the last frame during sleep; use a button or the backlight API to refresh it. The LCD controller is in power-save mode, not physically disconnected from its supply.

This is not deep sleep. Wi-Fi can already use minimum modem sleep by default; measure whole-device power to establish actual savings. CPU clock switching is experimental: APB remains at 80 MHz at 160/240 MHz, but ISR latency and timing must still be measured. A blocking main-loop operation can delay restoring the CPU clock. Do not deploy before bench testing.

## True deep sleep follow-up (not implemented)

- Keep static +12 V CP available with GPIO19 retained, GPIO15 low and both contactor outputs GPIO32/27 safely low. Verify all levels on the actual board throughout sleep, reset and GPIO hold release.
- Use ESP32 ULP ADC1 channel 3 (GPIO39) to sample the pilot every 100–250 ms, using calibrated raw thresholds derived from the existing Pilot() 3055 mV boundary; debounce plug detection and wake on unexpected pilot values.
- Validate RCM behavior, temperature supervision and wake on relevant faults/buttons; preserve lock outputs and fail-safe behavior. Do not sleep with an EV attached, pending operations, active faults, load balancing or OCPP.
- Deep sleep disconnects Wi-Fi/API/MQTT. After waking, require a fresh valid mains current sample before Smart/Solar charging; do not rely on the startup watchdog grace interval.
- Validate the ULP build/link configuration and physical CP, contactor and wake signals before introducing any sleep entry code.

## Bench validation checklist

1. Build normal release and low-power-idle environments. Compare standby watts at the AC input.
2. Keep API mains updates running while idle. Verify MQTT, HTTP, watchdogs, scheduling and Wi-Fi reconnect/provisioning.
3. Confirm no change to CP waveform or contactor commands with an oscilloscope; plug/unplug repeatedly, including during CPU clock transitions.
4. Verify State B/C, phase switching, controlled stop, RCM/temperature faults and API mains timeout responses.
5. Check clock restore, fault/status indications, display/button response, OTA and long-running stability. Confirm no idle entry for connected cars or excluded operating modes.
6. Check actual LCD power-save current on both display interfaces, wake by each button with lock on and off, wake on plug-in with MQTT access denied, and visible RCM/temperature/communications faults during idle. Confirm LCD refresh stops while asleep and resumes with a fresh frame.
