CASES = [
  ["nested for", "for _, (@x, _) in [[1, ['x', 2]]] do end"],
  ["rescue inside block", "1.times { begin; raise 'x'; rescue => @x; end }"],
  ["ensure in closure", "-> { begin; 1; ensure; @x = 'x'; end }.call"],
  ["condition in interpolation", '"#{(@x = "x") if true}"'],
  ["control", "1"]
].map do |name, statement|
  [name, "class Q\n  def initialize = (@x = 1)\n  def set\n    #{statement}\n  end\n  def read = @x\n  def forward = read\nend", "q=Q.new; q.set; q.forward", "Q#forward"]
end
