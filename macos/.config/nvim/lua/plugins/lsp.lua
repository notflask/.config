return {
  {
    "williamboman/mason.nvim",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      vim.list_extend(opts.ensure_installed, { "ltex-ls" })
    end,
  },
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        -- Grammatik-/Rechtschreibprüfung (LanguageTool). Nur für Prosa-Dateitypen,
        -- damit Code-Kommentare und Bezeichner nicht als Fehler markiert werden.
        ltex = {
          filetypes = { "markdown", "text", "tex", "gitcommit" },
          -- Neuere JDKs (hier: Java 26) begrenzen XML-Entity-Größen standardmäßig auf
          -- 100.000, LanguageTools grammar.xml überschreitet das -> ltex-ls stirbt sofort
          -- mit "Could not activate rules" / exit code 1. Limit hier aufheben.
          cmd_env = {
            JAVA_OPTS = "-Djdk.xml.totalEntitySizeLimit=0 "
              .. "-Djdk.xml.maxGeneralEntitySizeLimit=0 "
              .. "-Djdk.xml.entityExpansionLimit=0",
          },
          settings = {
            ltex = {
              language = "de-DE",
              -- Alternative Sprachen pro Buffer: <leader>lg (Deutsch) / <leader>le (Englisch)
              additionalRules = {
                enablePickyRules = true,
              },
              -- Lokalen LanguageTool-Server statt der eingebetteten Java-Prüfung nutzen
              -- (siehe README/Chat für Setup): einfach die URI eintragen und neu starten.
              -- languageToolHttpServerUri = "http://localhost:8081",
            },
          },
        },
      },
    },
  },
  {
    "Civitasv/cmake-tools.nvim",
    opts = {
      cmake_build_directory = function()
        return "build/${variant:buildType}"
      end,
      cmake_compile_commands_options = {
        action = "none",
        target = vim.loop.cwd(),
      },
    }
  },
  {
    "lervag/vimtex",
    lazy = false,
    init = function()
	vim.g.vimtex_view_general_viewer = "sioyek"
    end
  }
}
