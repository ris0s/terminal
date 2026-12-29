local entity = table.deepcopy(data.raw["constant-combinator"]["constant-combinator"])
entity.name = "terminal-de-rede"
entity.minable.result = "terminal-de-rede"
entity.icon = "__terminal-rede__/graphics/icone-terminal.png"
entity.icon_size = 32

-- Sprite no chão (32x32 com scale 1 encaixa certinho no bloco 1x1)
local sprite_camada = {
  filename = "__terminal-rede__/graphics/sprite-terminal.png",
  width = 32,
  height = 32,
  scale = 1,
  shift = {0, 0}
}

entity.sprites = {
  north = { layers = { sprite_camada } },
  east  = { layers = { sprite_camada } },
  south = { layers = { sprite_camada } },
  west  = { layers = { sprite_camada } }
}

-- Remove as luzinhas antigas do combinador constante
entity.activity_led_sprites = {
  north = util.empty_sprite(),
  east  = util.empty_sprite(),
  south = util.empty_sprite(),
  west  = util.empty_sprite()
}

-- Item no inventário (32x32)
local item = table.deepcopy(data.raw["item"]["constant-combinator"])
item.name = "terminal-de-rede"
item.place_result = "terminal-de-rede"
item.icon = "__terminal-rede__/graphics/icone-terminal.png"
item.icon_size = 32
item.order = "z[terminal-de-rede]"

-- Receita
local recipe = {
  type = "recipe",
  name = "terminal-de-rede",
  enabled = true,
  ingredients = {
    {type = "item", name = "electronic-circuit", amount = 5},
    {type = "item", name = "iron-plate", amount = 5}
  },
  results = {
    {type = "item", name = "terminal-de-rede", amount = 1}
  }
}

data:extend({entity, item, recipe})

-- Estilos do HUD próprio usando hud-terminal.png (256x256)
local styles = data.raw["gui-style"]["default"]

styles.terminal_crt_frame = {
  type = "frame_style",
  graphical_set = {
    base = {
      type = "composition",
      filename = "__terminal-rede__/graphics/hud-terminal.png",
      position = {0, 0},
      size = {256, 256},
      corner_size = 16
    }
  },
  top_padding = 18,
  bottom_padding = 18,
  left_padding = 18,
  right_padding = 18
}

-- Log transparente para exibir sua arte hud-terminal.png por trás
styles.terminal_crt_log = {
  type = "textbox_style",
  font = "default-semibold",
  font_color = {r = 0.25, g = 0.95, b = 0.35},
  default_background = util.empty_sprite(),
  active_background = util.empty_sprite(),
  minimal_width = 560,
  minimal_height = 300,
  padding = 6
}

styles.terminal_crt_input = {
  type = "textbox_style",
  font = "default-semibold",
  font_color = {r = 0.4, g = 1.0, b = 0.45},
  default_background = {
    type = "composition",
    filename = "__core__/graphics/gui-new.png",
    position = {0, 0},
    corner_size = 4,
    tint = {r = 0.02, g = 0.05, b = 0.02, a = 0.85}
  },
  active_background = {
    type = "composition",
    filename = "__core__/graphics/gui-new.png",
    position = {0, 0},
    corner_size = 4,
    tint = {r = 0.03, g = 0.08, b = 0.03, a = 0.95}
  },
  minimal_height = 28,
  horizontally_stretchable = "on"
}

styles.terminal_crt_button = {
  type = "button_style",
  font = "default-bold",
  default_font_color = {r = 0.25, g = 0.95, b = 0.35},
  hovered_font_color = {r = 0.02, g = 0.05, b = 0.02},
  default_graphical_set = {
    base = {
      type = "composition",
      filename = "__core__/graphics/gui-new.png",
      position = {0, 0},
      corner_size = 4,
      tint = {r = 0.05, g = 0.14, b = 0.06, a = 1}
    }
  },
  hovered_graphical_set = {
    base = {
      type = "composition",
      filename = "__core__/graphics/gui-new.png",
      position = {0, 0},
      corner_size = 4,
      tint = {r = 0.25, g = 0.95, b = 0.35, a = 1}
    }
  },
  minimal_height = 28,
  left_padding = 10,
  right_padding = 10
}
