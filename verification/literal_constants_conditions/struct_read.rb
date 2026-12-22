KEPT = 90
class Sub < Struct.new(:a)
  def k = KEPT
end
before = Sub.new(1).k
Struct.new(*["kept".upcase, :a])
after = Sub.new(1).k
puts "before #{before.inspect}, after #{after.inspect} (#{after.class})"
module Outer
  LIMIT = 90
  class Row < Struct.new(:a)
    def k = LIMIT
  end
end
Struct.new("limit".upcase, :a)
puts "lexical owner first: #{Outer::Row.new(1).k.inspect}"
class Top
  SIZE = 90
end
class Leaf < Struct.new(:a)
  def k = Top::SIZE
end
Struct.new("size".upcase, :a)
puts "by path: #{Leaf.new(1).k.inspect}"
