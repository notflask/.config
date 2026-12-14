-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- Or remove existing autocmds by their group name (which is prefixed with `lazyvim_` for the defaults)
-- e.g. vim.api.nvim_del_augroup_by_name("lazyvim_wrap_spell")
--

-- ltex-ls (Grammatik-/Rechtschreibprüfung): Buffer-lokale Keymaps nur wenn der
-- ltex-Client an den Buffer angehängt ist. ]d/[d und <leader>ca kommen bereits
-- aus den LazyVim-Standardkeymaps und decken Sprung/Code-Actions ab.
vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("ltex_keymaps", { clear = true }),
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if not client or client.name ~= "ltex" then
      return
    end
    local bufnr = args.buf
    local function map(lhs, rhs, desc)
      vim.keymap.set("n", lhs, rhs, { buffer = bufnr, desc = desc })
    end
    map("<leader>ll", vim.diagnostic.open_float, "LanguageTool: Fehlermeldung anzeigen")
    map("<leader>la", vim.lsp.buf.code_action, "LanguageTool: Korrekturvorschläge")
    map("<leader>lg", function()
      require("config.ltex").set_language(bufnr, "de-DE")
    end, "LanguageTool: Sprache -> Deutsch")
    map("<leader>le", function()
      require("config.ltex").set_language(bufnr, "en-US")
    end, "LanguageTool: Sprache -> Englisch")
  end,
})
