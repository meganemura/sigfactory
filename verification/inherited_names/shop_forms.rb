# The two kinds of second_names_of_modules_cases.rb in a booted app: a module opened under a second name, and one that const_missing gives.
body = "  def set\n    @zx = 1\n    nil\n  end\n  def got = @zx\n"
fill = "  def fill\n    @zx = \"s\"\n    nil\n  end\n"
use = ->(warm) { "class Qq\n  def zq0\n    #{warm}\n    q = Zq.new\n    q.set\n    q.fill\n    q.got\n  end\nend\n" }
mix = "module Zmix\n  def fill = nil\nend\n"
[
  ["right", { "app/services/zmix.rb" => mix, "app/services/zq.rb" => "class Zq\n  include Zmix\n#{body}end\n", "app/services/qq.rb" => use.("nil") }, "Qq"],
  ["a second name", { "app/services/zmix.rb" => mix, "app/services/zk.rb" => "Zk = Zmix\nmodule Zk\n#{fill}end\n", "app/services/zq.rb" => "class Zq\n  include Zmix\n#{body}end\n", "app/services/qq.rb" => use.("Zk") }, "Qq"],
  ["a second name in an initializer", { "app/services/zmix.rb" => mix, "config/initializers/zk.rb" => "Rails.application.config.to_prepare do\n  Zk = Zmix unless defined?(Zk)\n  module Zk\n#{fill}  end\nend\n".sub("module Zk\n#{fill}  end", "Zk.module_eval { #{fill.strip.tr("\n", ";")} }"), "app/services/zq.rb" => "class Zq\n  include Zmix\n#{body}end\n", "app/services/qq.rb" => use.("nil") }, "Qq"],
  ["a second name of a library's module", { "app/services/zk.rb" => "Zk = Singleton\nmodule Zk\n#{fill}end\n", "app/services/zq.rb" => "Zk\nclass Zq\n  include Singleton\n#{body}end\n", "app/services/qq.rb" => use.("nil").sub("Zq.new", "Zq.instance") }, "Qq"],
  ["const_missing", { "app/services/zother.rb" => "module Zother\n#{fill}end\n", "app/services/zs.rb" => "class Zs\n  def self.const_missing(n) = Zother\nend\n", "app/services/zq.rb" => "class Zq < Zs\n  include Zkeeps\n#{body}end\n", "app/services/qq.rb" => use.("nil") }, "Qq"]
]
