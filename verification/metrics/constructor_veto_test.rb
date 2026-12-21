# frozen_string_literal: true

require_relative "constructor_veto"

{
  "class A; end" => :quiet,
  "class A" => :parse,
  "YAML.load_file(path)" => :loader_or_reflection,
  "target.send(name)" => :selector,
  "target.send(:read)" => :quiet,
  "target.prepend(M)" => :mixin,
  "target.send(name); YAML.load_file(path)" => :selector,
  "foo(YAML.load_file(path)); target.send(name)" => :loader_or_reflection
}.each do |text, expected|
  files = { "probe.rb" => text }
  probe = ConstructorVeto.new(files)
  original = Sigfactory::Assigned::Code.new(files)
  raise text unless probe.reason == expected
  raise text unless original.instance_variable_get(:@loud) == (expected != :quiet)
end
puts "Eight first-veto controls passed"

site = { "site" => "target.include(M)" }
raise unless ConstructorVeto.new(site).reason == :mixin
raise unless ConstructorVeto.new(site.merge("mod" => "module M; end")).reason == :quiet
hook = "module M; def self.included(base); end; end"
raise unless ConstructorVeto.new(site.merge("mod" => hook)).reason == :mixin
puts "Three cross-file mixin controls passed"
