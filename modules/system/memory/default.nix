# Memory pressure cushion.
#
# zram is compressed swap held in RAM, not on disk. It gives the kernel
# somewhere to put cold pages when agents or virtual machines spike memory,
# without the I/O latency of a disk swap file. It is not hibernation: `power`
# still sets `AllowHibernation = "no"`, and a power loss loses the contents.
#
# The default is half of RAM; zram only consumes what it actually stores.
{ ... }:
{
  flake.nixosModules.memory = { ... }: {
    key = "sunflake:memory";

    zramSwap = {
      enable = true;
      memoryPercent = 50;
      algorithm = "zstd";
      priority = 5;
    };

    # There is no disk swap, so when concurrent agent sandboxes, source builds
    # (Quickshell/Caelestia) and browser tabs exhaust RAM + zram, the kernel can
    # thrash before the in-kernel OOM killer reacts. `earlyoom` acts in
    # userspace at 5% free RAM / 10% free swap, killing entire process groups
    # (`-g`) and preferring build compilers or web content processes while
    # avoiding the compositor, shell, display manager and init.
    services.earlyoom = {
      enable = true;
      freeMemThreshold = 5;
      freeSwapThreshold = 10;
      extraArgs = [
        "-g"
        "--avoid"
        "(^|/)(init|systemd|Hyprland|caelestia-shell|sddm|sshd)$"
        "--prefer"
        "(^|/)(cc1plus|rustc|ld|nix|node|bun|zen-bin|Web Content|Isolated Web Co)$"
      ];
    };

    # Safe magic SysRq mask: 16 (sync) + 32 (remount-ro) + 128 (reboot/poweroff)
    # = 176. Gives a hard lockup a clean keyboard unmount/reboot path on
    # LUKS/btrfs without enabling console memory/register dumps.
    boot.kernel.sysctl."kernel.sysrq" = 176;
  };
}
