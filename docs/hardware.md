# Hardware inventory

Observed by read-only queries on 2026-11-07. Serial numbers, disk identifiers, MAC addresses, and other unique device IDs are intentionally omitted. Confirm these details after hardware changes; this is a snapshot, not live discovery.

## Proxmox server

| Component | Observed model/details |
|---|---|
| System | GMKtec NucBoxG3 Plus; DMI SKU `G3 Plus-001` |
| Motherboard | Manufacturer `GMKtec`, product `GMKtec`; firmware reports version `Default string` rather than a board-specific model |
| CPU | Intel Processor N150, 4 cores / 4 threads |
| Memory | 16 GB Samsung DDR4 SODIMM, 3200 MT/s; module part `M471A2K43EB1-CWE` |
| Internal storage | 1 × Crucial T500 NVMe SSD, model `CT500T500SSD8`, 500 GB (465.8 GiB reported by Linux) |
| Integrated graphics | Intel Alder Lake-N Graphics, PCI ID `8086:46d4`; exposed to the Debian VM through PVE mapping `iGPU` |
| Ethernet | Intel I226-V 2.5 GbE controller |
| Wi-Fi | Realtek RTL8852BE 802.11ax controller |
| Other onboard controllers | Intel Alder Lake-N SATA AHCI and eMMC controllers; no separate SATA/eMMC disk was listed by the host's block-device inventory |

Proxmox `local` and `local-lvm` are logical storage areas on this host's single NVMe device, not independent disks or failure domains. The remaining HAOS VM disk and any future guests therefore share the same physical drive. Debian VM 200 and its experimental template 9000 were destroyed on 2026-11-11.

## TrueNAS server

| Component | Observed model/details |
|---|---|
| System | CWWK X86 P5; user-confirmed variant: Intel N100, 4 × M.2 NVMe, DDR5-4800, 2 × I226-V 2.5G |
| Motherboard | CWWK X86 P5 platform; DMI reports manufacturer and product as `Default string`, so the PCB-specific model/revision is not exposed by firmware |
| CPU | Intel Processor N100, 4 cores / 4 threads |
| Memory | 1 × 16 GB DDR5 SODIMM, 4800 MT/s; manufacturer Wilk Elektronik S.A.; part `GR4800S564L40S/16G` |
| Boot-pool storage | 1 × Crucial P3 NVMe SSD, model `CT500P3PSSD8`, 500 GB (465.8 GiB reported by Linux); `boot-pool` reported 464 GiB |
| Data-pool storage | 2 × Kingston KC3000 NVMe SSDs, model `SKC3000D2048G`, 2 TB each |
| Data-pool layout | ZFS mirror of the two Kingston SSDs; pool `data` reports 1.86 TiB capacity and was `ONLINE` at inspection |
| Integrated graphics | Intel Alder Lake-N UHD Graphics, PCI ID `8086:46d1` |
| Ethernet | 2 × Intel I226-V 2.5 GbE controllers |
| Other onboard controllers | Intel Alder Lake-N Thunderbolt 4 USB controller and SATA AHCI controller |

The user-provided listing and SMBIOS identify the CWWK X86 P5 platform and installed DIMM. The board DMI strings remain generic; check the PCB marking or product label if the exact board revision is needed for replacement.

## Hardware assessment and recovery risks

No immediate CPU or RAM mismatch is apparent for the currently listed services. This is a small, low-power setup, so additional services may eventually require more memory or storage; check actual utilization before upgrading.

| Priority | Observation | Practical implication / follow-up |
|---|---|---|
| High | The PVE host has one 500 GB NVMe. `local` and `local-lvm` are areas on that same physical device, and there are no configured VM backups yet. | A failure of this SSD can take out the HAOS disk and future guests. Prioritize backups of HAOS and required container app data; consider a small number of PVE backups after measuring their size. |
| High | TrueNAS data is a two-drive ZFS mirror, but the NAS is still a single machine and no snapshots were observed during the 2026-11-07 inspection. | The mirror tolerates one member-drive failure; it is not protection against deletion, pool/device failure, or loss of the NAS. Add snapshots and decide whether irreplaceable media needs another copy. |
| Medium | TrueNAS boots from one 500 GB NVMe. | A boot-drive failure need not destroy the separate data pool, but restoring the TrueNAS system configuration requires an external configuration export. Save that export outside the NAS. |
| Monitor | PVE has 16 GB RAM. HAOS is assigned 2 GiB; the former Debian VM used 6 GiB. | When rebuilding VM 200, start conservatively and monitor host and guest memory/swap before adding more services or increasing allocation. |
| Monitor | The former Debian VM had a 20 GiB virtual disk; media is stored on the NAS. | For the rebuild, consider a 32–40 GiB root disk for container images, logs, and operating-system updates; monitor free space and container log growth. |
| Tradeoff | The TrueNAS DIMM is reported as ordinary DDR5 SODIMM; ECC capability was not established. | This is not an immediate blocker for this home setup, but it means there is no confirmed ECC layer for memory-error detection/correction. The CPU/platform would also need to support ECC for an upgrade to help. |

The TrueNAS hardware guide lists 8 GB as the minimum for basic operation with up to eight drives; this system has 16 GB and three NVMe devices installed (one boot device and two data-pool devices). ECC is an additional integrity defense, not a prerequisite that makes this observed configuration invalid. See the [TrueNAS 25.10 hardware guide](https://www.truenas.com/docs/scale/25.10/gettingstarted/scalehardwareguide/).

TrueNAS documents reinstalling to a replacement boot device, restoring a saved configuration export, and importing the existing data pool as its boot-pool recovery path. Keep the export off the NAS. See [TrueNAS boot-pool recovery](https://www.truenas.com/docs/scale/25.10/scaletutorials/systemsettings/managebootenvironscale/).

## Related configuration

- PVE host, VM, and storage recovery details: [recovery guide](recovery.md).
- TrueNAS pool, datasets, and NFS exports: [NAS inventory](inventory.md#truenas-datasets-and-exports).
- Planned backups and retention: [backup plan](backups.md).
