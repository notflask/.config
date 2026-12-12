local M = {}

-- Sprache des ltex-ls Clients zur Laufzeit fuer den aktuellen Buffer umschalten,
-- ohne LSP-Client neu zu starten (workspace/didChangeConfiguration).
function M.set_language(bufnr, lang)
  bufnr = bufnr or 0
  local clients = vim.lsp.get_clients({ bufnr = bufnr, name = "ltex" })
  if #clients == 0 then
    vim.notify("ltex-ls: kein aktiver Client in diesem Buffer", vim.log.levels.WARN)
    return
  end
  for _, client in ipairs(clients) do
    client.settings = client.settings or {}
    client.settings.ltex = client.settings.ltex or {}
    client.settings.ltex.language = lang
    client.notify("workspace/didChangeConfiguration", { settings = client.settings })
  end
  vim.notify("ltex-ls: Sprache -> " .. lang, vim.log.levels.INFO)
end

return M
