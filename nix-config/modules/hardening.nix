{
  nix = {
    gc = {
      automatic = true;
      options = "--delete-older-than 14d";
      randomizedDelaySec = "10min";
    };

    optimise = {
      automatic = true;
      randomizedDelaySec = "10min";
    };

    settings = {
      # Start freeing during a build at 5 GiB free, stop once 20 GiB is back.
      # 100 MB / 1 GB would only trigger long after builds had already died
      # with ENOSPC, which makes the setting useless on a real machine.
      min-free = 5368709120; # 5 GiB
      max-free = 21474836480; # 20 GiB
    };
  };

  # Journald keeps nothing older than a week.
  #
  # There is no time limit by default -- MaxRetentionSec ships as 0, which
  # means off -- so pruning is purely by size: SystemMaxUse defaults to 10% of
  # /var/log/journal's filesystem capped at 4 GB. With Storage=persistent that
  # is months or years of every service start, network change, SSID and USB
  # insertion, surviving every reboot.
  #
  # Deletion happens when journald rotates a file, not on a timer, so expect
  # entries slightly older than this to linger until the next rotation. Size
  # limits still apply underneath; SystemMaxUse is left at its default because
  # a week of logs never approaches it.
  services.journald.extraConfig = ''
    MaxRetentionSec=7day
  '';

  # /tmp in RAM. Build scratch, browser downloads and whatever got pasted
  # into a temp file vanish at power-off instead of persisting on the root
  # subvolume until something cleans them. 128G of RAM makes the size limit
  # (default 50%) irrelevant. Anything that needs a big on-disk scratch dir
  # -- ISO remastering, huge nix builds -- can point TMPDIR elsewhere.
  boot.tmp.useTmpfs = true;

  # No core dumps on disk. systemd-coredump defaults to writing every crash's
  # full memory image to /var/lib/systemd/coredump -- for KeePassXC, Signal
  # or a browser that is the unlocked database / message store, on disk, for
  # three days. Storage=none still logs the crash and a backtrace to the
  # journal; ProcessSizeMax=0 stops the kernel handing the core over at all,
  # so nothing is even held in memory to be discarded. Flip both back when a
  # crash actually needs debugging.
  systemd.coredump.settings.Coredump = {
    Storage = "none";
    ProcessSizeMax = "0";
  };

  # kexec_load_disabled=1 plus nohibernate: once booted, the running kernel
  # cannot be swapped for another one from userspace, even by root. Nothing
  # here uses kexec, and hibernation is already impossible (no disk swap).
  security.protectKernelImage = true;

  boot.kernelParams = [
    "slab_nomerge"
    "page_alloc.shuffle=1"

    # Zero memory on allocation and on free. Kills the whole class of
    # "uninitialised memory leaks a stale secret" bugs, both kernel and the
    # info an attacker reads back from a freed page. Cost is low single-digit
    # percent on allocation-heavy work.
    "init_on_alloc=1"
    "init_on_free=1"

    # Random per-syscall stack offset; makes stack-based kernel exploits guess.
    "randomize_kstack_offset=on"

    # Legacy fixed-address syscall page, a ROP gadget at a known address.
    # Nothing built this century needs it.
    "vsyscall=none"

    # debugfs exposes kernel internals under /sys/kernel/debug; nothing on
    # this machine reads it and it has a long CVE history.
    "debugfs=off"
  ];

  boot.kernel.sysctl = {
    "kernel.kptr_restrict" = 2;

    # dmesg root-only: kernel addresses, hardware serials, USB device names.
    "kernel.dmesg_restrict" = 1;

    # eBPF from unprivileged users off; the JIT hardened for the rest. Root
    # (systemd, littlesnitch, podman's netavark) is unaffected. Rootless
    # podman does not need unprivileged BPF -- it never applies device cgroup
    # filters without CAP_SYS_ADMIN.
    "kernel.unprivileged_bpf_disabled" = 1;
    "net.core.bpf_jit_harden" = 2;

    # ptrace only from a parent to its descendants. gdb/strace on a process
    # you launch still work; attaching to an arbitrary running process needs
    # sudo (or the target calling prctl(PR_SET_PTRACER)). Stops one
    # compromised process reading another's memory -- the browser vs.
    # password manager case. yama is already in the lsm= list.
    "kernel.yama.ptrace_scope" = 1;

    # setuid binaries never dump core, whatever ProcessSizeMax says.
    "fs.suid_dumpable" = 0;

    # Magic SysRq: 4 = keyboard control only (SAK etc.). NixOS ships 16
    # (sync). Neither leaks anything; 4 removes the crash/reboot/kill keys a
    # passer-by can hit at the console.
    "kernel.sysrq" = 4;

    # userfaultfd from unprivileged processes is a well-worn exploit
    # primitive; only CRIU-style tools want it, none here.
    "vm.unprivileged_userfaultfd" = 0;

    # Source-routed packets: never legitimate on an end host.
    "net.ipv4.conf.all.accept_source_route" = false;
    "net.ipv4.conf.default.accept_source_route" = false;
    "net.ipv6.conf.all.accept_source_route" = false;
    "net.ipv6.conf.default.accept_source_route" = false;

    # Loose (2), not strict (1). Strict drops packets whose reply route does
    # not match the inbound interface -- exactly what VPN policy routing, the
    # libvirt NAT bridge and podman networks produce.
    "net.ipv4.conf.all.rp_filter" = "2";
    "net.ipv4.conf.default.rp_filter" = "2";

    "net.ipv4.conf.all.log_martians" = true;
    "net.ipv4.conf.default.log_martians" = true;

    "net.ipv4.conf.all.accept_redirects" = false;
    "net.ipv4.conf.default.accept_redirects" = false;
    "net.ipv4.conf.all.secure_redirects" = false;
    "net.ipv4.conf.default.secure_redirects" = false;
    "net.ipv6.conf.all.accept_redirects" = false;
    "net.ipv6.conf.default.accept_redirects" = false;

    "net.ipv4.conf.all.send_redirects" = false;
    "net.ipv4.conf.default.send_redirects" = false;
  };

  # The sudo binary itself becomes 4750 root:wheel, so an account outside
  # wheel cannot even execute it -- one less setuid surface for anything
  # running as nobody, a service user, or a stray container mapping.
  security.sudo.execWheelOnly = true;

  # Only wheel may talk to nix-daemon (build, run, shell, GC). Default is
  # everyone. Any user or service account nix ends up creating stays out.
  nix.settings.allowed-users = [ "@wheel" ];
}
