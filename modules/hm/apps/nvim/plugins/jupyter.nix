{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.hmModules.apps.nvf.jupyter.enable = lib.mkEnableOption "apps.nvf.jupyter" // {
    default = true;
  };

  config = lib.mkIf (
    lib.my.isEnabled config "hmModules" "apps.nvf.jupyter"
    && lib.my.isEnabled config "hmModules" "user.programming"
  ) {
    programs.nvf.settings.vim = {
      withPython3 = true;
      python3Packages = [
        "jupyter-client"
        "ipykernel"
        "nbformat"
        "cairosvg"
      ];

      extraPackages = [
        pkgs.python3Packages.jupytext
        (pkgs.python3.withPackages (ps: [ ps.ipykernel ]))
      ];

      lsp.otter-nvim.enable = true;
      lazy.plugins."otter-nvim".lazy = false;

      utility.images.image-nvim = {
        enable = true;
        setupOpts = {
          backend = "kitty";
          processor = "magick_cli";
          tmux_show_only_in_active_window = true;
          window_overlap_clear_enabled = true;
          window_overlap_clear_ft_ignore = [
            "cmp_menu"
            "cmp_docs"
            "blink-cmp-menu"
            "blink-cmp-documentation"
            ""
          ];
          max_width = 100;
          max_height = 12;
          max_height_window_percentage = lib.generators.mkLuaInline "math.huge";
          max_width_window_percentage = lib.generators.mkLuaInline "math.huge";
        };
      };

      extraPlugins = {
        molten-nvim = {
          package = pkgs.vimPlugins.molten-nvim;
          setup = ''
            vim.g.molten_image_provider = "image.nvim"
            vim.g.molten_output_win_max_height = 12
            vim.g.molten_auto_open_output = false
            vim.g.molten_wrap_output = true
            vim.g.molten_virt_text_output = true
            vim.g.molten_virt_lines_off_by_1 = false
          '';
        };

        jupytext-nvim = {
          package = pkgs.vimUtils.buildVimPlugin {
            pname = "jupytext-nvim";
            version = "0.2.0-unstable-2025";
            src = pkgs.fetchFromGitHub {
              owner = "goerz";
              repo = "jupytext.nvim";
              rev = "2f300e8147ef01a764a6da25533c15ab738e7064";
              hash = "sha256-NBMCrE9Bsz1YHS6+Ma47hsHT8r2PcwvzUXIXPjx0qrg=";
            };
          };
          setup = ''
            require("jupytext").setup({
              format = "markdown",
              update = true,
            })
          '';
        };

        quarto-nvim = {
          package = pkgs.vimPlugins.quarto-nvim;
          setup = ''
            require("quarto").setup({
              lspFeatures = {
                enabled = true,
                languages = { "python", "r", "bash" },
                diagnostics = {
                  enabled = true,
                  triggers = { "BufWritePost" },
                },
                completion = {
                  enabled = true,
                },
              },
              codeRunner = {
                enabled = true,
                default_method = "molten",
              },
            })

            vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
              group = vim.api.nvim_create_augroup("QuartoIpynbActivate", { clear = true }),
              pattern = "*.ipynb",
              callback = function()
                vim.schedule(function()
                  require("quarto").activate()
                end)
              end,
            })

            vim.api.nvim_create_autocmd("LspAttach", {
              group = vim.api.nvim_create_augroup("QuartoBasedpyrightBasic", { clear = true }),
              callback = function(args)
                local client = vim.lsp.get_client_by_id(args.data.client_id)
                local name = vim.api.nvim_buf_get_name(args.buf)
                if client and client.name == "basedpyright" and name:match("%.ipynb%.otter%.py$") then
                  client.config.settings = vim.tbl_deep_extend("force", client.config.settings or {}, {
                    basedpyright = { analysis = { typeCheckingMode = "basic" } },
                  })
                  client:notify("workspace/didChangeConfiguration", { settings = client.config.settings })
                end
              end,
            })
          '';
        };
      };

      keymaps = [
        {
          key = "<leader>mi";
          mode = [ "n" ];
          action = "<cmd>MoltenInit<CR>";
          silent = true;
          desc = "[M]olten [I]nit kernel";
        }
        {
          key = "<leader>mI";
          mode = [ "n" ];
          action = "<cmd>MoltenInterrupt<CR>";
          silent = true;
          desc = "[M]olten [I]nterrupt kernel";
        }
        {
          key = "<leader>mR";
          mode = [ "n" ];
          action = "<cmd>MoltenRestart<CR>";
          silent = true;
          desc = "[M]olten [R]estart kernel";
        }
        {
          key = "<leader>mc";
          mode = [ "n" ];
          action = "<cmd>lua require('quarto.runner').run_cell()<CR>";
          silent = true;
          desc = "[M]olten run [C]ell";
        }
        {
          key = "<leader>ma";
          mode = [ "n" ];
          action = "<cmd>lua require('quarto.runner').run_above()<CR>";
          silent = true;
          desc = "[M]olten run cell & [A]bove";
        }
        {
          key = "<leader>mA";
          mode = [ "n" ];
          action = "<cmd>lua require('quarto.runner').run_all()<CR>";
          silent = true;
          desc = "[M]olten run [A]ll cells";
        }
        {
          key = "<leader>mr";
          mode = [ "n" ];
          action = "<cmd>MoltenReevaluateCell<CR>";
          silent = true;
          desc = "[M]olten [R]eevaluate cell";
        }
        {
          key = "<leader>me";
          mode = [ "n" ];
          action = "<cmd>MoltenEvaluateOperator<CR>";
          silent = true;
          desc = "[M]olten evaluate [E]xpression (operator)";
        }
        {
          key = "<leader>me";
          mode = [ "v" ];
          action = ":<C-u>MoltenEvaluateVisual<CR>gv";
          silent = true;
          desc = "[M]olten [E]valuate selection";
        }
        {
          key = "<leader>ml";
          mode = [ "n" ];
          action = "<cmd>MoltenEvaluateLine<CR>";
          silent = true;
          desc = "[M]olten evaluate [L]ine";
        }
        {
          key = "<leader>mo";
          mode = [ "n" ];
          action = "<cmd>noautocmd MoltenEnterOutput<CR>";
          silent = true;
          desc = "[M]olten enter [O]utput window";
        }
        {
          key = "<leader>ms";
          mode = [ "n" ];
          action = "<cmd>MoltenShowOutput<CR>";
          silent = true;
          desc = "[M]olten [S]how output";
        }
        {
          key = "<leader>mh";
          mode = [ "n" ];
          action = "<cmd>MoltenHideOutput<CR>";
          silent = true;
          desc = "[M]olten [H]ide output";
        }
        {
          key = "<leader>md";
          mode = [ "n" ];
          action = "<cmd>MoltenDelete<CR>";
          silent = true;
          desc = "[M]olten [D]elete cell";
        }
        {
          key = "<leader>mE";
          mode = [ "n" ];
          action = "<cmd>MoltenExportOutput<CR>";
          silent = true;
          desc = "[M]olten [E]xport outputs to ipynb";
        }
        {
          key = "<leader>mL";
          mode = [ "n" ];
          action = "<cmd>MoltenImportOutput<CR>";
          silent = true;
          desc = "[M]olten [L]oad outputs from ipynb";
        }
      ];

      binds.whichKey.register = {
        "<leader>m" = "Molten";
      };
    };

    home.activation.updateNvimRemotePlugins = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p "$HOME/.local/share/jupyter/runtime"
      ( unset TMUX; run ${config.programs.nvf.finalPackage}/bin/nvim --headless -c "UpdateRemotePlugins" -c "qall!" )
    '';
  };
}
