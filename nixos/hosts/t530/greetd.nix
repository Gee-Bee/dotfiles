{ pkgs, ... }:

{
  services.greetd = {
    enable = true;
    settings.default_session = {
      # Default to Umbriel; Labwc remains selectable in greeter as fallback
      command = "${pkgs.noctalia-greeter}/bin/noctalia-greeter-session  -- --session umbriel";
      user = "greeter";
    };
  };
}
