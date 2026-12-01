-- Flutter run configs from VS Code (.vscode/launch.json) and IntelliJ (.idea/runConfigurations, .run)
local run_configs = {}

-- Splits a shell-like arg string, honouring "..." and '...'
function run_configs.split(s)
  local args, cur, quote, has = {}, {}, nil, false
  for ch in s:gmatch '.' do
    if quote then
      if ch == quote then
        quote = nil
      else
        table.insert(cur, ch)
      end
    elseif ch == '"' or ch == "'" then
      quote, has = ch, true
    elseif ch:match '%s' then
      if has or #cur > 0 then table.insert(args, table.concat(cur)) end
      cur, has = {}, false
    else
      table.insert(cur, ch)
    end
  end
  if has or #cur > 0 then table.insert(args, table.concat(cur)) end
  return args
end

-- VS Code accepts trailing commas, vim.json does not; skips strings and comments
function run_configs.strip_trailing_commas(text)
  local out, i, n = {}, 1, #text
  while i <= n do
    local ch = text:sub(i, i)
    if ch == '"' then
      local j = i + 1
      while j <= n and text:sub(j, j) ~= '"' do
        j = j + (text:sub(j, j) == '\\' and 2 or 1)
      end
      table.insert(out, text:sub(i, j))
      i = j + 1
    elseif text:sub(i, i + 1) == '//' or text:sub(i, i + 1) == '/*' then
      local j = text:sub(i, i + 1) == '//' and (text:find('\n', i, true) or n + 1) - 1 or (select(2, text:find('*/', i + 2, true)) or n)
      table.insert(out, text:sub(i, j))
      i = j + 1
    elseif ch == ',' and text:match('^%s*[}%]]', i + 1) then
      i = i + 1
    else
      table.insert(out, ch)
      i = i + 1
    end
  end
  return table.concat(out)
end

-- Splits `flutter run` args into flutter-tools ProjectConfig fields
function run_configs.from_args(conf, args)
  local i = 1
  local function value(flag)
    local inline = args[i]:match('^' .. vim.pesc(flag) .. '=(.*)$') or (flag == '-t' and args[i]:match '^%-t([^=].*)$')
    if inline then return inline end
    if args[i] == flag then
      i = i + 1
      return args[i] or ''
    end
  end
  while i <= #args do
    local arg, v = args[i], nil
    v = value '--flavor'
    if v then
      conf.flavor = v
    else
      v = value '--dart-define-from-file'
      if v then
        conf.dart_define_from_file = v
      else
        v = value '--dart-define'
        if v then
          local key, val = v:match '^([^=]+)=(.*)$'
          conf.dart_define = conf.dart_define or {}
          conf.dart_define[key or v] = val or ''
        else
          v = value '--target' or value '-t'
          if v then
            conf.target = v
          elseif arg == '--release' or arg == '--profile' then
            conf.flutter_mode = arg:sub(3)
          elseif arg ~= '--debug' then
            conf.additional_args = conf.additional_args or {}
            table.insert(conf.additional_args, arg)
          end
        end
      end
    end
    i = i + 1
  end
  return conf
end

-- Nearest dir from root up to the git root that has `rel`
function run_configs.find_dir(root, rel)
  local top = vim.fs.root(root, '.git') or root
  for dir in vim.fs.parents(root .. '/x') do
    if vim.uv.fs_stat(dir .. '/' .. rel) then return dir end
    if dir == top then return end
  end
end

local function absolute(dir, p) return vim.fs.normalize(p:sub(1, 1) == '/' and p or dir .. '/' .. p) end

function run_configs.vscode(root)
  local dir = run_configs.find_dir(root, '.vscode/launch.json')
  if not dir then return {} end
  local text = table.concat(vim.fn.readfile(dir .. '/.vscode/launch.json'), '\n')
  local ok, data = pcall(vim.json.decode, run_configs.strip_trailing_commas(text), { skip_comments = true })
  if not ok or type(data) ~= 'table' then
    vim.notify('Cannot parse .vscode/launch.json: ' .. tostring(data), vim.log.levels.WARN)
    return {}
  end
  local function expand(s)
    return (s:gsub('%${workspaceFolder}', function() return dir end))
  end
  local result = {}
  for _, c in ipairs(data.configurations or {}) do
    if c.type == 'dart' and c.request == 'launch' and c.name then
      local args = vim.list_extend(vim.list_extend({}, c.toolArgs or {}), c.args or {})
      local conf = run_configs.from_args({ name = c.name, device = c.deviceId, env = c.env }, args)
      if c.cwd then conf.cwd = absolute(dir, expand(c.cwd)) end
      if c.program then
        conf.target = absolute(dir, expand(c.program))
      elseif conf.target then
        conf.target = absolute(conf.cwd or dir, conf.target)
      end
      if c.flutterMode and c.flutterMode ~= 'debug' then conf.flutter_mode = c.flutterMode end
      table.insert(result, conf)
    end
  end
  return result
