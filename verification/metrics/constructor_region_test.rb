# frozen_string_literal: true

require "yaml"
require_relative "../lean/selector_replay"

target = Class.new do
  attr_reader :value
  def initialize = @value = :old
end
child = Class.new(target)
raise unless child.new.value == :old
hook = Module.new
hook.define_singleton_method(:included) do |_host|
  target.define_method(:initialize) { @value = :new }
end
Class.new.include(hook)
raise unless child.new.value == :new

loader = Module.new
loader.define_singleton_method(:load_record) { child.allocate }
raise unless loader.public_send(:load_record).value.nil?

# Isolate the registry change even when replayed from another test process.
require "open3"
probe = <<~'RUBY'
  events = []
  Psych.add_domain_type("example.test,2026", "note") { |*| events << 1; "ok" }
  YAML.safe_load("--- !<tag:example.test,2026:note> x", permitted_classes: [])
  raise unless events == [1]
RUBY
_, err, status = Open3.capture3(RbConfig.ruby, "-ryaml", "-e", probe)
raise err unless status.success?

SelectorReplay.verify([<<~LEAN])
  import ConstructorRegion
  open Sigfactory.ConstructorRegion
  def cert : Evidence := ⟨7, ["new"], [⟨"new", false, ["init"]⟩, ⟨"init", false, []⟩],
                          ["new", "init"], []⟩
  #guard acceptsArgs cert 7 [⟨"outside", true, []⟩]
  #guard !acceptsArgs cert 8 []
  #guard !acceptsArgs cert 7 [⟨"init", true, []⟩]
  #guard !acceptsArgs {cert with roots := []} 7 []
  #guard !acceptsArgs {cert with roots := ["unknown"]} 7 []
  #guard !acceptsArgs {cert with rows := cert.rows ++ [⟨"init", false, ["hook"]⟩]} 7 []
  #guard !acceptsArgs {cert with loaders := [.unknown]} 7 []
  #guard acceptsArgs {cert with loaders := [.plain]} 7 []
  #guard !acceptsBuild {cert with loaders := [.plain]} 7 []
  #guard acceptsBuild cert 7 []
LEAN
puts "Three Ruby counterexamples and ten Lean controls passed"
