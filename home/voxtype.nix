# voxtype: local-only push-to-talk voice-to-text for Wayland/Hyprland.
#
# Uses the upstream flake's Home Manager module (`inputs.voxtype`) with the
# Vulkan-accelerated Whisper build (runs on portable's Intel iGPU and tower's
# NVIDIA GPU, falling back to CPU when no Vulkan device is available).
#
# Hyprland owns the push-to-talk shortcut (`SUPER + D` in home/hypr/hyprland.lua)
# via `voxtype record start` / `voxtype record stop`, so the built-in evdev
# hotkey stays disabled and no `input` group membership is needed.
{ inputs, pkgs, ... }:
{
  programs.voxtype = {
    enable = true;
    package = inputs.voxtype.packages.${pkgs.stdenv.hostPlatform.system}.vulkan;
    model.name = "base.en";
    service.enable = true;

    settings = {
      hotkey.enabled = false;
      whisper.language = "en";
      output = {
        mode = "type";
        fallback_to_clipboard = true;
      };
      audio.feedback.enabled = true;
    };
  };
}
