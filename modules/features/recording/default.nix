# Screen recording: the privileged half of gpu-screen-recorder.
#
# `caelestia record` runs the recorder from the CLI's own PATH, but KMS capture
# needs `gsr-kms-server` with CAP_SYS_ADMIN. This module installs the package
# and generates the setcap wrapper; the caelestia-cli input follows this tree's
# nixpkgs, so the recorder it carries is the same gpu-screen-recorder version.
{ ... }: {
  flake.nixosModules.recording = { ... }: {
    key = "sunflake:recording";

    programs.gpu-screen-recorder.enable = true;
  };
}
