-- Puts the college in the news once the city has earned it.

function on_unlocked(it)
  if it.id == "college" then
    city.headline("{city} Named College Town; College To Follow")
  end
end
