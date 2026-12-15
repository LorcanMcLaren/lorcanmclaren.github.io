-- PDF only: tidy up content that needs a web browser.
-- Interactive views become a single note linking to the chapter online.
-- Progress bars from Hugging Face training runs are dropped.
-- Links between chapter files point to the matching pages online.

if not FORMAT:match("latex") then return {} end

local SITE = "https://lorcanmclaren.com/llms-for-social-scientists/"
local page = ""  -- web page of the current chapter, set at each chapter heading

local function is_placeholder(text)
  return text:match("^%s*<IPython%.core%.display%.%a+ object>%s*$")
    or text:match("^%s*Unable to display output for mime type%(s%): [^\n]*%s*$")
end

local function note()
  return pandoc.Para({
    pandoc.Emph(pandoc.Inlines("This output is interactive. View it in the ")),
    pandoc.Link({ pandoc.Emph(pandoc.Inlines("online version of this chapter")) }, SITE .. page),
    pandoc.Str("."),
  })
end

local function clean_cell(div)
  if not div.classes:includes("cell") then return nil end

  local training, found = false, false
  div:walk({
    CodeBlock = function(cb)
      if cb.classes:includes("cell-code") and cb.text:match("[Tt]rainer[%.%(]") then training = true end
    end,
  })
  local cleaned = div:walk({
    CodeBlock = function(cb)
      if cb.classes:includes("cell-code") or not is_placeholder(cb.text) then return nil end
      if training or found then return {} end
      found = true
      return note()
    end,
  })
  return cleaned, false
end

return {
  {
    traverse = "topdown",
    Header = function(h)
      if h.level ~= 1 then return nil end
      local n = tonumber(h.identifier:match("^sec%-week(%d+)$"))
      -- There is no week-09 page, so ids sec-week9 onwards sit one page later
      if n and n >= 9 then n = n + 1 end
      page = n and string.format("weeks/week-%02d.html", n) or ""
    end,
    Div = clean_cell,
  },
  {
    Link = function(l)
      local file, anchor = l.target:match("^([%w%-_/%.]+)%.qmd(#?.*)$")
      if not file then return nil end
      l.target = SITE .. file:gsub("^%.%./", ""):gsub("^%./", "") .. ".html" .. anchor
      return l
    end,
  },
}
