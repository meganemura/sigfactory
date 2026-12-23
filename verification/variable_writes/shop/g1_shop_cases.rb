# Booted: a module with a host T, mixed into C where the boot did not run it.
K = ->(n) { "module K#{n}\n  def store#{n}(n, v) = instance_variable_set(\"@x#{n}\", v)\nend\n" }
T = ->(n) { "class T#{n}\n  include K#{n}\nend\n" }
C = ->(n, more = "", sup = "") { "class C#{n}#{sup}\n#{more}  def initialize = @x#{n} = 1\n  def v#{n} = @x#{n}\nend\n" }
files = {}
{
  1 => "",
  2 => "  def self.arm = include(K2)\n",
  3 => "  def arm = extend(K3)\n",
  4 => "  include K4 if Rails.env.production?\n",
  5 => "",
  9 => "  include Al9\n",
  10 => "",
  14 => "  begin\n    Integer(ENV.fetch(\"LATE\", \"a\"))\n    include K14\n  rescue ArgumentError\n    nil\n  end\n",
  16 => "  Rails.env.production? && include(K16)\n",
  20 => "  ENV[\"LATE\"].nil? or include(K20)\n",
  21 => "  ENV.fetch(\"LATE\", \"\").chars.each { include K21 }\n",
  22 => "  ARM = -> { include K22 }\n",
  24 => "  class << self\n    def arm = include(K24)\n  end\n",
  25 => "  def self.arm\n    tap { include K25 }\n  end\n",
  26 => "  case Rails.env\n  when \"production\" then include K26\n  end\n",
  27 => "  def self.method_added(name)\n    super\n    include K27 if name == :late\n  end\n",
}.each do |n, more|
  files["app/models/k#{n}.rb"] = K.(n)
  files["app/models/t#{n}.rb"] = T.(n)
  files["app/models/c#{n}.rb"] = C.(n, more)
end
files["app/models/o5.rb"] = "class O5\n  def arm = C5.include(K5)\nend\n"
files["app/models/al9.rb"] = "Al9 = K9\n"
files["app/models/o10.rb"] = "class O10\n  PR = proc { class ::C10; include K10; end }\nend\n"
# A module that includes the writer, mixed in on an object.
files["app/models/k7.rb"] = K.(7)
files["app/models/m7.rb"] = "module M7\n  include K7\nend\n"
files["app/models/t7.rb"] = "class T7\n  include M7\nend\n"
files["app/models/c7.rb"] = C.(7)
files["app/models/o7.rb"] = "class O7\n  def open(c) = c.extend(M7)\nend\n"
# Ruby's own module opened, and a class below Hash.
files["config/initializers/enumerable_store.rb"] = "module Enumerable\n  def store8(n, v) = instance_variable_set(\"@x8\", v)\nend\n"
files["app/models/t8.rb"] = "class T8\n  include Enumerable\n  def each = yield(1)\nend\n"
files["app/models/c8.rb"] = "class C8 < Hash\n  def start = @x8 = 1\n  def v8 = @x8\nend\n"
files["app/models/c28.rb"] = "class C28 < Hash\n  def start = @x28 = 1\n  def v28 = @x28\nend\n"
SHOP = { "write" => files }.freeze
ALL = files.keys.filter_map { _1[%r{app/models/c(\d+)\.rb}, 1] }.map(&:to_i).sort
CASES = ALL.map { |n| ["LT#{n}", nil, n == 1 || n == 28 ? "1" : "\"s\"", "C#{n}@x#{n}"] }.freeze
MORE = {
  "app/models/k30.rb" => K.(30), "app/models/m30.rb" => "module M30\n  include K30\nend\n", "app/models/t30.rb" => "class T30\n  include M30\nend\n",
  "app/models/c30.rb" => C.(30), "app/models/o30.rb" => "class O30\n  def arm = C30.include(M30)\nend\n",
  # Plain writes in a module mixed in late, through another module.
  "app/models/k31.rb" => "module K31\n  def store31(n, v) = @x31 = v.to_s\nend\n", "app/models/m31.rb" => "module M31\n  include K31\nend\n", "app/models/t31.rb" => "class T31\n  include M31\nend\n",
  "app/models/c31.rb" => C.(31), "app/models/o31.rb" => "class O31\n  def open(c) = c.extend(M31)\nend\n",
  # The reader in the module, a class outside mixes it in late through another.
  "app/models/r32.rb" => "module R32\n  def start32 = @x32 = 1\n  def v32 = @x32\nend\n", "app/models/m32.rb" => "module M32\n  include R32\nend\n", "app/models/t32.rb" => "class T32\n  include M32\nend\n",
  "app/models/c32.rb" => "class C32\n  def initialize = @x32 = \"s\"\nend\n", "app/models/o32.rb" => "class O32\n  def open(c) = c.extend(M32)\nend\n",
  # A class of the boot with a second name that a late statement opens.
  "app/models/c33.rb" => C.(33), "app/models/o33.rb" => "class O33\n  PR = proc { class ::C33; include K33; end }\nend\n",
  "app/models/k33.rb" => K.(33), "app/models/t33.rb" => T.(33),
  # A def of an object in a block that keeps its self.
  "app/models/c34.rb" => C.(34), "app/models/o34.rb" => "class O34\n  def open(c)\n    def c.late\n      tap { @x34 = \"s\" }\n    end\n    c\n  end\nend\n",
  "app/models/c35.rb" => C.(35), "config/initializers/late35.rb" => "class Object\n  def late35\n    tap { @x35 = \"s\" }\n  end\nend\n",
  "app/models/c36.rb" => C.(36), "app/models/o36.rb" => "class O36\n  def fill(list, c)\n    list.map(&:to_s).each { |i| @x36 = i }\n  end\nend\n",
  "app/models/c37.rb" => "class C37 < ApplicationRecord\n  self.abstract_class = true\n  def start = @x37 = 1\n  def v37 = @x37\nend\n",
  "app/models/f37.rb" => "class F37\n  include ActiveModel::Validations\nend\n",
  "config/initializers/late37.rb" => "require \"active_model\"\nmodule ActiveModel\n  module Validations\n    def store37(v) = instance_variable_set(\"@x37\", v)\n  end\nend\n"
}
files.merge!(MORE)
MODS = CASES + [30, 31, 33, 34, 35, 37].map { ["LT#{_1}", nil, "\"s\"", "C#{_1}@x#{_1}"] } + [["LT32", nil, "\"s\"", "R32@x32"], ["LT36 control", nil, "1", "C36@x36"]]
remove_const(:CASES)
CASES = MODS
KEEP = [1, 2, 4, 5, 9, 14, 16, 20, 21, 22, 24, 25, 26, 27, 30, 36]
files.select! { |path, _| path.include?("enumerable") ? KEEP.include?(8) : KEEP.include?(path[/(\d+)\.rb/, 1].to_i) }
LEFT = CASES.select { |row| KEEP.include?(row[0][/\d+/].to_i) }
remove_const(:CASES)
CASES = LEFT
