# A class method of a concern that a class body calls, and where its value may be read: the type sigfactory writes. One shop for all, since every name is one form's.
require "json"; require "tmpdir"; require "fileutils"; require "open3"
checkout, app = ENV.fetch("CHECKOUT"), ENV.fetch("APP")
c = ->(n, d) { "module #{n}\n  extend ActiveSupport::Concern\n  class_methods do\n    #{d}\n  end\nend\n" }
b = "ActionController::Base"
j = "JSON.parse(\"[1]\")"
F = {}
%w[inspect to_yaml encode_with try in? duplicable? presence instance_values html_safe? to_json psych_to_yaml].each_with_index do |m, i|
  l = ("a".."z").to_a[i]
  F["#{m} in a body"] = [m, "def #{m}(*) = #{j}", "class Z#{l} < #{b}\n  include Zc#{l}\n  self.#{m =~ /=/ ? "class.equal?(1)" : m}\n  #{m =~ /=/ ? "self.===(1)" : m =~ /\?/ ? "self.#{m}(1)" : "itself.#{m}" }\nend"]
end
F["a class body in a method"] = ["zl_open", "def zl_open = #{j}", "class Zl < #{b}\n  include Zcl\n  X = [class << self; self; end]\n  zl_open\nend"]
F["class as the end of a def"] = ["zm_open", "def zm_open = #{j}", "class Zm < #{b}\n  include Zcm\n  def self.zq = (class << self; self; end)\n  zm_open\nend"]
F["a class in a condition"] = ["zn_open", "def zn_open = #{j}", "if (class Zn < #{b}\n  include Zcn\n  zn_open\nend) then ZTV = 1 end"]
F["a class at the end of an outer one"] = ["zo_open", "def zo_open = #{j}", "class Zo < #{b}\n  include Zco\n  if true\n    zo_open\n  end\nend"]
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
