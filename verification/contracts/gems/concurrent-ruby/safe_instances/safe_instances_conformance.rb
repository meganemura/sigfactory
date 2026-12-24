# frozen_string_literal: true

# Calls new on classes of its own that extend the locked
# SafeInitialization, and hands the contract whether each gave an object
# of exactly that class.

require_relative "../../../conformance"

Contracts::Conformance.run("safe_instances", on: :archives, dependencies_of: %w[concurrent-ruby]) do |check|
  require "concurrent/synchronization/object"
  parent = Class.new(Concurrent::Synchronization::Object) { safe_initialization! }
  child = Class.new(parent)
  other_end = Class.new(parent) do
    def initialize(*)
      super()
      "another end"
    end
  end
  classes = { "parent" => [parent], "child" => [child], "other_end" => [other_end, 1, 2] }
  check.saw(instances: classes.transform_values { |(owner, *arguments)| check.observing { owner.new(*arguments).instance_of?(owner) } })
end
