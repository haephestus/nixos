# ---------------------------------------------------------------------------
# Virtual webcam (v4l2loopback)
#
# Chromium-based browsers (Brave included) only accept video devices that
# advertise CAPTURE *exclusively*. v4l2loopback advertises CAPTURE+OUTPUT by
# default, so exclusive_caps=1 is mandatory here.
#
# With exclusive_caps=1 the device announces OUTPUT only until a producer
# (OBS, ffmpeg, ...) is writing frames to it. Only then does it switch to
# CAPTURE and become visible to Brave. Start the producer before the browser.
#
# card_label is the stable identifier; the /dev/videoN number is assigned by
# the kernel and can change. Check with: v4l2-ctl --list-devices
# ---------------------------------------------------------------------------

{ config, pkgs, ... }:

{
  boot = {
    # v4l2loopback is out-of-tree: it must be added to the module packages or
    # modprobe cannot find it at all.
    extraModulePackages = with config.boot.kernelPackages; [ v4l2loopback ];
    kernelModules = [ "v4l2loopback" ];
    extraModprobeConfig = ''
      options v4l2loopback devices=1 card_label="Virtual Webcam" exclusive_caps=1
    '';
  };

  environment.systemPackages = with pkgs; [ v4l-utils ];
}
