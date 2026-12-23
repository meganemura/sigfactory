# The body gives the value back to a caller of the app that asks for a method. Control: an ordinary parameter.
FORMS = [
  ["ordinary: given back", "class Q\n  def go(x)\n    x.to_s\n    x\n  end\n  def top(y) = go(y).name\nend\n", "Q#go", "x", "Q.new.go(value)"],
  ["ordinary: given back, top", "class Q\n  def go(x)\n    x.to_s\n    x\n  end\n  def top(y) = go(y).name\nend\n", "Q#top", "y", "Q.new.top(value)"],
  ["rest: each gives it back, top", "class Q\n  def go(*xs) = xs.each { |x| x.to_s }\n  def top(y) = go(y).each { |z| z.name }\nend\n", "Q#top", "y", "Q.new.top(value)"],
  ["rest: map itself, top", "class Q\n  def go(*xs) = xs.map(&:itself)\n  def top(y) = go(y).each { |z| z.name }\nend\n", "Q#top", "y", "Q.new.top(value)"],
  ["rest: map tap, top", "class Q\n  def go(*xs) = xs.map { |x| x.tap { 1 } }\n  def top(y) = go(y).each { |z| z.name }\nend\n", "Q#top", "y", "Q.new.top(value)"],
  ["rest: map dup, top", "class Q\n  def go(*xs) = xs.map(&:dup)\n  def top(y) = go(y).each { |z| z.name }\nend\n", "Q#top", "y", "Q.new.top(value)"],
  ["rest: flat_map itself, top", "class Q\n  def go(*xs) = xs.flat_map(&:itself)\n  def top(y) = go(y).each { |z| z.name }\nend\n", "Q#top", "y", "Q.new.top(value)"],
  ["rest: each then used, top", "class Q\n  def go(*xs)\n    if xs.empty?\n      []\n    else\n      xs.each { |x| x.hash }\n    end\n  end\n  def top(y) = go(y).first.name\nend\n", "Q#top", "y", "Q.new.top(value)"],
  ["rest: a chain of rests, top", "class Q\n  def go(*xs) = inner(*xs)\n  def inner(*xs) = xs.each { |x| x.hash }\n  def top(y) = go(y).first.name\nend\n", "Q#top", "y", "Q.new.top(value)"],
  ["rest: top is a rest", "class Q\n  def go(*xs) = xs.each { |x| x.to_s }\n  def top(*ys) = go(*ys).each { |z| z.name }\nend\n", "Q#top", "ys", "Q.new.top(value)"],
  ["rest: top is a rest, sum", "class Q\n  def go(*xs) = xs.each { |x| x.to_s }\n  def top(*ys) = go(*ys).sum { |z| z.name.size }\nend\n", "Q#top", "ys", "Q.new.top(value)"],
  ["rest: dropped by top", "class Q\n  def go(*xs) = xs.each { |x| x.to_s }\n  def top(*ys)\n    go(*ys)\n    1\n  end\nend\n", "Q#top", "ys", "Q.new.top(value)"],
  ["ordinary: top is itself", "class Q\n  def go(x) = x.itself\n  def top(y) = go(y).name\nend\n", "Q#top", "y", "Q.new.top(value)"],
  ["ordinary: map itself in an array", "class Q\n  def go(x) = [x].map(&:itself)\n  def top(y) = go(y).first.name\nend\n", "Q#top", "y", "Q.new.top(value)"],
]
