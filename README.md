# Talor

Talor pairs an Omi Consumer CV1 voice pendant with a Mac. Start a session to see a live English transcript. Finish it to get a short summary. Speech recognition and summarization run locally.

## Mac app

The Apple silicon build supports macOS 14 and later. Build with Apple's Command Line Tools, CMake, Python 3, Git and an internet connection for the first build. The script pins the inference dependencies, verifies the summary model checksum and creates a locally signed app.

```sh
./desktop/macos/Talor/build.sh
open desktop/macos/Talor/.build/Talor.app
```

Select **Pendant**, click **Start session**, and choose the nearby device. Talor discovers the Omi audio service by UUID, so both stock Omi names and Talor names work. The device must be powered and available to the Mac. **Mac microphone** uses the same local recognition and summary pipeline. macOS requests access when you start using that input.

Live text arrives in short phrases. **Finish** processes the last phrase and opens the summary. Talor bundles Whisper tiny.en for transcription and Qwen2.5-1.5B-Instruct for summaries. Both run on CPU. The latest transcript and summary are saved in `~/Library/Application Support/Talor/session.json`. A new recording replaces that session. Audio is processed in memory. The built app runs offline.

## Consumer CV1 firmware

Talor targets the nRF5340 application core and retains Omi's audio service, codec ID 21, 16 kHz mono microphone input and 20 ms Opus frames. The Talor profile sets the Bluetooth name and device information and disables offline SD recording and haptics. The signed application version is 3.0.26 and the Bluetooth firmware revision is 3.0.26+talor.2. A previously saved custom Bluetooth name takes precedence over the default.

A soft green LED indicates an unmuted, subscribed audio stream with sufficient BLE MTU. A new connection shows blue for one status tick if audio has not started. Active charging shows amber when the stream is idle. Idle and charge-complete are dark. The saved brightness scales all three colors. The main loop updates normal status about once a second. Recovery, shutdown and dock-wake indications retain their upstream behavior.

Follow the [upstream CV1 build guide](omi/firmware/omi/BUILD.md) to prepare the pinned NCS 2.9.0 SDK and matching west environment, then run the Talor build from the repository root. Use a scratch path outside this checkout.

```sh
TALOR_NCS_DIR=/path/to/ncs/v2.9.0 ./omi/firmware/omi/build-talor.sh /tmp/talor-fw "$PWD/out"
```

The output is an application-only development OTA for a compatible CV1 bootloader and version floor. The Mac app also works with compatible stock firmware. The bootloader, network core and J-Link recovery procedure are documented in the [CV1 bootloader guide](omi/firmware/docs/cv1-bootloader.md).

## Chip antenna for the jewelry core

The published v1.2 mainboard routes the shared RF feed to PP1 (`RF_COM`). Its circuit includes the U3 diplexer and U10 RF switch. A spring contact couples the stock board to the case. The firmware's RF-switch control is part of that radio circuit. Installing this firmware leaves the stock board's physical RF path in place. [Consumer schematic](omi/hardware/consumer/electrical/mainboard/schematic.pdf) · [Consumer BOM](omi/hardware/consumer/bom/omi-bom.csv)

For the tapered jewelry design, the proposed Bluetooth radiator is a Johanson **2450AT18A0100001E** ceramic chip antenna in the exposed polymer tip. Its supplier specifies 2.4–2.5 GHz, a 3.2 × 1.6 mm package outline and PCB corner placement. Route the RF feed to a matched antenna footprint on a revised PCB or dedicated RF carrier, eliminating the parallel PP1/case branch. Retain the rear charging contacts. Use the manufacturer's layer clearances and mounting pattern, then tune the matching network on the assembled pendant. This part is a Bluetooth-only design candidate. The original board's 5 GHz function would require a different RF design. [Johanson datasheet](https://www.johansontechnology.com/docs/3827/Antenna-2450AT18A0100001E-Rev4.0.pdf)

The handoff's 3.6 mm exposed tip is a CAD dimension. Final antenna clearance, matching values and usable on-body range need measurement with the actual PCB, battery, chain and metal setting. The fork includes the original Omi hardware reference and this integration proposal. A routed and measured Talor antenna board is still outstanding.

## Verification

```sh
./desktop/macos/Talor/Tests/run.sh
make -C omi/firmware/tests test
python3 omi/firmware/scripts/check_cv1_mtu.py omi/firmware/omi/src/lib/core/transport.c
```

The Mac audio test encodes spoken English into CV1-size Opus frames, fragments the frames into BLE notifications, reassembles and decodes them, and checks the recognized words. The firmware tests cover packet boundaries, retained state, shutdown, battery handling and OTA packaging. Physical BLE streaming, OTA installation and on-body RF testing require a powered pendant.

Talor is based on [BasedHardware/omi](https://github.com/BasedHardware/omi). The upstream license and original source history are included.
