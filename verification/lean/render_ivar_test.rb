# frozen_string_literal: true

# Standalone process, synthetic controller only.
require "action_controller"
require "tmpdir"
require "fileutils"

Dir.mktmpdir do |dir|
  files = %w[CoreRuby RenderIvar]
  files.each { FileUtils.cp(File.expand_path("#{_1}.lean", __dir__), dir) }
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__),
                      "--check", File.join(dir, "RenderIvar.lean"))
end

require "action_view"
require "active_support/all"
require_relative "../../lib/sigfactory/reflect"

# Replay a proposed finite domain, not a claim that these are all classes.
keys = Sigfactory::Reflect::PlainTemplates.lookup_names.grep(/^@/)
raise if keys.empty?
classes = %w[LeafablesController PagesController PicturesController SectionsController]
names = classes.map { |name| "@#{name.remove("Controller").demodulize.singularize.underscore}" }
raise unless names == %w[@leafable @page @picture @section]
raise unless (names & keys).empty?

controller = ActionController::Base.new
raise unless controller.singleton_class.instance_method(:instance_variable_set) == Kernel.instance_method(:instance_variable_set)
snapshot = -> { keys.map { |key| controller.instance_variable_get(key) } }
initial = keys.map { |key| controller.instance_variable_set(key, Object.new) }
names.each do |name|
  controller.instance_variable_set(name, Object.new)
  raise unless snapshot.call == initial
end

# The write primitive is disjoint, the computation of its value is not.
controller.instance_variable_set(names.first, controller.instance_variable_set(keys.first, nil))
raise if snapshot.call == initial

# A changed inflection invalidates a previously disjoint domain.
pid = fork do
  ActiveSupport::Inflector.inflections(:en) { |rules| rules.singular(/pages/i, "prefixes") }
  raise unless keys.include?("@#{"Pages".singularize.underscore}")
end
raise unless Process.wait2(pid).last.success?
puts "checked #{names.length} candidates, #{keys.length} watched names, RHS and inflection controls"
