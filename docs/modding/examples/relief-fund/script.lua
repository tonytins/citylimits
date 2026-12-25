-- A grant for a city that's short of money when a disaster strikes.

local short = 5000  -- A city with less than this gets one.
local grant = 2500
local wait = 12     -- Months before the next.

-- Saved with the city: how many months are left to wait.
memory = memory or { wait = 0 }

function on_month(now)
  if memory.wait > 0 then memory.wait = memory.wait - 1 end
end

function on_disaster(it)
  local funds = city.read("funds")
  if memory.wait > 0 or funds >= short then return end

  city.order("funds " .. funds + grant)
  memory.wait = wait
  print("Gave $" .. grant .. " after: " .. it.kind)
end
