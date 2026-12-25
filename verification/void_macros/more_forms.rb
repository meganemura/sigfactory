# A class method of a concern that a class body calls, and where its value may be read: the type sigfactory writes. One shop for all, since every name is one form's.
require "json"; require "tmpdir"; require "fileutils"; require "open3"
checkout, app = ENV.fetch("CHECKOUT"), ENV.fetch("APP")
c = ->(n, d) { "module #{n}\n  extend ActiveSupport::Concern\n  class_methods do\n    #{d}\n  end\nend\n" }
b = "ActionController::Base"
j = "JSON.parse(\"[1]\")"
F = {
  "right" => ["za_open", "def za_open(**o) = skip_forgery_protection(**o)", "class Za < #{b}\n  include Zca\n  za_open only: :show\nend"],
  "a method of the class reads it" => ["zb_open", "def zb_open = #{j}", "class Zb < #{b}\n  include Zcb\n  zb_open\n  def self.zq = zb_open.size\nend"],
  "a method of the concern reads it" => ["zc_open", "def zc_open = #{j}\n    def zc_more = zc_open.size", "class Zc < #{b}\n  include Zcc\n  zc_open\nend"],
  "an action reads it" => ["zd_open", "def zd_open = #{j}", "class Zd < #{b}\n  include Zcd\n  zd_open\n  def index = self.class.zd_open.size\nend"],
  "a method of the class, by a computed name" => ["ze_open", "def ze_open = #{j}", "class Ze < #{b}\n  include Zce\n  ze_open\n  def self.zq(n) = send(\"ze_\#{n}\").size\nend"],
  "a module extended beside it" => ["zf_open", "def zf_open = #{j}", "module Zfm\n  def zfq = zf_open.size\nend\nclass Zf < #{b}\n  include Zcf\n  extend Zfm\n  zf_open\nend"],
  "a module extended, by a computed name" => ["zg_open", "def zg_open = #{j}", "module Zgm\n  def zgq(n) = send(\"zg_\#{n}\").size\nend\nclass Zg < #{b}\n  include Zcg\n  extend Zgm\n  zg_open\nend"],
  "the value of a class with its own method" => ["zh_open", "def zh_no = 1", "class Zh < #{b}\n  include Zch\n  def self.zh_open = #{j}\n  zh_open\nend\nZHV = class Zhh < Zh\n  zh_open\nend\nZHV.size"],
  "its own method, by a computed name" => ["zi_open", "def zi_no = 1", "class Zi < #{b}\n  include Zci\n  def self.zi_open = #{j}\n  zi_open\n  X = send(%w[zi open].join(\"_\")).size\nend"],
  "its own as_json" => ["as_json", "def zj_no = 1", "class Zj < #{b}\n  include Zcj\n  def self.as_json(*) = #{j}\n  as_json\nend"],
  "to_param" => ["to_param", "def to_param = #{j}", "class Zk < #{b}\n  include Zck\n  to_param\nend"],
  "to_query" => ["to_query", "def to_query(*) = #{j}", "class Zl < #{b}\n  include Zcl\n  to_query\nend"],
  "presence" => ["blank?", "def blank? = #{j}", "class Zm < #{b}\n  include Zcm\n  blank?\nend"],
  "encode_with" => ["init_with", "def init_with = #{j}", "class Zn < #{b}\n  include Zcn\n  init_with\nend"],
  "a method Ruby calls" => ["to_str", "def to_str = #{j}", "class Zo < #{b}\n  include Zco\n  to_str\nend"],
  "a hook of the controller" => ["action_methods", "def action_methods = Set.new(#{j}.map(&:to_s))", "class Zp < #{b}\n  include Zcp\n  action_methods\nend"],
  "a hook of the record" => ["attribute_names", "def attribute_names = #{j}.map(&:to_s)", "class Zq < ApplicationRecord\n  self.table_name = \"customers\"\n  include Zcq\n  attribute_names\nend"],
  "a value of a begin in the class" => ["zr_open", "def zr_open = #{j}", "class Zr < #{b}\n  include Zcr\n  X = begin\n    1\n    zr_open\n  end\nend"],
  "two concerns" => ["zs_open", "def zs_open = #{j}", "module Zsm\n  extend ActiveSupport::Concern\n  class_methods { def zsq = zs_open.size }\nend\nclass Zs < #{b}\n  include Zcs\n  include Zsm\n  zs_open\nend"],
  "included of the concern, a computed name" => ["zt_open", "def zt_open = #{j}", "module Ztm\n  extend ActiveSupport::Concern\n  included { X = send(%w[zt open].join(\"_\")).size }\nend\nclass Zt < #{b}\n  include Zct\n  include Ztm\n  zt_open\nend"],
}
Dir.mktmpdir do |dir|
  FileUtils.cp_r("#{app}/.", dir)
  File.write("#{dir}/config/sigfactory.rb", "\nSigfactory.infer_types = true\n", mode: "a")
  F.each_with_index do |(_, (_, d, t)), i|
    l = ("a".."z").to_a[i]
    File.write("#{dir}/app/models/zc#{l}.rb", c.("Zc#{l}", d)); File.write("#{dir}/app/models/z#{l}.rb", t + "\n")
  end
  out, = Open3.capture2e("ruby", "-W0", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", "rbs", chdir: dir)
  rows = JSON.parse(File.read("#{dir}/.sigfactory/results.json"))["methods"] rescue abort(out[0, 700])
  F.each_with_index { |(name, (m, *)), i| r = rows.find { _1["owner"].match?(/\A::Zc?#{("a".."z").to_a[i]}(::ClassMethods)?\z/) && _1["name"] == m }; puts "%-30s %-20s %s" % [name, m, r ? (r["type"] || "untyped (#{r["reason"].to_s[0, 90]})") : "no row"] }
end
