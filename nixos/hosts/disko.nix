{ lib, ... }:
{
  # The key defines the partition labels (disk-main-*); renaming it breaks booting an existing install.
  disko.devices.disk.main = {
    type = "disk";
    device = lib.mkDefault "/dev/sda"; # install-time only; the running system uses partition labels
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ]; # bootctl warns if the ESP holding the random seed is world-accessible
          };
        };
        luks = {
          size = "100%";
          content = {
            type = "luks";
            name = "cryptroot";
            passwordFile = "/tmp/luks-password"; # written by scripts/install.sh
            extraFormatArgs = [ "--type" "luks2" "--sector-size" "4096" "--label" "cryptroot" ];
            settings.allowDiscards = true;
            content = {
              type = "filesystem";
              format = "ext4";
              mountpoint = "/";
            };
          };
        };
      };
    };
  };
}
