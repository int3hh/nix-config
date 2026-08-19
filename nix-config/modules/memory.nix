{
  # Compressed swap in RAM, no disk swap anywhere. 32 GiB is the *uncompressed*
  # capacity; at zstd's usual ~3:1 on anonymous pages that is roughly 10 GiB of
  # real RAM once completely full, and nothing at all until pages are swapped.
  # memoryPercent defaults to 50 (64 GiB here), so this cap is what binds.
  zramSwap = {
    enable = true;
    memoryMax = 34359738368; # 32 GiB
  };

  # Tuned for zram as the only swap: swapping is a RAM-to-RAM compression, so
  # prefer it over evicting page cache, and skip readahead since decompression
  # is per-page. These would be the wrong values with a disk swapfile.
  boot.kernel.sysctl = {
    "vm.swappiness" = 180;
    "vm.watermark_boost_factor" = 0;
    "vm.watermark_scale_factor" = 125;
    "vm.page-cluster" = 0;
  };

  services.earlyoom.enable = true;

  # systemd-oomd is on by default but manages no slices here, so it is a daemon
  # doing nothing. earlyoom works on global free memory instead.
  systemd.oomd.enable = false;
}
