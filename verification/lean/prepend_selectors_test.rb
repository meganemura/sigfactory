# frozen_string_literal: true

require "active_support"
require "zeitwerk"
require "fileutils"
require "tmpdir"

# A registration also applies to prior loads and future distinct bases.
key = :verify_prepend_selectors
feature = Module.new { def b = :feature }
make = -> { Class.new { def a = :original } }
early = make.call
late = make.call
ActiveSupport.run_load_hooks(key, early)
ActiveSupport.on_load(key) { prepend feature }
ActiveSupport.run_load_hooks(key, late)
[early, late].each { |k| raise unless k.new.a == :original && k.new.b == :feature }

Dir.mktmpdir do |dir|
  File.write(File.join(dir, "sample.rb"), "class VerifyPrependFixture::Sample; def a = :original; end")
  scope = Module.new
  Object.const_set(:VerifyPrependFixture, scope)
  loader = Zeitwerk::Loader.new
  loader.push_dir(dir, namespace: scope)
  loader.on_load("VerifyPrependFixture::Sample") { |base| base.prepend(feature) }
  loader.setup
  raise unless scope::Sample.new.a == :original && scope::Sample.new.b == :feature
ensure
  loader&.unload if loader&.reloading_enabled?
  loader&.unregister
  Object.send(:remove_const, :VerifyPrependFixture)
end

# Hidden dependency and later reopening invalidate the direct list.
dep = Module.new { def a = :dep }
outer = Module.new { def b = :outer }
outer.include(dep)
klass = make.call
klass.prepend(outer)
raise unless klass.new.a == :dep
feature.define_method(:a) { :later }
raise unless early.new.a == :later && late.new.a == :later

Dir.mktmpdir do |dir|
  %w[PrependSelectors DefinitionEffects MixinFootprint DispatchEffects SelectorBound SendLookup PrimitiveSend NewBinding Positionals].each do |name|
    FileUtils.cp(File.join(__dir__, "#{name}.lean"), dir)
  end
  %w[Lookup PartialLookup].each do |name|
    FileUtils.cp(File.join(__dir__, "../experiments/method_ast/#{name}.lean"), dir)
  end
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__),
                      "--check", File.join(dir, "PrependSelectors.lean"))
end
puts "Active Support replay, Zeitwerk load, included dependency and reopening checked"
