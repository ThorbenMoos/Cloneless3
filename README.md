# Cloneless3
Cloneless3 is the third in a series of tamper-resistant cryptographic open-source silicon designs, following its predecessors [Cloneless1](https://github.com/ThorbenMoos/Cloneless1) and [Cloneless2](https://github.com/ThorbenMoos/Cloneless2). It is implemented using GlobalFoundries' 180nm open-source PDK [GF180MCU](https://gf180mcu-pdk.readthedocs.io/en/latest), the [wafer.space](https://wafer.space) [project template](https://github.com/wafer-space/gf180mcu-project-template) and is being manufactured via [wafer.space GF180MCU Run 3](https://www.crowdsupply.com/wafer-space/gf180mcu-run-3). The Cloneless3 ASIC has been designed using the [librelane](https://librelane.readthedocs.io/en/latest) EDA tool flow and can be fully and easily reproduced from the sources and scripts provided in this repository.

## (Re-)Producing the Chip Design
After cloning the repository (```git clone https://github.com/ThorbenMoos/Cloneless3```) and performing a short environment setup, (re-)producing the entire chip design with all its intermediate stages and files should be as easy as a single call to the Makefile. To have that work, make sure to install [ghdl](https://github.com/ghdl/ghdl), the build-essential package and librelane. On Ubuntu Server 26.04 LTS the following commands have been tested for installing these utilities:

```
sudo apt update
sudo apt install -y ghdl
sudo apt install -y build-essential
curl --proto '=https' --tlsv1.2 -fsSL https://artifacts.nixos.org/nix-installer | sh -s -- install --no-confirm --extra-conf "
    extra-substituters = https://nix-cache.fossi-foundation.org
    extra-trusted-public-keys = nix-cache.fossi-foundation.org:3+K59iFwXqKsL7BNu6Guy0v+uTlwsxYQxjspXzqLYQs=
    extra-experimental-features = nix-command flakes
"
. /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
```

Once these steps are completed, ```nix-shell``` can be opened in the main directory of this repository. Inside the shell simply call ```make all``` and wait for the result.

## Acknowledgement
This work has been supported by [Sureshot Labs](https://www.sureshotlabs.io).