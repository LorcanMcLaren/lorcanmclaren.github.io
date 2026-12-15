-- PDF only: keep wide tables (mostly pandas output) inside the page margins.
-- Long cells wrap, and tables that are still too wide are split into stacked
-- blocks of columns, each repeating the first (index) column.

local NORMAL = 78    -- characters that fit on a line at normal size
local SMALL  = 92    -- characters that fit at \footnotesize
local CAP    = 34    -- widest a single column may be before its text wraps
local PAD    = 2     -- space between columns, in characters

if not FORMAT:match("latex") then return {} end

local function text_len(cell)
  return utf8.len(pandoc.utils.stringify(cell.contents)) or 0
end

-- Let long unbroken strings (paths, snake_case names) wrap at separators
local function breakable(blocks)
  return blocks:walk({
    Str = function(s)
      if (utf8.len(s.text) or 0) < 13 then return nil end
      local out = pandoc.Inlines({})
      for piece, sep in s.text:gmatch("([^/_%-]*)([/_%-]?)") do
        if piece .. sep ~= "" then
          out:insert(pandoc.Str(piece .. sep))
          if sep ~= "" then out:insert(pandoc.RawInline("latex", "\\allowbreak{}")) end
        end
      end
      return out
    end,
  })
end

function Table(tbl)
  local rows = {}
  for _, r in ipairs(tbl.head.rows) do rows[#rows + 1] = r end
  for _, b in ipairs(tbl.bodies) do
    for _, r in ipairs(b.body) do rows[#rows + 1] = r end
  end

  local n = #tbl.colspecs
  local width, natural = {}, 0
  for c = 1, n do width[c] = 1 end
  for _, r in ipairs(rows) do
    if #r.cells ~= n then return nil end  -- leave merged cells alone
    for c, cell in ipairs(r.cells) do
      if cell.col_span ~= 1 or cell.row_span ~= 1 then return nil end
      width[c] = math.max(width[c], text_len(cell))
    end
  end
  for c = 1, n do natural = natural + width[c] + PAD end
  if natural <= NORMAL then return nil end

  -- Pack columns into blocks; column 1 is the index and starts every block
  local groups, current, used = {}, { 1 }, 0
  local full = {}
  for c = 1, n do
    full[c] = width[c] + 2
    width[c] = math.min(width[c] + 1, CAP)
  end
  used = width[1] + PAD
  for c = 2, n do
    if used + width[c] + PAD > SMALL and #current > 1 then
      groups[#groups + 1] = current
      current, used = { 1 }, width[1] + PAD
    end
    current[#current + 1] = c
    used = used + width[c] + PAD
  end
  groups[#groups + 1] = current

  -- Give any space left in a block to the columns that would otherwise wrap
  for _, cols in ipairs(groups) do
    local spare = SMALL
    for _, c in ipairs(cols) do spare = spare - width[c] - PAD end
    for _, c in ipairs(cols) do
      if c ~= 1 and spare > 0 then
        local extra = math.min(spare, math.max(0, full[c] - width[c]))
        width[c], spare = width[c] + extra, spare - extra
      end
    end
  end

  local function pick(r, cols)
    local cells = {}
    for i, c in ipairs(cols) do
      cells[i] = pandoc.Cell(breakable(r.cells[c].contents), r.cells[c].alignment)
    end
    return pandoc.Row(cells)
  end

  local out = pandoc.Blocks({
    pandoc.RawBlock("latex", "\\begingroup\\footnotesize\\setlength{\\tabcolsep}{4pt}\\setlength{\\LTleft}{0pt}"),
  })
  for g, cols in ipairs(groups) do
    local specs, head, body = {}, {}, {}
    for i, c in ipairs(cols) do
      specs[i] = { pandoc.AlignLeft, width[c] / (SMALL - PAD * #cols) }
    end
    for i, r in ipairs(tbl.head.rows) do head[i] = pick(r, cols) end
    for _, b in ipairs(tbl.bodies) do
      for _, r in ipairs(b.body) do body[#body + 1] = pick(r, cols) end
    end
    out:insert(pandoc.Table(
      g == 1 and tbl.caption or { long = {} }, specs, pandoc.TableHead(head),
      { { attr = pandoc.Attr(), body = body, head = {}, row_head_columns = 0 } },
      pandoc.TableFoot({})
    ))
  end
  out:insert(pandoc.RawBlock("latex", "\\endgroup"))
  return out, false
end
