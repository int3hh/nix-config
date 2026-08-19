# The VM definitions, and nothing else. Plain data, not a NixOS module:
# ./default.nix maps each entry through ./common.nix, which is the entire
# guest -- every VM here is identical apart from these four identifiers.
#
# The attribute name is the VM's name. It becomes the hostname and prefixes the
# disk images, and the host module derives each VM's key-publishing service
# from it, so adding an entry here is the whole job.
#
# Keep cid, mac, machineId and sshPort unique. cids 0-2 are reserved by
# AF_VSOCK; the trailing digit is kept in step across all four so one VM's
# identifiers can be read off at a glance. machineId is a deliberate dummy,
# never a real identifier -- see common.nix -- and must stay a valid non-zero
# UUID.
#
# A VM that needs more than the common config takes an `imports` list of NixOS
# modules. microvm.volumes and environment.systemPackages merge across
# definitions, so extra storage and extra packages both arrive that way.

{
  sandbox = {
    cid = 3;
    mac = "02:00:00:00:00:01";
    machineId = "00000000-0000-0000-0000-000000000001";
    sshPort = 2222;
  };

  dev = {
    cid = 4;
    mac = "02:00:00:00:00:02";
    machineId = "00000000-0000-0000-0000-000000000002";
    sshPort = 2223;
  };
}
