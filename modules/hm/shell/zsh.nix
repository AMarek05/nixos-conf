# shell/zsh module — interactive zsh setup, aliases, and shell utilities
{
  pkgs,
  config,
  osConfig,
  lib,
  ...
}:

let
  isServer = osConfig.networking.hostName == "nixos-server";
  isGraphical = config.wayland.windowManager.hyprland.enable;

  tpmEnabled = lib.my.isEnabled osConfig "nixosModules" "security.tpm2";

  pkcs11 = "${pkgs.tpm2-pkcs11}/lib/libtpm2_pkcs11.so";
in
{
  config = lib.mkIf (lib.my.isEnabled config "hmModules" "shell.zsh") {
    home.packages = with pkgs; [
      dtrx
      eza
      rsync
      snx-rs
      nh
      devenv

      gh

      custom.install-term
    ];

    xdg.configFile."zsh/.p10k.zsh".source = ../../../store/starship/.p10k.zsh;

    programs.ghostty.enableZshIntegration = lib.mkForce false;

    programs.zsh = {
      enable = true;
      dotDir = "${config.xdg.configHome}/zsh";

      autosuggestion.enable = true;
      syntaxHighlighting.enable = true;

      plugins = [
        {
          name = "powerlevel10k";
          src = pkgs.zsh-powerlevel10k;
          file = "share/zsh-powerlevel10k/powerlevel10k.zsh-theme";
        }
      ];

      oh-my-zsh = {
        enable = true;
        plugins = [
          "git"
        ];
      };

      localVariables = {
        ZSH_AUTOSUGGEST_MANUAL_REBIND = 1;
      };

      initContent = lib.mkMerge [
        (lib.mkIf tpmEnabled (
          lib.mkBefore ''
            if [[ -z "$SSH_CONNECTION" ]]; then
              export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/ssh-agent"

              if ! ssh-add -l &> /dev/null ; then
                ssh-add -s ${pkcs11}
              fi
            fi
          ''
        ))

        (lib.mkBefore ''
          if [[ -r "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh" ]]; then
              source "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh"
          fi
        '')

        (lib.mkAfter ''
          [[ ! -f "$ZDOTDIR/.p10k.zsh" ]] || source "$ZDOTDIR/.p10k.zsh"

          ZSH_THEME_TERM_TITLE_IDLE="%1 %m:%~"

          eval "$(${lib.getExe pkgs.devenv} hook zsh)"

          # Change Autosuggest Key
          bindkey '^ ' autosuggest-accept

          # Report current working directory via OSC 7 so tmux tracks #{pane_path} (including over SSH)
          _osc7_cwd() {
            printf '\e]7;file://%s%s\e\\' "''${HOST}" "''${PWD}"
          }
          autoload -Uz add-zsh-hook
          add-zsh-hook precmd _osc7_cwd
        '')
      ];

      shellAliases = {
        reload = "source $XDG_CONFIG_HOME/zsh/.zshrc";

        c = "clear";
        tt = "tmux";
        tta = "tmux attach";
        gs = "git status";

        ls = "eza -1   --icons=auto --sort=name --group-directories-first";
        ll = "eza -lha --icons=auto --sort=name --group-directories-first";
        ld = "eza -lhD --icons=auto";
        lt = "eza      --icons=auto --tree";

        nhc = "nh clean all --keep 3 --no-gcroots";
        nhco = "nh clean all --keep 3 --no-gcroots --optimise";
        nhu = "nho -u && sleep 3 && nhh";
        nhr = "nho && sleep 3 && nhh";
        nho = "nh os switch";
        nhh = "nh home switch";

        kc = "eval \"$(SHELL=zsh ${lib.getExe pkgs.keychain} --eval --quiet git)\"";

        ssh-tpm = lib.mkIf tpmEnabled "ssh-add -s ${pkcs11}";

        ok = lib.mkIf isGraphical "okular";

        rsync = "rsync --info=progress2";
        hellfire = "sudo snx-rs -s hellfire.put.poznan.pl -u adam.marek@student.put.poznan.pl -o vpn_Username_Password";
        doom = "/home/adam/.config/emacs/bin/doom";
        read-sops = "SOPS_AGE_KEY=$(${lib.getExe pkgs.ssh-to-age} -private-key -i ~/.ssh/age) ${lib.getExe pkgs.sops}";

        serv-rebuild = "nixos-rebuild switch --flake ~/sys#nixos-server --build-host nixos-server --target-host nixos-server --sudo --ask-sudo-password";

        hermes = "ssh hermes@hermes -t hermes chat";

        update-attic = lib.mkIf isServer "sudo systemctl start --no-block update-attic.service && journalctl -fu update-attic.service";

        bat = "${lib.getExe pkgs.bat} --decorations=always";
      };
    };

    programs.zoxide = {
      enable = true;
      enableZshIntegration = true;
      options = [ "--cmd cd" ];
    };

    programs.keychain = {
      enable = true;
      enableZshIntegration = false;
      keys = [ "git" ];
    };
  };
}
