# Run from a checkout providing Needs with bundle exec ruby -Ilib PATH.
# Exact call targets. Compare semantic controls before comparing precision.
require "sigfactory/needs"
def relay_source(depth, reverse, cycle)
  defs = (0...depth).map { |i| "def pass#{i}(x, n) = pass#{i+1}(x, n)" }
  tail = case cycle
         when :seeded then "n > 0 ? (x.title; pass0(x, n-1)) : x.title"
         when :base_only then "n > 0 ? pass0(x, n-1) : x.title"
         when :bypass then "n == 1 ? :ok : (n > 0 ? pass0(x, n-1) : x.title)"
         when :free then "n > 0 ? pass0(x, n-1) : :ok"
         else "x.title"
         end
  defs << "def pass#{depth}(x, n) = #{tail}"
  defs.reverse! if reverse
  "class Relay\n#{defs.join("\n")}\nend\n"
end

def probe(depth, reverse, cycle)
  source = relay_source(depth, reverse, cycle)
  scope = Module.new
  scope.module_eval(source)
  instance = scope.const_get(:Relay).new
  counted = Object.new
  visits = 0
  counted.define_singleton_method(:title) { visits += 1; :ok }
  raise unless instance.pass0(counted, 2) == :ok
  expected = {straight: 1, seeded: 3, base_only: 1, bypass: 0, free: 0}.fetch(cycle)
  raise unless visits == expected
  if cycle == :bypass
    raise unless instance.pass0(counted, 0) == :ok && visits == 1
  end
  observed = begin
    raise unless instance.pass0(7, 2) == :ok
    false
  rescue NoMethodError => e
    raise unless e.receiver == 7 && e.name == :title
    true
  end
  raise unless observed == expected.positive?
  needs = Sigfactory::Needs.new({"relay.rb"=>source}, ->(_,c){ c.name.to_s.start_with?("pass") ? ["::Relay##{c.name}"] : [] })
  found = (0..depth).count { |i| needs.of("::Relay#pass#{i}",0).fetch(:value).key?("title") }
  raise if !observed && found.positive?
  found
end
return unless $PROGRAM_NAME == __FILE__

[:straight, :seeded, :base_only, :bypass, :free].each do |cycle|
  [1,9,10,11,20].each do |depth|
    results = [false,true].map { |reverse| probe(depth, reverse, cycle) }
    p [cycle, depth+1, results]
  end
end
