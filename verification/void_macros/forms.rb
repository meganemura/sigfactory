# A class method of a concern that a class body calls, and where its value may be read: the type sigfactory writes. One shop for all, since every name is one form's.
require "json"; require "tmpdir"; require "fileutils"; require "open3"
checkout, app = ENV.fetch("CHECKOUT"), ENV.fetch("APP")
c = ->(n, d) { "module #{n}\n  extend ActiveSupport::Concern\n  class_methods do\n    #{d}\n  end\nend\n" }
b = "ActionController::Base"
F = { # name => [method, concern's def, the class or more, dropped?]
  "right" => ["za_open", "def za_open(**o) = skip_forgery_protection(**o)", "class Za < #{b}\n  include Zca\n  za_open only: :show\nend"],
  "never called" => ["zb_open", "def zb_open = JSON.parse(\"1\")", "class Zb < #{b}\n  include Zcb\nend"],
  "the value of the class" => ["zc_open", "def zc_open = JSON.parse(\"[1]\")", "ZCV = class Zc < #{b}\n  include Zcc\n  zc_open\nend\nZCV.size"],
  "a class made by a block" => ["zd_open", "def zd_open = JSON.parse(\"[1]\")", "Zd = Class.new(#{b}) do\n  include Zcd\n  zd_open\nend"],
  "class_eval gives it" => ["ze_open", "def ze_open = JSON.parse(\"[1]\")", "class Ze < #{b}\n  include Zce\nend\nZE = Ze.class_eval { ze_open }.size"],
  "a super reads it" => ["zf_open", "def zf_open = JSON.parse(\"[1]\")", "class Zf < #{b}\n  include Zcf\n  def self.zf_open = super.size\n  zf_open\nend"],
  "tested" => ["zg_open", "def zg_open = JSON.parse(\"[1]\")", "class Zg < #{b}\n  include Zcg\n  zg_open or raise(\"a\")\nend"],
  "tested by a modifier" => ["zh_open", "def zh_open = JSON.parse(\"null\")", "class Zh < #{b}\n  include Zch\n  private if zh_open\nend"],
  "private takes it" => ["zi_open", "def zi_open = JSON.parse(%(\"index\"))", "class Zi < #{b}\n  include Zci\n  def index = 1\n  private zi_open\nend"],
  "a hook of the library" => ["controller_path", "def controller_path = JSON.parse(%(\"zpath\"))", "class Zj < #{b}\n  include Zcj\n  controller_path\nend"],
  "the name of the model" => ["model_name", "def model_name = JSON.parse(%([1])).then { ActiveModel::Name.new(self, nil, \"Zq\").tap { |n| n } }.itself.public_send(%w[its elf].join)", "class Zk < ApplicationRecord\n  self.table_name = \"customers\"\n  include Zck\n  model_name\nend"],
  "the prefix of a table" => ["table_name_prefix", "def table_name_prefix = JSON.parse(%(\"cust\"))", "class Zl < ApplicationRecord\n  include Zcl\n  table_name_prefix\nend"],
  "a class finder" => ["sti_name", "def sti_name = JSON.parse(%(\"Zq\"))", "class Zm < ApplicationRecord\n  self.table_name = \"customers\"\n  include Zcm\n  sti_name\nend"],
  "render reads it" => ["_layout_conditions", "def _layout_conditions = JSON.parse(%({\"only\": [\"a\"]})).symbolize_keys", "class Zn < #{b}\n  include Zcn\n  _layout_conditions\nend"],
  "to_s" => ["to_s", "def to_s = JSON.parse(%(\"zq\"))", "class Zo < #{b}\n  include Zco\n  to_s\nend"],
  "an inherited hook" => ["zp_open", "def zp_open = JSON.parse(\"[1]\")", "class Zp < #{b}\n  include Zcp\n  zp_open\n  def self.inherited(kid) = super.tap { @kept = kid.zp_open }\nend"],
  "a string's part" => ["zq_open", "def zq_open = JSON.parse(%(\"a\"))", "class Zq < #{b}\n  include Zcq\n  zq_open\n  NAME = \"\#{zq_open}\"\nend"],
  "sent by a name" => ["zr_open", "def zr_open = JSON.parse(\"[1]\")", "class Zr < #{b}\n  include Zcr\n  zr_open\n  X = send(:zr_open).size\nend"],
  "sent by a computed name" => ["zs_open", "def zs_open = JSON.parse(\"[1]\")", "class Zs < #{b}\n  include Zcs\n  zs_open\n  X = send(%w[zs open].join(\"_\")).size\nend"],
  "tap's block and then" => ["zt_open", "def zt_open = JSON.parse(\"[1]\")", "class Zt < #{b}\n  include Zct\n  zt_open\n  X = self.then { zt_open }.size\nend"],
  "with_options" => ["zu_open", "def zu_open(**) = JSON.parse(\"[1]\")", "class Zu < #{b}\n  include Zcu\n  X = with_options(only: :a) { |o| o.zu_open }\n  zu_open\nend"],
  "an array of a class" => ["zv_open", "def zv_open = JSON.parse(\"1\")", "class Zv < #{b}\n  include Zcv\n  zv_open\n  X = [self].map(&:zv_open)\nend"],
  "sum by a symbol of the library" => ["zw_open", "def zw_open = JSON.parse(\"1\")", "class Zw < #{b}\n  include Zcw\n  zw_open\n  X = [self].sum(&:zw_open)\nend"],
  "Module.new extends" => ["zx_open", "def zx_open = JSON.parse(\"[1]\")", "class Zx < #{b}\n  extend Zcx::ClassMethods\n  zx_open\nend"],
  "included do" => ["zy_open", "def zy_open = JSON.parse(\"[1]\")", "module Zym\n  extend ActiveSupport::Concern\n  included do\n    include Zcy\n    zy_open\n  end\nend\nclass Zy < #{b}\n  include Zym\nend"],
  "as_json" => ["as_json", "def as_json(*) = JSON.parse(%(\"a\"))", "class Zz < #{b}\n  include Zcz\n  as_json\nend"]
}
Dir.mktmpdir do |dir|
  FileUtils.cp_r("#{app}/.", dir)
  File.write("#{dir}/config/sigfactory.rb", "\nSigfactory.infer_types = true\n", mode: "a")
  F.each_with_index do |(_, (_, d, t)), i|
    l = ("a".."z").to_a[i]
    File.write("#{dir}/app/models/zc#{l}.rb", c.("Zc#{l}", d)); File.write("#{dir}/app/models/z#{l}.rb", t + "\n") unless l == "y"
    if l == "y" then t.split("class Zy").then { |m, k| File.write("#{dir}/app/models/zym.rb", m); File.write("#{dir}/app/models/zy.rb", "class Zy#{k}\n") } end
  end
  out, = Open3.capture2e("ruby", "-W0", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", "rbs", chdir: dir)
  rows = JSON.parse(File.read("#{dir}/.sigfactory/results.json"))["methods"] rescue abort(out[0, 700])
  F.each_with_index { |(name, (m, *)), i| r = rows.find { _1["owner"].start_with?("::Zc#{("a".."z").to_a[i]}") && _1["name"] == m }; puts "%-30s %-20s %s" % [name, m, r ? (r["type"] || "untyped (#{r["reason"].to_s[0, 90]})") : "no row"] }
end
