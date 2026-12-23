# frozen_string_literal: true

# Every method that sigfactory types on a model, answered by something else:
# a concern the model includes, one it prepends, the class above it, and the
# same for the class's own side. After each, a name whose first answer in
# the booted app is that other method and which still has Rails' type is
# wrong. Reads the names from the signatures, so no list here can be short.
#
#   SIGFACTORY=<checkout> ruby every_name.rb APP MODEL [WAY]    # APP: a copy of the shop
#   PART=0/8 takes every eighth name from the first: one replaced method can
#   take the types of others with it, and a part shows a name that stands alone.
require "fileutils"
require "json"
require "open3"
require "rbs"
require "tmpdir"

tool = File.expand_path(ENV.fetch("SIGFACTORY"))
app, model, only = ARGV
CHECK = { "BUNDLE_GEMFILE" => "#{tool}/Gemfile" }.freeze
define_method(:write) do |folder|
  out, status = Open3.capture2e(CHECK, "bundle", "exec", "ruby", "-W0", "-I#{tool}/lib", "#{tool}/exe/sigfactory", "rbs", chdir: folder)
  raise out.lines.first(6).join unless status.success?
end

# The typed methods of the model in its signature: [side, name] to type.
define_method(:typed) do |folder|
  found = {}
  owners = ["::#{model}", "::#{model}::_Record"]
  Dir["#{folder}/sig/sigfactory/#{model.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase}.rbs"].each do |path|
    _, _, decls = RBS::Parser.parse_signature(File.read(path))
    walk = lambda do |decl, outer|
      name = decl.name.to_s.start_with?("::") ? decl.name.to_s : "#{outer}::#{decl.name}"
      decl.members.each do |member|
        next walk.(member, name) if member.is_a?(RBS::AST::Declarations::Base) && member.respond_to?(:members)
        next unless member.is_a?(RBS::AST::Members::MethodDefinition) && owners.include?(name)

        text = member.overloads.map { _1.method_type.to_s }.join(" | ")
        bare = text.gsub(/\?\{.*?\} ?|\{.*?\} ?/, "").gsub(/untyped|[()\s?*>|,-]|\b[a-z_]+\b(?=[,)])/, "")
        found[[member.singleton? ? "self" : "instance", member.name.to_s]] = text unless bare.empty?
      end
    end
    decls.each { walk.(_1, "") if _1.respond_to?(:members) }
  end
  found
end

body = ->(names) { names.map { |name| "  define_method(#{name.to_sym.inspect}) { |*| :odd }\n" }.join }
WAYS = {
  "a concern, included" => ["instance", ->(names) { { "app/models/concerns/odd.rb" => "module Odd\n#{body.(names)}end\n" } }, "include Odd"],
  "a concern, prepended" => ["instance", ->(names) { { "app/models/concerns/odd.rb" => "module Odd\n#{body.(names)}end\n" } }, "prepend Odd"],
  "the class above" => ["instance", ->(names) { { "app/models/application_record.rb" => "class ApplicationRecord < ActiveRecord::Base\n  primary_abstract_class\n#{body.(names)}end\n" } }, nil],
  "extended" => ["self", ->(names) { { "app/models/concerns/odd.rb" => "module Odd\n#{body.(names)}end\n" } }, "extend Odd"],
  "prepended on the class's own side" => ["self", ->(names) { { "app/models/concerns/odd.rb" => "module Odd\n#{body.(names)}end\n" } }, "singleton_class.prepend Odd"],
  "the class above, its own side" => ["self", ->(names) { { "app/models/application_record.rb" => "class ApplicationRecord < ActiveRecord::Base\n  primary_abstract_class\n  class << self\n#{body.(names)}  end\nend\n" } }, nil]
}.freeze
ASK = <<~'RUBY'
  require "json"
  model = Object.const_get(ENV["MODEL"])
  names = JSON.parse(ENV["NAMES"])
  model.new rescue nil
  said = names.select do |side, name|
    method = side == "self" ? model.method(name) : model.instance_method(name)
    [Object.const_get(:ApplicationRecord), ApplicationRecord.singleton_class, (Odd if defined?(Odd))].compact.include?(method.owner)
  rescue NameError
    false
  end
  puts "SAID #{JSON.generate(said)}"
RUBY

base = typed_base = nil
Dir.mktmpdir do |folder|
  FileUtils.cp_r("#{File.expand_path(app)}/.", folder)
  write(folder)
  typed_base = typed(folder)
end
puts "#{typed_base.count { |(side, _), _| side == "instance" }} methods of a record and #{typed_base.count { |(side, _), _| side == "self" }} of the class have a type"
# What the boot itself runs would stop it.
SKIP = (ENV["SKIP"] || "").split(",")
WAYS.each do |way, (side, files, line)|
  next if only && !way.match?(only)

  part, parts = (ENV["PART"] || "0/1").split("/").map { Integer(_1) }
  names = (typed_base.keys.select { _1.first == side }.map(&:last) - SKIP).each_slice(parts).filter_map { _1[part] }
  Dir.mktmpdir do |folder|
    FileUtils.cp_r("#{File.expand_path(app)}/.", folder)
    files.(names).each { |path, text| FileUtils.mkdir_p(File.dirname("#{folder}/#{path}")); File.write("#{folder}/#{path}", text) }
    path = Dir["#{folder}/app/models/#{model.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase}.rb"].first
    File.write(path, File.read(path).sub(/^class .*\n/) { "#{_1}  #{line}\n" }) if line
    File.write("#{folder}/ask.rb", ASK)
    out, = Open3.capture2e({ "MODEL" => model, "NAMES" => JSON.generate(names.map { [side, _1] }), "BUNDLE_GEMFILE" => nil, "RUBYOPT" => nil }, "bin/rails", "runner", "ask.rb", chdir: folder)
    said = out[/^SAID (.*)/, 1] or next puts("#{way}: the app did not boot: #{out.lines.first(3).join}")
    File.delete("#{folder}/ask.rb")
    replaced = JSON.parse(said)
    begin
      write(folder)
    rescue RuntimeError => e
      next puts("#{way}: sigfactory stopped: #{e.message[0, 400]}")
    end
    left = typed(folder)
    wrong = replaced.select { left.key?(_1) }
    puts "#{way}: #{replaced.size} of #{names.size} answered by it, #{wrong.size} still typed"
    wrong.first(Integer(ENV["SHOW"] || 60)).each { puts "  #{_1.last}: #{left[_1][0, 110]}" }
  end
end
