# frozen_string_literal: true

# A hand-written signature can pass the block result through even when
# a library method of the same name would discard it.
CASES = %w[sort_by tap each_with_index].product([true, false], ["1, 2", "1, 's'", "*[1, 2]", "2", "[1, 2]", "'a'"]).map do |name, mixed, value|
  owner = mixed ? "module M" : "class Q"
  method = "def #{name} = yield"
  prefix = mixed ? "module M; #{method}; end; class Q; include M" : "class Q; #{method}"
  source = "#{prefix}; def get = #{name} { next #{value} unless false; 1 }; end"
  sig = "#{owner}\n  def #{name}: [A] () { () -> A } -> A\nend\n"
  ["#{owner} #{name} next #{value}", { "probe.rb" => source, "sig/q.rbs" => sig }, "Q.new.get"]
end
