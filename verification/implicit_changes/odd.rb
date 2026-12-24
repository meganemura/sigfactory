TEXT=<<'R'
class Odd
  attr_reader :note
  def set = @note = "abc"
  def clear = @note = nil
  def to_s = clear.to_s
  def to_a = [clear]
  def to_hash = { a: clear }
  def go(*, **, &)
    return "" unless note
    [*]
    pass(*, **, &)
    a = (1..)
    b = (..2)
    c = (nil..nil)
    a, (b, *), *c = 1, [2, 3], 4
    a, b = *c
    case; when a then 1 end
    case a; when *[1, 2] then 1 end
    case({ k: 1 }); in { k: Integer => n, **nil } then n end
    case [1]; in [*, x, *] then x end
    x = 1
    { x:, "a#{x}": 1, **{} }
    "#{}" "#@note" "#$stdout"
    `echo #{x}`
    /#{x}/o
    :"a#{x}"
    for i, j in [[1, 2]] do i end
    for @k in [1] do @k end
    x in Integer
    [1] => [y]
    note.upcase
  end
  def pass(*, **) = nil
  def self.me(o)
    return unless o.note
    "#{o}"
    o.note.upcase
  end
end
return unless Odd.new.note
"#{self}"
R
