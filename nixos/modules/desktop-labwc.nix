{ config, lib, pkgs, ... }:

let
  rcXml = ''
    <?xml version="1.0"?>
    <labwc_config>
      <desktops>
        <number>2</number>
      </desktops>

      <windowRules>
        <windowRule identifier="dropdown-term">
          <action name="ToggleFullscreen"/>
        </windowRule>
      </windowRules>

      <keyboard>
        <default />

        <!-- Yakuake-style terminal: Close leaves the tmux session running -->
        <keybind key="C-apostrophe">
          <action name="ForEach">
            <query identifier="dropdown-term"/>
            <then><action name="Close"/></then>
            <none>
              <action name="Execute"><command>footclient --app-id dropdown-term</command></action>
            </none>
          </action>
        </keybind>

        <keybind key="A-space"><action name="Execute"><command>noctalia msg panel-toggle launcher</command></action></keybind>
        <keybind key="W-space"><action name="Execute"><command>noctalia msg panel-toggle launcher</command></action></keybind>

        <keybind key="W-Prior"><action name="ToggleMaximize"/></keybind>
        <keybind key="C-1"><action name="GoToDesktop" to="1"/></keybind>
        <keybind key="C-2"><action name="GoToDesktop" to="2"/></keybind>

        <keybind key="XF86AudioRaiseVolume"><action name="Execute"><command>noctalia msg volume-up</command></action></keybind>
        <keybind key="XF86AudioLowerVolume"><action name="Execute"><command>noctalia msg volume-down</command></action></keybind>
        <keybind key="XF86AudioMute"><action name="Execute"><command>noctalia msg volume-mute</command></action></keybind>
        <keybind key="XF86MonBrightnessUp"><action name="Execute"><command>noctalia msg brightness-up</command></action></keybind>
        <keybind key="XF86MonBrightnessDown"><action name="Execute"><command>noctalia msg brightness-down</command></action></keybind>
      </keyboard>
    </labwc_config>
  '';
in
{
  options.labwc.outputSetup = lib.mkOption {
    type = lib.types.lines;
    default = "";
    description = "Host-specific wlr-randr commands, run first in the labwc autostart.";
  };

  config = {
    programs.labwc.enable = true;

    environment.systemPackages = with pkgs; [
      noctalia
      foot
      wlr-randr
    ];

    environment.etc."xdg/labwc/rc.xml".text = rcXml;

    environment.etc."xdg/labwc/autostart".text = ''
      ${config.labwc.outputSetup}
      noctalia &
      foot --server &
    '';

    environment.etc."xdg/foot/foot.ini".text = ''
      [main]
      shell=tmux new -A
      font=Lilex Nerd Font Mono:size=12
    '';
  };
}
