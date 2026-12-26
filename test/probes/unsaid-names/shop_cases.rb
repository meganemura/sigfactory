# frozen_string_literal: true

# The same in a booted app, where a class below overrides what the class above
# calls, or a macro whose names the text does not say runs after the boot.
# [name, nil, run-time value, target]
G = "def get = hash"
W = {
 "app/models/pa.rb" => "class Pa\n  #{G}\nend\n", "app/models/pa_sub.rb" => "class PaSub < Pa\n  def hash = \"a\"\nend\n",
 "app/models/pb.rb" => "class Pb\n  #{G}\nend\n", "app/models/pb_sub.rb" => "class PbSub < Pb\n  attr_reader :hash\n  def initialize = @hash = \"a\"\nend\n",
 "app/models/pc.rb" => "class Pc\n  #{G}\nend\n", "app/models/pc_mod.rb" => "module PcMod\n  def hash = \"a\"\nend\n", "app/models/pc_sub.rb" => "class PcSub < Pc\n  include PcMod\nend\n",
 "app/models/pd.rb" => "module Pd\n  #{G}\nend\n", "app/models/pd_host.rb" => "class PdHost\n  include Pd\n  def hash = \"a\"\nend\n",
 "app/models/pe.rb" => "class Pe\n  def self.get = hash\nend\n", "app/models/pe_sub.rb" => "class PeSub < Pe\n  def self.hash = \"a\"\nend\n",
 "app/models/pf.rb" => "class Pf\n  def get = to_s\nend\n", "app/models/pf_sub.rb" => "class PfSub < Pf\n  def to_s = nil\nend\n",
 "app/models/pg.rb" => "class Pg\n  def self.set = attr_reader(*\"id hash\".split)\n  def initialize = @hash = \"a\"\n  #{G}\nend\n",
 "app/models/ph.rb" => "class Ph\n  #{G}\n  def self.sub = Class.new(Ph) { attr_reader(*\"id hash\".split) }\nend\n",
 "app/models/pi.rb" => "class Pi\n  #{G}\n  def self.sub = Class.new(Pi) { def hash = \"a\" }\nend\n",
 "app/models/pk.rb" => "class Pk\n  #{G}\nend\n",
 "app/models/pl.rb" => "class Pl\n  attr_reader(*\"id hash\".split)\n  def initialize = @hash = \"a\"\n  #{G}\nend\n",
 "app/models/pm.rb" => "class Pm < Class.new { def hash = \"a\" }\n  #{G}\nend\n",
}
SHOP = { "write" => W }.freeze
CASES = [
  ["below, shown", nil, '"a"', "Pa#get"], ["below, attr", nil, '"a"', "Pb#get"], ["below, module", nil, '"a"', "Pc#get"], ["module, host shown", nil, '"a"', "Pd#get"],
  ["class side below", nil, '"a"', "Pe.get"], ["to_s below", nil, 'nil', "Pf#get"], ["unseen, late", nil, '"a"', "Pg#get"], ["unseen, late sub", nil, 'nil', "Ph#get"],
  ["made late sub", nil, '"a"', "Pi#get"], ["control", nil, '1', "Pk#get"], ["boot attr list", nil, '"a"', "Pl#get"], ["boot superclass", nil, '"a"', "Pm#get"]
]
