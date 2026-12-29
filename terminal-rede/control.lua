local function init_storage()
  storage.terminais = storage.terminais or {}
  storage.hover_destaques = storage.hover_destaques or {}
  storage.canais = storage.canais or {}
end

script.on_init(init_storage)
script.on_configuration_changed(init_storage)

local function get_terminal_data(unit_number)
  storage.terminais = storage.terminais or {}
  if not storage.terminais[unit_number] then
    storage.terminais[unit_number] = {
      log = "NET-TERM OS v2.1 initialized.\nType 'help' to list commands.\n",
      grupos = {},
      historico = {},
      hist_pos = 0,
      ultimos_ids = {},
      canal = nil
    }
  end
  local d = storage.terminais[unit_number]
  d.grupos = d.grupos or {}
  d.historico = d.historico or {}
  d.hist_pos = d.hist_pos or (#d.historico + 1)
  d.ultimos_ids = d.ultimos_ids or {}
  return d
end

local function tem_energia(entity)
  if not entity or not entity.valid then return false end
  local s = entity.status
  if not s then return true end
  return s ~= defines.entity_status.no_power and s ~= defines.entity_status.low_power
end

local function get_canal(nome)
  storage.canais = storage.canais or {}
  local c = nome:lower()
  if not storage.canais[c] then
    storage.canais[c] = {
      sinais = {},
      membros = {}
    }
  end
  return storage.canais[c], c
end

local function encontrar_terminal_global(unit_number)
  for _, surface in pairs(game.surfaces) do
    local encontradas = surface.find_entities_filtered{name = "terminal-de-rede"}
    for _, e in pairs(encontradas) do
      if e.valid and e.unit_number == unit_number then
        return e
      end
    end
  end
  return nil
end

local function atualizar_log_se_aberto(unit_number)
  local data = get_terminal_data(unit_number)
  for _, player in pairs(game.connected_players) do
    local frame = player.gui.screen.terminal_rede_frame
    if frame and frame.tags and frame.tags.unit_number == unit_number then
      local scroll = frame.terminal_main_flow.terminal_cmd_pane.terminal_scroll
      if scroll and scroll.terminal_log then
        scroll.terminal_log.text = data.log
        scroll.scroll_to_bottom()
      end
    end
  end
end

local function ler_rede(entity)
  local sinais = entity.get_signals(
    defines.wire_connector_id.circuit_red,
    defines.wire_connector_id.circuit_green
  )
  return sinais or {}
end

local function emitir_sinal(entity, nome_item, quantidade)
  local cb = entity.get_or_create_control_behavior()
  local section = cb.get_section(1) or cb.add_section()
  if not section then return false, "Error accessing signal section." end

  local tipo = "item"
  if not prototypes.item[nome_item] then
    if prototypes.virtual_signal[nome_item] then
      tipo = "virtual"
    elseif prototypes.fluid[nome_item] then
      tipo = "fluid"
    else
      return false, "Unknown signal/item: " .. nome_item
    end
  end

  local slot_alvo = nil
  for i = 1, section.filters_count do
    local f = section.get_slot(i)
    if f and f.value and f.value.name == nome_item then
      slot_alvo = i
      break
    elseif (not f or not f.value) and not slot_alvo then
      slot_alvo = i
    end
  end

  if not slot_alvo then
    slot_alvo = section.filters_count + 1
  end

  section.set_slot(slot_alvo, {
    value = {type = tipo, name = nome_item, quality = "normal"},
    min = quantidade
  })
  return true, "Signal set: " .. nome_item .. " = " .. quantidade
end

local function limpar_emissao(entity)
  local cb = entity.get_or_create_control_behavior()
  local section = cb.get_section(1)
  if section then
    for i = 1, section.filters_count do
      section.clear_slot(i)
    end
  end
end

local function buscar_entidade_por_id(terminal, id_alvo, raio)
  raio = raio or 20
  local encontradas = terminal.surface.find_entities_filtered{
    position = terminal.position,
    radius = raio
  }
  for _, e in pairs(encontradas) do
    if e.valid and e.unit_number == id_alvo then
      return e
    end
  end
  return nil
end

local function resolver_alvos(terminal, alvo_str, raio, filtro_tipo)
  raio = raio or 20
  local data = get_terminal_data(terminal.unit_number)
  local encontrados = {}

  if alvo_str:sub(1, 1) == "@" then
    local nome_grupo = alvo_str:sub(2):lower()
    local ids = data.grupos[nome_grupo]
    if not ids then return nil, "Group @" .. nome_grupo .. " does not exist." end
    for _, id in pairs(ids) do
      local e = buscar_entidade_por_id(terminal, id, raio)
      if e and (not filtro_tipo or e.type == filtro_tipo) then
        table.insert(encontrados, e)
      end
    end
    return encontrados

  elseif alvo_str:sub(1, 5):lower() == "from:" then
    local rec_alvo = alvo_str:sub(6)
    local maquinas = terminal.surface.find_entities_filtered{
      position = terminal.position,
      radius = raio,
      type = "assembling-machine"
    }
    for _, m in pairs(maquinas) do
      local rec = m.get_recipe()
      if m.valid and rec and rec.name == rec_alvo then
        table.insert(encontrados, m)
      end
    end
    return encontrados

  elseif alvo_str:lower() == "all" then
    local tipos = filtro_tipo or {
      "assembling-machine",
      "furnace",
      "inserter",
      "container",
      "logistic-container",
      "mining-drill"
    }
    local lista = terminal.surface.find_entities_filtered{
      position = terminal.position,
      radius = raio,
      type = tipos
    }
    for _, e in pairs(lista) do
      if e.valid then table.insert(encontrados, e) end
    end
    return encontrados

  else
    for id_txt in alvo_str:gmatch("[^,]+") do
      local id = tonumber(id_txt)
      if id then
        local e = buscar_entidade_por_id(terminal, id, raio)
        if e and (not filtro_tipo or e.type == filtro_tipo) then
          table.insert(encontrados, e)
        end
      end
    end
    if #encontrados == 0 then
      return nil, "No valid entity found for: " .. alvo_str
    end
    return encontrados
  end
end

local function listar_inventario(inv, titulo)
  if not inv or not inv.valid then return nil end
  local contents = inv.get_contents()
  if not contents or next(contents) == nil then
    return titulo .. ": (empty)"
  end
  local itens = {}
  for _, entry in pairs(contents) do
    local nome = entry.name or "?"
    local qtd = entry.count or 0
    table.insert(itens, nome .. " x" .. qtd)
  end
  return titulo .. ": " .. table.concat(itens, ", ")
end

-- === WORLD VISUAL MARKERS (RENDERING) ===

local function limpar_hover_destaque(player_index)
  storage.hover_destaques = storage.hover_destaques or {}
  local objetos = storage.hover_destaques[player_index]
  if objetos then
    for _, obj in pairs(objetos) do
      if obj and obj.valid then
        obj.destroy()
      end
    end
    storage.hover_destaques[player_index] = nil
  end
end

local function destacar_entidade(entity, cor, texto, duracao_ticks)
  if not entity or not entity.valid then return end
  duracao_ticks = duracao_ticks or 300

  local caixa = entity.selection_box
  local lt = caixa.left_top
  local rb = caixa.right_bottom

  rendering.draw_rectangle{
    color = cor,
    width = 3,
    filled = false,
    left_top = {entity = entity, offset = {lt.x - entity.position.x, lt.y - entity.position.y}},
    right_bottom = {entity = entity, offset = {rb.x - entity.position.x, rb.y - entity.position.y}},
    surface = entity.surface,
    time_to_live = duracao_ticks
  }

  rendering.draw_text{
    text = texto,
    surface = entity.surface,
    target = {entity = entity, offset = {0, lt.y - entity.position.y - 0.6}},
    color = cor,
    scale = 1.2,
    alignment = "center",
    time_to_live = duracao_ticks
  }
end

local function marcar_area(terminal, raio, duracao_ticks)
  raio = raio or 15
  duracao_ticks = duracao_ticks or 900
  local tipos = {
    "assembling-machine",
    "furnace",
    "inserter",
    "container",
    "logistic-container",
    "mining-drill"
  }
  local encontradas = terminal.surface.find_entities_filtered{
    position = terminal.position,
    radius = raio,
    type = tipos
  }
  local count = 0
  for _, e in pairs(encontradas) do
    if e.valid and e.unit_number then
      local desligada = e.disabled_by_script
      local cor = desligada and {r = 1, g = 0.2, b = 0.2} or {r = 0.25, g = 0.95, b = 0.35}
      local status = desligada and "OFF" or "ON"
      destacar_entidade(e, cor, "#" .. e.unit_number .. " [" .. status .. "]", duracao_ticks)
      count = count + 1
    end
  end
  return count
end

-- === GROUP EXPORT / IMPORT ===

local function exportar_grupos(grupos)
  local partes = {}
  for nome, ids in pairs(grupos) do
    if #ids > 0 then
      table.insert(partes, nome .. ":" .. table.concat(ids, ","))
    end
  end
  table.sort(partes)
  if #partes == 0 then return "(no groups to export)" end
  return "NTGRP|" .. table.concat(partes, ";")
end

local function importar_grupos(data, str)
  local corpo = str:match("^NTGRP|(.+)$")
  if not corpo then
    return false, "Invalid format. Use the string generated by 'export' (NTGRP|...)."
  end
  local count = 0
  for bloco in corpo:gmatch("[^;]+") do
    local nome, lista = bloco:match("^([^:]+):(.+)$")
    if nome and lista then
      nome = nome:lower()
      local ids = {}
      for id_txt in lista:gmatch("[^,]+") do
        local id = tonumber(id_txt)
        if id then table.insert(ids, id) end
      end
      if #ids > 0 then
        data.grupos[nome] = ids
        count = count + 1
      end
    end
  end
  return true, count .. " group(s) imported successfully."
end

-- === TERMINAL COMMANDS ===

local executar_comando

executar_comando = function(entity, cmd_raw, profundidade)
  profundidade = profundidade or 0
  local cmd = cmd_raw:match("^%s*(.-)%s*$")
  if cmd == "" then return "" end

  local partes = {}
  for p in cmd:gmatch("%S+") do
    table.insert(partes, p)
  end

  local acao = partes[1]:lower()

  -- Power check (only allows help and clear when unpowered)
  if acao ~= "help" and acao ~= "clear" and not tem_energia(entity) then
    return "ERROR: Terminal #" .. entity.unit_number .. " [" .. entity.surface.name .. "] has no or low power."
  end

  if acao == "help" then
    return table.concat({
      "Wired circuit network commands:",
      "  ls                                - list signals on the network",
      "  get <name>                        - read the value of a signal",
      "  set <name> <value>                - emit a signal on the network",
      "  clear                             - clear log and reset outputs",
      "",
      "Local remote commands (same surface):",
      "  scan [radius] [type]              - list machines in the left panel",
      "  status [radius]                   - ON/OFF and bottleneck summary",
      "  ping <id>                         - draw line + circle to ID (3s)",
      "  mark <id|id1,id2|@group|all>      - highlight target(s) for 15s",
      "  mark radius <radius> / unmark     - mark by radius or clear markers",
      "  group <name> <id1,id2>            - save group (@name)",
      "  ungroup <name> / groups           - delete or list groups",
      "  export / import <string>          - export or import groups",
      "  copy <src> <target> [radius]      - copy recipe and ON/OFF state",
      "  recipe <target> <recipe> [radius] - change recipe",
      "  on <target> / off <target> [rad]  - turn machines on or off",
      "  inv <id>                          - inspect inventory",
      "",
      "Interplanetary network (between terminals):",
      "  nodes                             - list all terminals and planets",
      "  link <channel> / unlink           - join or leave a channel",
      "  channels                          - list active channels",
      "  msg <channel|id> <text>           - send message to another terminal",
      "  tx <channel> <signal> <value>     - publish signal to channel",
      "  rx <channel> [signal]             - read signals from channel",
      "  sync <channel> <signal>           - mirror channel signal locally",
      "  ssh <terminal_id> <command>       - run command on another terminal"
    }, "\n")

  -- === INTERPLANETARY NETWORK ===
  elseif acao == "nodes" then
    local linhas = {"Terminals on global network:"}
    local achou = false
    for _, surface in pairs(game.surfaces) do
      for _, e in pairs(surface.find_entities_filtered{name = "terminal-de-rede"}) do
        if e.valid and e.unit_number then
          achou = true
          local d = get_terminal_data(e.unit_number)
          local marca = (e.unit_number == entity.unit_number) and " (this)" or ""
          local energia_txt = tem_energia(e) and "[ON]" or "[NO POWER]"
          local canal_txt = d.canal and (" | channel: #" .. d.canal) or ""
          table.insert(linhas, string.format("  #%d [%s] %s%s%s", e.unit_number, surface.name, energia_txt, canal_txt, marca))
        end
      end
    end
    if not achou then return "(no terminals found)" end
    return table.concat(linhas, "\n")

  elseif acao == "link" then
    local nome = partes[2]
    if not nome then return "Usage: link <channel>" end
    local data = get_terminal_data(entity.unit_number)
    if data.canal and storage.canais and storage.canais[data.canal] then
      storage.canais[data.canal].membros[entity.unit_number] = nil
    end
    local canal, c_norm = get_canal(nome)
    canal.membros[entity.unit_number] = true
    data.canal = c_norm
    return "Connected to channel #" .. c_norm .. " (" .. entity.surface.name .. ")."

  elseif acao == "unlink" then
    local data = get_terminal_data(entity.unit_number)
    if not data.canal then return "This terminal is not linked to any channel." end
    local antigo = data.canal
    if storage.canais and storage.canais[antigo] then
      storage.canais[antigo].membros[entity.unit_number] = nil
    end
    data.canal = nil
    return "Disconnected from channel #" .. antigo .. "."

  elseif acao == "channels" then
    storage.canais = storage.canais or {}
    local linhas = {"Active channels:"}
    for nome, c in pairs(storage.canais) do
      local n_membros = 0
      for _ in pairs(c.membros) do n_membros = n_membros + 1 end
      local n_sinais = 0
      for _ in pairs(c.sinais) do n_sinais = n_sinais + 1 end
      table.insert(linhas, string.format("  #%s (%d terminals, %d signals)", nome, n_membros, n_sinais))
    end
    if #linhas == 1 then return "(no channels created)" end
    return table.concat(linhas, "\n")

  elseif acao == "msg" then
    local destino = partes[2]
    if not destino or not partes[3] then return "Usage: msg <channel|id> <message>" end
    local texto = cmd:match("^%S+%s+%S+%s+(.+)$") or ""
    local cabecalho = "[" .. entity.surface.name .. " #" .. entity.unit_number .. " -> " .. destino .. "]: " .. texto

    local id_num = tonumber(destino)
    if id_num then
      local alvo = encontrar_terminal_global(id_num)
      if not alvo then return "Terminal #" .. id_num .. " not found." end
      if not tem_energia(alvo) then
        return "Failed: terminal #" .. id_num .. " (" .. alvo.surface.name .. ") has no power."
      end
      local d_alvo = get_terminal_data(id_num)
      d_alvo.log = d_alvo.log .. cabecalho .. "\n"
      atualizar_log_se_aberto(id_num)
      game.print("[NET-LINK] " .. cabecalho)
      return "Message sent to #" .. id_num .. " (" .. alvo.surface.name .. ")."
    else
      local canal, c_norm = get_canal(destino)
      local enviados = 0
      local offline = 0
      for m_id in pairs(canal.membros) do
        if m_id ~= entity.unit_number then
          local t_m = encontrar_terminal_global(m_id)
          if t_m and tem_energia(t_m) then
            local d_m = get_terminal_data(m_id)
            d_m.log = d_m.log .. cabecalho .. "\n"
            atualizar_log_se_aberto(m_id)
            enviados = enviados + 1
          else
            offline = offline + 1
          end
        end
      end
      game.print("[NET-LINK #" .. c_norm .. "] " .. cabecalho)
      local extra = (offline > 0) and (" | " .. offline .. " offline") or ""
      return "Message broadcast to channel #" .. c_norm .. " (" .. enviados .. " delivered" .. extra .. ")."
    end

  elseif acao == "tx" then
    local nome_canal = partes[2]
    local sinal = partes[3]
    local val = tonumber(partes[4])
    if not nome_canal or not sinal or not val then
      return "Usage: tx <channel> <signal> <value>"
    end
    local canal, c_norm = get_canal(nome_canal)
    canal.sinais[sinal] = val
    return "TX #" .. c_norm .. ": " .. sinal .. " = " .. val

  elseif acao == "rx" then
    local nome_canal = partes[2]
    local sinal_alvo = partes[3]
    if not nome_canal then return "Usage: rx <channel> [signal]" end
    local canal, c_norm = get_canal(nome_canal)
    if sinal_alvo then
      return "RX #" .. c_norm .. " " .. sinal_alvo .. " = " .. (canal.sinais[sinal_alvo] or 0)
    end
    local linhas = {"RX #" .. c_norm .. ":"}
    for k, v in pairs(canal.sinais) do
      table.insert(linhas, "  " .. k .. " = " .. v)
    end
    if #linhas == 1 then return "Channel #" .. c_norm .. " has no published signals." end
    return table.concat(linhas, "\n")

  elseif acao == "sync" then
    local nome_canal = partes[2]
    local sinal = partes[3]
    if not nome_canal or not sinal then return "Usage: sync <channel> <signal>" end
    local canal, c_norm = get_canal(nome_canal)
    local val = canal.sinais[sinal] or 0
    local _, msg = emitir_sinal(entity, sinal, val)
    return "SYNC #" .. c_norm .. " -> " .. msg

  elseif acao == "ssh" then
    if profundidade >= 2 then return "Error: nested SSH is not allowed." end
    local id_remoto = tonumber(partes[2])
    if not id_remoto or not partes[3] then
      return "Usage: ssh <terminal_id> <command>"
    end
    local cmd_remoto = cmd:match("^%S+%s+%S+%s+(.+)$") or ""
    if id_remoto == entity.unit_number then
      return executar_comando(entity, cmd_remoto, profundidade + 1)
    end
    local remoto = encontrar_terminal_global(id_remoto)
    if not remoto then
      return "Terminal #" .. id_remoto .. " not found on any surface."
    end
    if not tem_energia(remoto) then
      return "Error: terminal #" .. id_remoto .. " [" .. remoto.surface.name .. "] is offline (no power)."
    end
    local resposta = executar_comando(remoto, cmd_remoto, profundidade + 1)
    return "[SSH #" .. id_remoto .. " @ " .. remoto.surface.name .. "]\n" .. resposta

  -- === LOCAL COMMANDS ===
  elseif acao == "ls" then
    local sinais = ler_rede(entity)
    if #sinais == 0 then return "(no signals on network)" end
    local linhas = {}
    for _, s in pairs(sinais) do
      table.insert(linhas, s.signal.name .. ": " .. s.count)
    end
    return table.concat(linhas, "\n")

  elseif acao == "get" then
    local alvo = partes[2]
    if not alvo then return "Usage: get <name>" end
    for _, s in pairs(ler_rede(entity)) do
      if s.signal.name == alvo then return alvo .. " = " .. s.count end
    end
    return alvo .. " = 0"

  elseif acao == "set" then
    local alvo = partes[2]
    local val = tonumber(partes[3])
    if not alvo or not val then return "Usage: set <name> <number>" end
    local _, msg = emitir_sinal(entity, alvo, val)
    return msg

  elseif acao == "clear" then
    limpar_emissao(entity)
    local data = get_terminal_data(entity.unit_number)
    data.log = ""
    return "Terminal and outputs cleared."

  elseif acao == "scan" then
    local raio = tonumber(partes[2]) or 15
    local filtro_tipo = partes[3]
    local tipos = filtro_tipo and filtro_tipo or {
      "assembling-machine",
      "furnace",
      "inserter",
      "container",
      "logistic-container",
      "mining-drill"
    }
    local encontradas = entity.surface.find_entities_filtered{
      position = entity.position,
      radius = raio,
      type = tipos
    }
    local data = get_terminal_data(entity.unit_number)
    data.ultimos_ids = {}
    if #encontradas == 0 then
      local extra = filtro_tipo and (" of type '" .. filtro_tipo .. "'") or ""
      return "No entities" .. extra .. " found within " .. raio .. " tiles."
    end
    local titulo = filtro_tipo and ("Entities [" .. filtro_tipo .. "] (radius " .. raio .. "):") or ("Entities (radius " .. raio .. "):")
    local linhas = {titulo}
    for _, e in pairs(encontradas) do
      if e.valid and e.unit_number then
        local estado = (not e.disabled_by_script) and "ON" or "OFF"
        local rec_txt = ""
        if e.type == "assembling-machine" then
          local rec = e.get_recipe()
          rec_txt = " | rec: " .. (rec and rec.name or "none")
        end
        table.insert(linhas, string.format("  #%d [%s] %s (%s)%s", e.unit_number, e.type, e.name, estado, rec_txt))
        table.insert(data.ultimos_ids, {id = e.unit_number, name = e.name, status = estado})
      end
    end
    return table.concat(linhas, "\n")

  elseif acao == "status" then
    local raio = tonumber(partes[2]) or 15
    local tipos = {"assembling-machine", "furnace", "mining-drill", "inserter"}
    local encontradas = entity.surface.find_entities_filtered{
      position = entity.position,
      radius = raio,
      type = tipos
    }
    if #encontradas == 0 then
      return "No machines found within " .. raio .. " tiles."
    end
    local total, on, off = 0, 0, 0
    local sem_insumo, saida_cheia, sem_receita, sem_energia = 0, 0, 0, 0
    local es = defines.entity_status

    for _, e in pairs(encontradas) do
      if e.valid then
        total = total + 1
        if e.disabled_by_script then
          off = off + 1
        else
          on = on + 1
          local st = e.status
          if st == es.no_ingredients or st == es.no_fuel then
            sem_insumo = sem_insumo + 1
          elseif st == es.full_output then
            saida_cheia = saida_cheia + 1
          elseif st == es.no_recipe then
            sem_receita = sem_receita + 1
          elseif st == es.no_power or st == es.low_power then
            sem_energia = sem_energia + 1
          end
        end
      end
    end

    return table.concat({
      "Status [" .. entity.surface.name .. "] (radius " .. raio .. "): " .. total .. " machine(s)",
      "  ON: " .. on .. " | OFF: " .. off,
      "  No ingredients/fuel: " .. sem_insumo,
      "  Output full: " .. saida_cheia,
      "  No recipe: " .. sem_receita,
      "  No/low power: " .. sem_energia
    }, "\n")

  elseif acao == "ping" then
    local id = tonumber(partes[2])
    if not id then return "Usage: ping <id>" end
    local alvo = buscar_entidade_por_id(entity, id, 60)
    if not alvo then return "Entity #" .. id .. " not found in range." end

    local caixa = alvo.selection_box
    local largura = (caixa.right_bottom.x - caixa.left_top.x) / 2
    local altura = (caixa.right_bottom.y - caixa.left_top.y) / 2
    local raio_circulo = math.max(largura, altura) + 0.55

    rendering.draw_line{
      color = {r = 1, g = 0.2, b = 0.9},
      width = 3,
      from = entity,
      to = alvo,
      surface = alvo.surface,
      time_to_live = 180
    }
    rendering.draw_circle{
      color = {r = 1, g = 0.2, b = 0.9},
      radius = raio_circulo,
      width = 5,
      filled = false,
      target = alvo,
      surface = alvo.surface,
      time_to_live = 180
    }
    rendering.draw_text{
      text = "PING #" .. alvo.unit_number .. " (" .. alvo.name .. ")",
      surface = alvo.surface,
      target = {entity = alvo, offset = {0, -(raio_circulo + 0.5)}},
      color = {r = 1, g = 0.2, b = 0.9},
      scale = 1.4,
      alignment = "center",
      time_to_live = 180
    }
    return "Ping sent to #" .. id .. " (" .. alvo.name .. ") for 3s."

  elseif acao == "mark" then
    local arg2 = partes[2]
    if not arg2 then
      local n = marcar_area(entity, 15, 900)
      return n .. " entity(s) marked within 15 tiles for 15s."
    elseif arg2:lower() == "radius" or arg2:lower() == "raio" then
      local raio = tonumber(partes[3]) or 15
      local n = marcar_area(entity, raio, 900)
      return n .. " entity(s) marked within " .. raio .. " tiles for 15s."
    else
      local raio = tonumber(partes[3]) or 40
      local alvos, erro = resolver_alvos(entity, arg2, raio)
      if not alvos then return erro end
      for _, e in pairs(alvos) do
        local desligada = e.disabled_by_script
        local cor = desligada and {r = 1, g = 0.2, b = 0.2} or {r = 0.25, g = 0.95, b = 0.35}
        local status = desligada and "OFF" or "ON"
        destacar_entidade(e, cor, "#" .. e.unit_number .. " [" .. status .. "]", 900)
      end
      return #alvos .. " entity(s) marked on the map for 15s."
    end

  elseif acao == "unmark" then
    rendering.clear("terminal-rede")
    return "Visual markers cleared."

  elseif acao == "group" then
    local nome_grupo = partes[2] and partes[2]:lower()
    local lista_ids = partes[3]
    if not nome_grupo or not lista_ids then
      return "Usage: group <name> <id1,id2,id3>"
    end
    local ids = {}
    for id_txt in lista_ids:gmatch("[^,]+") do
      local id = tonumber(id_txt)
      if id then table.insert(ids, id) end
    end
    if #ids == 0 then return "No valid IDs provided." end
    local data = get_terminal_data(entity.unit_number)
    data.grupos[nome_grupo] = ids
    return "Group @" .. nome_grupo .. " saved with " .. #ids .. " entity(s)."

  elseif acao == "ungroup" then
    local nome_grupo = partes[2] and partes[2]:lower()
    if not nome_grupo then return "Usage: ungroup <name>" end
    local data = get_terminal_data(entity.unit_number)
    if data.grupos[nome_grupo] then
      data.grupos[nome_grupo] = nil
      return "Group @" .. nome_grupo .. " removed."
    else
      return "Group @" .. nome_grupo .. " does not exist."
    end

  elseif acao == "groups" then
    local data = get_terminal_data(entity.unit_number)
    local linhas = {"Saved groups:"}
    for nome, ids in pairs(data.grupos) do
      table.insert(linhas, "  @" .. nome .. ": " .. table.concat(ids, ","))
    end
    if #linhas == 1 then return "(no saved groups)" end
    return table.concat(linhas, "\n")

  elseif acao == "export" then
    local data = get_terminal_data(entity.unit_number)
    return exportar_grupos(data.grupos)

  elseif acao == "import" then
    local str = partes[2]
    if not str then return "Usage: import <NTGRP|...>" end
    local data = get_terminal_data(entity.unit_number)
    local _, msg = importar_grupos(data, str)
    return msg

  elseif acao == "copy" then
    local id_origem = tonumber(partes[2])
    local alvo_str = partes[3]
    local raio = tonumber(partes[4]) or 20
    if not id_origem or not alvo_str then
      return "Usage: copy <source_id> <id|id1,id2|@group|from:rec|all> [radius]"
    end
    local origem = buscar_entidade_por_id(entity, id_origem, 40)
    if not origem then return "Source #" .. id_origem .. " not found." end

    local rec = (origem.type == "assembling-machine") and origem.get_recipe() or nil
    local rec_nome = rec and rec.name or nil
    local desligada = origem.disabled_by_script

    local alvos, erro = resolver_alvos(entity, alvo_str, raio)
    if not alvos then return erro end
    local count = 0
    for _, m in pairs(alvos) do
      if m.unit_number ~= origem.unit_number then
        m.disabled_by_script = desligada
        if rec_nome and m.type == "assembling-machine" then
          m.set_recipe(rec_nome)
        end
        destacar_entidade(m, {r = 0.3, g = 0.9, b = 0.9}, "#" .. m.unit_number .. " [COPY]", 240)
        count = count + 1
      end
    end
    return count .. " entity(s) copied from #" .. id_origem .. (rec_nome and (" (rec: " .. rec_nome .. ")") or "") .. "."

  elseif acao == "recipe" then
    local alvo_str = partes[2]
    local nome_receita = partes[3]
    local raio = tonumber(partes[4]) or 20
    if not alvo_str or not nome_receita then
      return "Usage: recipe <id|id1,id2|@group|from:rec|all> <recipe> [radius]"
    end
    if not prototypes.recipe[nome_receita] then
      return "Unknown recipe: " .. nome_receita
    end
    local alvos, erro = resolver_alvos(entity, alvo_str, raio, "assembling-machine")
    if not alvos then return erro end
    for _, m in pairs(alvos) do
      m.set_recipe(nome_receita)
      destacar_entidade(m, {r = 0.2, g = 0.8, b = 1}, "#" .. m.unit_number .. " REC: " .. nome_receita, 360)
    end
    return #alvos .. " machine(s) updated to: " .. nome_receita

  elseif acao == "on" or acao == "off" then
    local alvo_str = partes[2]
    local raio = tonumber(partes[3]) or 20
    if not alvo_str then
      return "Usage: " .. acao .. " <id|id1,id2|@group|from:rec|all> [radius]"
    end
    local alvos, erro = resolver_alvos(entity, alvo_str, raio)
    if not alvos then return erro end
    local cor = (acao == "on") and {r = 0.25, g = 0.95, b = 0.35} or {r = 1, g = 0.2, b = 0.2}
    for _, m in pairs(alvos) do
      m.disabled_by_script = (acao == "off")
      destacar_entidade(m, cor, "#" .. m.unit_number .. " [" .. acao:upper() .. "]", 360)
    end
    return #alvos .. " entity(s) turned " .. (acao == "on" and "ON." or "OFF.")

  elseif acao == "inv" then
    local id = tonumber(partes[2])
    if not id then return "Usage: inv <id>" end
    local alvo = buscar_entidade_por_id(entity, id, 20)
    if not alvo then return "Entity #" .. id .. " not found in range." end

    destacar_entidade(alvo, {r = 1, g = 0.85, b = 0.2}, "#" .. id .. " [INV]", 240)

    local saida = {"Inventory of #" .. id .. " (" .. alvo.name .. "):"}
    if alvo.type == "container" or alvo.type == "logistic-container" then
      local s = listar_inventario(alvo.get_inventory(defines.inventory.chest), "  Chest")
      if s then table.insert(saida, s) end
    elseif alvo.type == "furnace" or alvo.type == "assembling-machine" then
      local idx_in = defines.inventory.crafter_input or defines.inventory.assembling_machine_input
      local inv_in = idx_in and alvo.get_inventory(idx_in) or nil
      local inv_out = alvo.get_output_inventory()
      local inv_fuel = alvo.get_fuel_inventory()
      if inv_in then table.insert(saida, listar_inventario(inv_in, "  Input")) end
      if inv_out then table.insert(saida, listar_inventario(inv_out, "  Output")) end
      if inv_fuel then table.insert(saida, listar_inventario(inv_fuel, "  Fuel")) end
    else
      local s = listar_inventario(alvo.get_output_inventory(), "  Output")
      table.insert(saida, s or "  (no compatible inventory)")
    end
    return table.concat(saida, "\n")

  else
    return "Unknown command: " .. acao .. " (type 'help')"
  end
end

-- === UI HELPERS (IDs ON LEFT, CATALOG ON RIGHT) ===

local function colar_no_input(frame, texto)
  local input = frame.terminal_main_flow.terminal_cmd_pane.terminal_input_flow.terminal_cmd_input
  if input.text == "" or input.text:sub(-1) == " " or input.text:sub(-1) == "," then
    input.text = input.text .. texto
  else
    input.text = input.text .. " " .. texto
  end
  input.focus()
end

local function atualizar_botoes_ids(frame, unit_number)
  local scroll = frame.terminal_main_flow.terminal_left_pane.terminal_id_scroll
  if not scroll then return end
  scroll.clear()

  local data = get_terminal_data(unit_number)
  local ids = data.ultimos_ids or {}
  if #ids == 0 then
    local lbl = scroll.add{type = "label", caption = "Run 'scan'"}
    lbl.style.font = "default-small"
    lbl.style.font_color = {r = 0.5, g = 0.7, b = 0.5}
    return
  end

  for i = 1, #ids do
    local entry = ids[i]
    local b = scroll.add{
      type = "button",
      name = "quick_id_" .. entry.id,
      caption = "#" .. entry.id .. " [" .. (entry.status or "ON") .. "]",
      tooltip = entry.name .. " (hover to highlight | click to paste)",
      tags = {id_val = tostring(entry.id)},
      raise_hover_events = true,
      style = "terminal_crt_button"
    }
    b.style.horizontally_stretchable = true
    b.style.horizontal_align = "left"
    b.style.font = "default-small"
    b.style.minimal_height = 22
  end

  scroll.scroll_to_top()
end

local function preencher_catalogo(frame, categoria, filtro)
  local scroll = frame.terminal_main_flow.terminal_side_pane.terminal_catalog_scroll
  if not scroll then return end
  scroll.clear()

  local busca = (filtro or ""):lower()
  local fonte = prototypes.item
  if categoria == "recipe" then
    fonte = prototypes.recipe
  elseif categoria == "virtual" then
    fonte = prototypes.virtual_signal
  elseif categoria == "fluid" then
    fonte = prototypes.fluid
  end

  local nomes = {}
  for name, proto in pairs(fonte) do
    local ignorar = proto.hidden or (categoria == "item" and proto.parameter)
    if not ignorar then
      if busca == "" or name:lower():find(busca, 1, true) then
        table.insert(nomes, name)
      end
    end
  end
  table.sort(nomes)

  local limite = math.min(#nomes, 120)
  for i = 1, limite do
    local nome = nomes[i]
    local btn = scroll.add{
      type = "button",
      name = "cat_item_" .. i,
      caption = nome,
      tags = {item_name = nome},
      style = "terminal_crt_button"
    }
    btn.style.horizontally_stretchable = true
    btn.style.horizontal_align = "left"
    btn.style.font = "default-small"
    btn.style.minimal_height = 22
  end

  if #nomes == 0 then
    local lbl = scroll.add{type = "label", caption = "(no results)"}
    lbl.style.font_color = {r = 0.25, g = 0.95, b = 0.35}
  elseif #nomes > limite then
    local lbl = scroll.add{
      type = "label",
      caption = "... +" .. (#nomes - limite) .. " (use search)"
    }
    lbl.style.font_color = {r = 0.6, g = 0.85, b = 0.6}
    lbl.style.font = "default-small"
  end

  scroll.scroll_to_top()
end

-- === GRAPHICAL INTERFACE (IDs LEFT | CMD CENTER | CATALOG RIGHT) ===

local function abrir_terminal(player, entity)
  limpar_hover_destaque(player.index)
  if player.gui.screen.terminal_rede_frame then
    player.gui.screen.terminal_rede_frame.destroy()
  end

  local data = get_terminal_data(entity.unit_number)
  data.hist_pos = #data.historico + 1

  local frame = player.gui.screen.add{
    type = "frame",
    name = "terminal_rede_frame",
    direction = "vertical",
    style = "terminal_crt_frame"
  }
  frame.tags = {unit_number = entity.unit_number, catalog_cat = "item"}
  frame.auto_center = true

  -- Draggable title bar
  local title_bar = frame.add{type = "flow", direction = "horizontal"}
  title_bar.drag_target = frame
  title_bar.style.vertical_align = "center"
  title_bar.style.bottom_margin = 6

  local status_energia = tem_energia(entity) and "" or " [NO POWER]"
  local titulo = title_bar.add{
    type = "label",
    caption = "NET-TERM // " .. entity.surface.name:upper() .. " // NODE #" .. entity.unit_number .. status_energia
  }
  titulo.style.font = "default-bold"
  titulo.style.font_color = tem_energia(entity) and {r = 0.25, g = 0.95, b = 0.35} or {r = 1, g = 0.25, b = 0.25}
  titulo.drag_target = frame

  local spacer = title_bar.add{type = "empty-widget"}
  spacer.style.horizontally_stretchable = true
  spacer.style.height = 20
  spacer.drag_target = frame

  title_bar.add{
    type = "button",
    name = "terminal_close_btn",
    caption = "X",
    style = "terminal_crt_button"
  }

  local main_flow = frame.add{
    type = "flow",
    name = "terminal_main_flow",
    direction = "horizontal"
  }
  main_flow.style.horizontal_spacing = 10

  -- === LEFT SIDE: IDs TAB ===
  local left_pane = main_flow.add{
    type = "flow",
    name = "terminal_left_pane",
    direction = "vertical"
  }
  left_pane.style.width = 140

  local left_title = left_pane.add{type = "label", caption = "IDs (hover to view)"}
  left_title.style.font = "default-small-bold"
  left_title.style.font_color = {r = 0.25, g = 0.95, b = 0.35}
  left_title.style.bottom_margin = 4

  local id_scroll = left_pane.add{
    type = "scroll-pane",
    name = "terminal_id_scroll",
    horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto"
  }
  id_scroll.style.minimal_height = 315
  id_scroll.style.maximal_height = 315
  id_scroll.style.horizontally_stretchable = true
  atualizar_botoes_ids(frame, entity.unit_number)

  -- === CENTER: CMD ===
  local cmd_pane = main_flow.add{
    type = "flow",
    name = "terminal_cmd_pane",
    direction = "vertical"
  }

  local scroll = cmd_pane.add{
    type = "scroll-pane",
    name = "terminal_scroll",
    horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto"
  }
  scroll.style.minimal_width = 520
  scroll.style.minimal_height = 290
  scroll.style.maximal_height = 290

  local log_box = scroll.add{
    type = "text-box",
    name = "terminal_log",
    text = data.log,
    read_only = true,
    style = "terminal_crt_log"
  }
  log_box.word_wrap = true
  scroll.scroll_to_bottom()

  -- Input row + history ▲/▼ + RUN
  local input_flow = cmd_pane.add{
    type = "flow",
    name = "terminal_input_flow",
    direction = "horizontal"
  }
  input_flow.style.vertical_align = "center"
  input_flow.style.top_margin = 6

  local prompt = input_flow.add{type = "label", caption = "root@net:~$"}
  prompt.style.font = "default-bold"
  prompt.style.font_color = {r = 0.25, g = 0.95, b = 0.35}
  prompt.style.right_margin = 6

  local cmd_input = input_flow.add{
    type = "textfield",
    name = "terminal_cmd_input",
    lose_focus_on_confirm = false,
    style = "terminal_crt_input"
  }
  cmd_input.style.horizontally_stretchable = true
  cmd_input.focus()

  local btn_up = input_flow.add{
    type = "button",
    name = "terminal_hist_up",
    caption = "▲",
    tooltip = "Previous command",
    style = "terminal_crt_button"
  }
  btn_up.style.minimal_width = 28
  btn_up.style.padding = 2

  local btn_down = input_flow.add{
    type = "button",
    name = "terminal_hist_down",
    caption = "▼",
    tooltip = "Next command",
    style = "terminal_crt_button"
  }
  btn_down.style.minimal_width = 28
  btn_down.style.padding = 2

  input_flow.add{
    type = "button",
    name = "terminal_run_btn",
    caption = "RUN",
    style = "terminal_crt_button"
  }

  -- === RIGHT SIDE: ITEM CATALOG ===
  local side_pane = main_flow.add{
    type = "flow",
    name = "terminal_side_pane",
    direction = "vertical"
  }
  side_pane.style.width = 230

  local side_title = side_pane.add{type = "label", caption = "CATALOG (click to paste)"}
  side_title.style.font = "default-small-bold"
  side_title.style.font_color = {r = 0.25, g = 0.95, b = 0.35}
  side_title.style.bottom_margin = 4

  local tab_flow = side_pane.add{type = "flow", direction = "horizontal"}
  tab_flow.style.horizontal_spacing = 2
  tab_flow.style.bottom_margin = 4
  local abas = {
    {id = "cat_tab_item", txt = "ITEMS"},
    {id = "cat_tab_recipe", txt = "REC"},
    {id = "cat_tab_virtual", txt = "SIG"},
    {id = "cat_tab_fluid", txt = "FLUID"}
  }
  for _, aba in pairs(abas) do
    local b = tab_flow.add{
      type = "button",
      name = aba.id,
      caption = aba.txt,
      style = "terminal_crt_button"
    }
    b.style.font = "default-small"
    b.style.minimal_width = 50
    b.style.padding = 2
  end

  local search = side_pane.add{
    type = "textfield",
    name = "terminal_catalog_search",
    style = "terminal_crt_input"
  }
  search.style.horizontally_stretchable = true
  search.style.bottom_margin = 4

  local cat_scroll = side_pane.add{
    type = "scroll-pane",
    name = "terminal_catalog_scroll",
    horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto"
  }
  cat_scroll.style.minimal_height = 250
  cat_scroll.style.maximal_height = 250
  cat_scroll.style.horizontally_stretchable = true

  preencher_catalogo(frame, "item", "")

  player.opened = frame
end

-- === EVENTS ===

script.on_event(defines.events.on_gui_opened, function(event)
  local player = game.get_player(event.player_index)
  if event.entity and event.entity.valid and event.entity.name == "terminal-de-rede" then
    abrir_terminal(player, event.entity)
  end
end)

local function processar_envio(player)
  local frame = player.gui.screen.terminal_rede_frame
  if not frame then return end

  local unit_number = frame.tags.unit_number
  local entity = encontrar_terminal_global(unit_number)
  if not entity or not entity.valid then return end

  local cmd_pane = frame.terminal_main_flow.terminal_cmd_pane
  local input = cmd_pane.terminal_input_flow.terminal_cmd_input
  local cmd = input.text
  input.text = ""

  local data = get_terminal_data(unit_number)
  local cmd_limpo = cmd:match("^%s*(.-)%s*$")
  if cmd_limpo ~= "" then
    if data.historico[#data.historico] ~= cmd_limpo then
      table.insert(data.historico, cmd_limpo)
      if #data.historico > 50 then table.remove(data.historico, 1) end
    end
    data.hist_pos = #data.historico + 1
  end

  local resposta = executar_comando(entity, cmd, 0)

  local eh_clear = cmd_limpo:lower() == "clear"
  if not eh_clear then
    data.log = data.log .. "root@net:~$ " .. cmd .. "\n"
  end
  if resposta ~= "" then
    data.log = data.log .. resposta .. "\n"
  end

  local scroll = cmd_pane.terminal_scroll
  if eh_clear then
    if scroll.terminal_log then scroll.terminal_log.destroy() end
    local novo_log = scroll.add{
      type = "text-box",
      name = "terminal_log",
      text = data.log,
      read_only = true,
      style = "terminal_crt_log"
    }
    novo_log.word_wrap = true
    scroll.scroll_to_top()
  else
    scroll.terminal_log.text = data.log
    scroll.scroll_to_bottom()
  end

  if cmd_limpo:lower():sub(1, 4) == "scan" then
    atualizar_botoes_ids(frame, unit_number)
  end
end

script.on_event(defines.events.on_gui_confirmed, function(event)
  if event.element and event.element.name == "terminal_cmd_input" then
    processar_envio(game.get_player(event.player_index))
  end
end)

script.on_event(defines.events.on_gui_text_changed, function(event)
  if event.element and event.element.name == "terminal_catalog_search" then
    local player = game.get_player(event.player_index)
    local frame = player.gui.screen.terminal_rede_frame
    if not frame then return end
    preencher_catalogo(frame, frame.tags.catalog_cat or "item", event.element.text)
  end
end)

script.on_event(defines.events.on_gui_hover, function(event)
  local elem = event.element
  if not elem or not elem.valid then return end
  if elem.name:sub(1, 9) ~= "quick_id_" then return end

  local player = game.get_player(event.player_index)
  local frame = player.gui.screen.terminal_rede_frame
  if not frame then return end

  local id_alvo = tonumber(elem.tags and elem.tags.id_val)
  if not id_alvo then return end

  limpar_hover_destaque(event.player_index)

  local terminal = encontrar_terminal_global(frame.tags.unit_number)
  if not terminal or not terminal.valid then return end

  local alvo = buscar_entidade_por_id(terminal, id_alvo, 40)
  if not alvo or not alvo.valid then return end

  local caixa = alvo.selection_box
  local largura = (caixa.right_bottom.x - caixa.left_top.x) / 2
  local altura = (caixa.right_bottom.y - caixa.left_top.y) / 2
  local raio_circulo = math.max(largura, altura) + 0.45

  local circulo = rendering.draw_circle{
    color = {r = 1, g = 0.9, b = 0.1},
    radius = raio_circulo,
    width = 4,
    filled = false,
    target = alvo,
    surface = alvo.surface,
    players = {player}
  }

  local texto = rendering.draw_text{
    text = "#" .. alvo.unit_number .. " (" .. alvo.name .. ")",
    surface = alvo.surface,
    target = {entity = alvo, offset = {0, -(raio_circulo + 0.4)}},
    color = {r = 1, g = 0.9, b = 0.1},
    scale = 1.25,
    alignment = "center",
    players = {player}
  }

  storage.hover_destaques[event.player_index] = {circulo, texto}
end)

script.on_event(defines.events.on_gui_leave, function(event)
  local elem = event.element
  if elem and elem.valid and elem.name:sub(1, 9) == "quick_id_" then
    limpar_hover_destaque(event.player_index)
  end
end)

script.on_event(defines.events.on_gui_click, function(event)
  local player = game.get_player(event.player_index)
  local frame = player.gui.screen.terminal_rede_frame
  local name = event.element.name

  if name == "terminal_run_btn" then
    processar_envio(player)
  elseif name == "terminal_close_btn" then
    limpar_hover_destaque(event.player_index)
    if frame then frame.destroy() end
  elseif frame and (name == "terminal_hist_up" or name == "terminal_hist_down") then
    local data = get_terminal_data(frame.tags.unit_number)
    local input = frame.terminal_main_flow.terminal_cmd_pane.terminal_input_flow.terminal_cmd_input
    if #data.historico == 0 then return end
    if name == "terminal_hist_up" then
      data.hist_pos = math.max(1, data.hist_pos - 1)
      input.text = data.historico[data.hist_pos] or ""
    else
      data.hist_pos = math.min(#data.historico + 1, data.hist_pos + 1)
      input.text = data.historico[data.hist_pos] or ""
    end
    input.focus()
  elseif frame and (name == "cat_tab_item" or name == "cat_tab_recipe" or name == "cat_tab_virtual" or name == "cat_tab_fluid") then
    local cat = name:gsub("cat_tab_", "")
    local tags = frame.tags
    tags.catalog_cat = cat
    frame.tags = tags
    local busca = frame.terminal_main_flow.terminal_side_pane.terminal_catalog_search.text
    preencher_catalogo(frame, cat, busca)
  elseif frame and name:sub(1, 9) == "cat_item_" then
    local item_name = event.element.tags and event.element.tags.item_name
    if item_name then colar_no_input(frame, item_name) end
  elseif frame and name:sub(1, 9) == "quick_id_" then
    local id_val = event.element.tags and event.element.tags.id_val
    if id_val then colar_no_input(frame, id_val) end
  end
end)

script.on_event(defines.events.on_gui_closed, function(event)
  if event.element and event.element.name == "terminal_rede_frame" then
    limpar_hover_destaque(event.player_index)
    event.element.destroy()
  end
end)
