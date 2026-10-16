# Sound. PipeWire is the only real choice on a current system: it serves
# PulseAudio clients (most applications), JACK, and ALSA, and it is what a
# desktop shell's volume widget talks to.
{ ... }: {
  flake.nixosModules.audio = { pkgs, ... }: {
    key = "sunflake:audio";

    services.pipewire = {
      enable = true;

      # Both default to FALSE and neither is implied by `enable = true`.
      # Without alsa there is no output device at all; without pulse, every
      # Pulse-only application and every pactl-based script — volume keys,
      # shell widgets — has nothing to connect to.
      alsa.enable = true;
      pulse.enable = true;

      # jack stays off; turn it on only if something actually needs a JACK
      # server rather than PipeWire's Pulse/ALSA compatibility.
    };

    # Real-time scheduling for the audio threads. PipeWire runs without it but
    # falls back to scheduling that glitches under load.
    security.rtkit.enable = true;

    # The mixer that volume keys and shell widgets drive. `pavucontrol`, the
    # GUI mixer, belongs with the desktop shell rather than here.
    environment.systemPackages = [ pkgs.pamixer ];
  };
}
