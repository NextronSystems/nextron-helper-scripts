# THOR Thunderstorm Helper Scripts

This folder contains scripts to install and update THOR Thunderstorm as a service on Linux. For the Thunderstorm collectors, refer to the [Thunderstorm Collector repository](https://github.com/NextronSystems/thunderstorm-collector).

The scripts in this folder are for THOR 11. For THOR 10.7, use the scripts in the [thor10](thor10) folder. Each script stops with an error message if `/opt/nextron/thunderstorm` contains a different THOR version.

| THOR version | Installer | Updater |
| ------------ | --------- | ------- |
| THOR 11 | [thunderstorm-installer.sh](thunderstorm-installer.sh) | [thunderstorm-update.sh](thunderstorm-update.sh) |
| THOR 10.7 | [thor10/thunderstorm-installer.sh](thor10/thunderstorm-installer.sh) | [thor10/thunderstorm-update.sh](thor10/thunderstorm-update.sh) |

## Thunderstorm Installer

The installer installs THOR Thunderstorm as a systemd service. It also has an `uninstall` function that removes all components after a test period.

You must have a [THOR Thunderstorm license](https://www.nextron-systems.com/thor-thunderstorm/).

### Requirements

- Linux with systemd on x86_64 or aarch64
- bash
- wget
- unzip

To install the tools, enter one of these commands:

```bash
sudo apt install wget unzip
```

```bash
sudo yum install wget unzip
```

### Installation

1. Put the license file (`*.lic`) in the current working directory.
2. Download the installer:

   ```bash
   wget https://raw.githubusercontent.com/NextronSystems/nextron-helper-scripts/master/thunderstorm/thunderstorm-installer.sh
   chmod +x thunderstorm-installer.sh
   ```

3. Start the installer:

   ```bash
   sudo ./thunderstorm-installer.sh
   ```

To install without a confirmation prompt, enter:

```bash
sudo ./thunderstorm-installer.sh auto
```

To remove Thunderstorm, enter:

```bash
sudo ./thunderstorm-installer.sh uninstall
```

The uninstall function keeps the scan results in `/var/log/thunderstorm`, so that you do not lose them by accident. It also keeps the service user `thunderstorm`, because the scan results belong to this user. To remove both, enter:

```bash
sudo rm -rf /var/log/thunderstorm
sudo userdel thunderstorm
```

For more information, refer to the [THOR Thunderstorm Setup Guide](https://thor-thunderstorm-setup-guide.nextron-systems.com/en/latest/).

### Components

| Component | Path |
| --------- | ---- |
| Service | `thor-thunderstorm` |
| Configuration (Thunderstorm and THOR flags) | `/etc/thunderstorm/thunderstorm.conf` |
| THOR, signatures, and license | `/opt/nextron/thunderstorm` |
| Uploaded samples and queue | `/var/lib/thunderstorm` |
| Scan results | `/var/log/thunderstorm` |
| Service log | `journalctl -u thor-thunderstorm` |

By default, the service listens on port 8080 on all network interfaces. After you change the configuration, restart the service:

```bash
sudo systemctl restart thor-thunderstorm
```

If you start the installer again, it keeps your configuration and the THOR configuration in `/opt/nextron/thunderstorm/config`.

### Change from THOR 10.7 to THOR 11

THOR 11 does not use `/etc/thunderstorm/thunderstorm.yml`. The flags of Thunderstorm are different in THOR 11.

1. Make a copy of `/etc/thunderstorm/thunderstorm.yml`.
2. Remove THOR 10.7 with the THOR 10.7 installer:

   ```bash
   sudo ./thor10/thunderstorm-installer.sh uninstall
   ```

3. Install THOR 11 with the THOR 11 installer.
4. Put your settings into `/etc/thunderstorm/thunderstorm.conf`.

## Thunderstorm Updater

The installer installs the updater as `/usr/local/sbin/thunderstorm-update`.

With THOR 11, Thunderstorm updates the signatures automatically at intervals of 24 hours (flag `--signature-update-interval`). Thus, use the updater only for these tasks:

- Upgrade THOR and Thunderstorm.
- Update the signatures immediately.

To update only the signatures immediately, enter:

```bash
sudo thunderstorm-update
```

The updater downloads the new signatures and does not change THOR. Thunderstorm then restarts THOR to load the new signatures. The service and the queue stay available.

To upgrade THOR, Thunderstorm, and the signatures, enter:

```bash
sudo thunderstorm-update full
```

This command stops the service, upgrades THOR, and starts the service again. After the restart, Thunderstorm resumes scanning where it was interrupted.

### THOR 10.7 installations

On THOR 10.7 installations from installer versions before 0.5.0, `thunderstorm-update full` can install THOR 11. Then the THOR 10.7 service does not start. To prevent this, replace the updater with the THOR 10.7 updater:

```bash
sudo wget -O /usr/local/sbin/thunderstorm-update https://raw.githubusercontent.com/NextronSystems/nextron-helper-scripts/master/thunderstorm/thor10/thunderstorm-update.sh
sudo chmod +x /usr/local/sbin/thunderstorm-update
```

If `/opt/nextron/thunderstorm` contains THOR 11, start the THOR 11 installer. It replaces the THOR 10.7 service. Then examine `/opt/nextron/thunderstorm/config/thor.yml` for THOR 10 settings. For more information, refer to [Upgrading to THOR 11](https://thor-manual.nextron-systems.com/en/v11/core/upgrade-to-thor11.html) in the THOR manual.
