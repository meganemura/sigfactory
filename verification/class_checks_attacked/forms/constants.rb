# frozen_string_literal: true

SHOW = %w[gate_c gate_d gated names]
ks = (1..19).map { "K#{_1}" }
WRITE = ks.to_h { |k| ["app/models/#{k.downcase}.rb", "class #{k}\nend\n"] }.merge(
"app/models/gate_c.rb" => "class GateC\n" + [1,2,3,4,5,6,7,11,13,15,16,17].map { |n| "  def take#{n}(row)\n    raise TypeError unless K#{n} === row\n    1\n  end\n" }.join + "end\n",
"app/models/gate_c/k11.rb" => "class GateC::K11\nend\n",
"app/models/base_gate.rb" => "class BaseGate\n  class K9\n  end\nend\n",
"app/models/gate_d.rb" => "class GateD < BaseGate\n  def take9(row)\n    raise TypeError unless K9 === row\n    1\n  end\nend\n",
"app/models/names.rb" => "module Names\n  class K7\n  end\n  class K12\n  end\nend\n",
"app/models/names/inner.rb" => "class Names::Inner\n  def take12(row)\n    raise TypeError unless K12 === row\n    1\n  end\nend\n",
"app/models/gated.rb" => "module Gated\n  def take10(row)\n    raise TypeError unless K10 === row\n    1\n  end\nend\n",
"app/models/host.rb" => "class Host\n  include Gated\n  class K10\n  end\nend\n",
"lib/late_c.rb" => <<~R)
class GateC
  K1 = Struct.new(:x)
  K2 = Class.new
  K3 = /x/
  K4 = ->(x) { true }
  K5 = "a"
  K13, OTHER = Integer, 1
  K15 = Data.define(:x)
  K16 = (1..3)
  K17 = Class.new(StandardError) { def y = 1 }
end
GateC.const_set(:K6, Integer)
GateC.include(Names)
R
RUNNER = <<'R'
GateC
require "./lib/late_c"
g = GateC.new
{1=>GateC::K1.new(1),2=>GateC::K2.new,3=>"x",4=>1,5=>"a",6=>1,7=>Names::K7.new,11=>GateC::K11.new,13=>1,15=>GateC::K15.new(1),16=>2,17=>GateC::K17.new}.each { |n,v| begin; g.public_send("take#{n}", v); puts "TAKES GateC#take#{n} #{v.class}"; rescue Exception => e; puts "raises #{n} #{e.class}"; end }
t = ->(k, m, o, v) { begin; o.public_send(m, v); puts "TAKES #{k}##{m} #{v.class}"; rescue Exception => e; puts "raises #{k} #{m} #{v.class}"; end }
t.("GateD", :take9, GateD.new, BaseGate::K9.new); t.("GateD", :take9, GateD.new, K9.new)
t.("Names::Inner", :take12, Names::Inner.new, Names::K12.new); t.("Names::Inner", :take12, Names::Inner.new, K12.new)
t.("Host", :take10, Host.new, Host::K10.new); t.("Gated", :take10, Host.new, K10.new)
R