end

function run_configs.intellij(root)
  local function unescape(s) return (s:gsub('&quot;', '"'):gsub('&apos;', "'"):gsub('&lt;', '<'):gsub('&gt;', '>'):gsub('&amp;', '&')) end
  local dir = run_configs.find_dir(root, '.idea/runConfigurations') or run_configs.find_dir(root, '.run')
  if not dir then return {} end
  local files = vim.fn.glob(dir .. '/.idea/runConfigurations/*.xml', false, true)
  vim.list_extend(files, vim.fn.glob(dir .. '/.run/*.run.xml', false, true))
  local result = {}
  for _, file in ipairs(files) do
    local text = table.concat(vim.fn.readfile(file), '\n')
    for attrs, body in text:gmatch '<configuration([^>]-)>(.-)</configuration>' do
      if attrs:match 'type="FlutterRunConfigurationType"' then
        local opts = {}
        for k, v in body:gmatch '<option name="([^"]+)" value="([^"]*)"' do
          opts[k] = unescape(v)
        end
        local name = unescape(attrs:match 'name="([^"]*)"' or vim.fs.basename(file))
        local conf = run_configs.from_args({ name = name }, run_configs.split(opts.additionalArgs or ''))
        if opts.buildFlavor and opts.buildFlavor ~= '' then conf.flavor = opts.buildFlavor end
        if opts.filePath then conf.target = opts.filePath:gsub('%$PROJECT_DIR%$', function() return dir end) end
        if conf.target then conf.target = absolute(dir, conf.target) end
        table.insert(result, conf)
      end
    end
  end
  return result
end

-- Same run = same target, flavor, defines, mode, device and extra args (names ignored)
function run_configs.key(c)
  local defines = {}
  for k, v in pairs(c.dart_define or {}) do
    table.insert(defines, k .. '=' .. v)
  end
  table.sort(defines)
  local extra = vim.list_extend({}, c.additional_args or {})
  table.sort(extra)
  return table.concat({
    c.target or 'lib/main.dart',
    c.flavor or '',
    c.flutter_mode or 'debug',
    c.device or '',
    c.dart_define_from_file or '',
    table.concat(defines, ' '),
    table.concat(extra, ' '),
    c.cwd or '',
  }, '|')
end

-- Merges both sources, drops runs that both tools define, and groups the result by source
function run_configs.load(root)
  local merged, by_key = {}, {}
  for _, source in ipairs { { 'VS Code', run_configs.vscode(root) }, { 'IntelliJ', run_configs.intellij(root) } } do
    for _, conf in ipairs(source[2]) do
      -- Configs found above the package (monorepo) only count when they run this package
      if not conf.target or vim.startswith(conf.target, root .. '/') then
        local key = run_configs.key(conf)
        local twin = by_key[key]
        if twin and not vim.list_contains(twin.sources, source[1]) then
          table.insert(twin.sources, source[1])
        else
          conf.sources = { source[1] }
          by_key[key] = twin or conf
          table.insert(merged, conf)
        end
      end
    end
  end
  local groups = { ['VS Code + IntelliJ'] = 1, ['VS Code'] = 2, ['IntelliJ'] = 3 }
  for i, conf in ipairs(merged) do
    conf.group, conf.order = table.concat(conf.sources, ' + '), i
  end
  table.sort(merged, function(a, b)
    if a.group ~= b.group then return groups[a.group] < groups[b.group] end
    return a.order < b.order
  end)
  for _, conf in ipairs(merged) do
    conf.name = ('%-20s %s'):format('[' .. conf.group .. ']', conf.name)
    conf.sources, conf.group, conf.order = nil, nil, nil
  end
  return merged
end

return run_configs
