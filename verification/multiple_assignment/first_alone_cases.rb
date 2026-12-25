P = "  def zput(l) = l << \"s\"\n"
CASES = { "one name and a comma" => "zl, = [1], 2", "a list of a list" => "zl, = [[1], 2]", "one value" => "zl, = [[1]]", "rest without a name" => "zl, * = [1], 2", "in parentheses" => "(zl,), zb = [[1], 2], 3", "two names" => "zl, zb = [1], 2" }.flat_map do |name, way|
  [["#{name}: handed on", "class Q\n  def get\n    #{way}\n    zput(zl)\n    zl\n  end\n#{P}end\n", "Q.new.get", "Q#get"],
   ["#{name}: another name", "class Q\n  def get\n    #{way}\n    zk = zl\n    zk << \"s\"\n    zl\n  end\n#{P}end\n", "Q.new.get", "Q#get"]]
end.freeze
