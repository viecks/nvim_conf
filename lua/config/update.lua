local M = {}

local function notify(message, level)
  vim.notify('NvimConfUpdate: ' .. message, level or vim.log.levels.INFO)
end

function M.update()
  if M._running then
    notify('already running', vim.log.levels.WARN)
    return
  end

  local config_dir = vim.fn.stdpath('config')
  local script = vim.fs.joinpath(config_dir, 'install.sh')
  if vim.fn.filereadable(script) == 0 then
    notify(
      'install.sh not found in ' .. config_dir .. '. Run the installer command from README first.',
      vim.log.levels.ERROR
    )
    return
  end

  M._running = true
  notify('updating config and plugins...', vim.log.levels.INFO)
  vim.system(
    { 'sh', script, '--update' },
    { env = { NVIM_CONF_DIR = config_dir }, text = true },
    function(out)
      vim.schedule(function()
        M._running = false
        local output = vim.trim((out.stdout or '') .. (out.stderr or ''))
        if out.code == 0 then
          notify('done' .. (output ~= '' and ('\n' .. output) or ''), vim.log.levels.INFO)
        else
          notify(
            'failed (exit ' .. out.code .. ')' .. (output ~= '' and ('\n' .. output) or ''),
            vim.log.levels.ERROR
          )
        end
      end)
    end
  )
end

vim.api.nvim_create_user_command('NvimConfUpdate', function()
  M.update()
end, { desc = 'Update nvim_conf from git and sync plugins' })

return M
