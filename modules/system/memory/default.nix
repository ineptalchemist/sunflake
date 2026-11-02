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
  };
}
