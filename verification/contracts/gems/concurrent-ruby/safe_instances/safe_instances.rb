# frozen_string_literal: true

# The contract of `new` on a class of concurrent-ruby that extends
# SafeInitialization, as every thread pool does: it hands its arguments to
# Ruby's own `new`, waits until each thread sees the object, and gives the
# object. README.md beside this file says what it stands on.
#
# Boundary: the pipeline writes no signature from it. Only the gem does,
# where the booted app holds the reviewed body.

require_relative "../../../contract"

module Contracts
  class SafeInstances < Contract
    about "new on a class that extends Concurrent::Synchronization::SafeInitialization gives an instance of that class."

    NEW = "Concurrent::Synchronization::SafeInitialization#new"
    stands_on "concurrent-ruby", "lib/concurrent-ruby/concurrent/synchronization/safe_initialization.rb" => [
      "Concurrent::Synchronization::SafeInitialization#new: super(*args, &block)",
      "Concurrent::Synchronization::SafeInitialization#new: Concurrent::Synchronization.full_memory_barrier"
    ]
    at_run_time "the class that new is called on", free: "the type says instance, which is an object of whichever class the app calls new on"
    observed_by "safe_instances_conformance", on: :archives
    assumes "no class that extends Concurrent::Synchronization::SafeInitialization inherits a new, other than Ruby's own, that gives an object of another class"

    TYPE = "(*untyped args) ?{ (untyped) -> untyped } -> instance"
    gives NEW, TYPE, by: [NEW]

    # What the conformance must see of a class, a class below it, and one
    # whose initialize returns something else: whether new gave an object
    # of exactly that class.
    SEEN = { "parent" => true, "child" => true, "other_end" => true }.freeze

    def self.write(page)
      page.observed(instances: SEEN)
    end

    # Lean decides what the conformance saw against the model.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("instances")
      lean.decide "agrees", *%w[parent child other_end].map { (seen[_1] == true).to_s }, about: "Each class gave an instance of its own, whatever its initialize returned."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "module Launch\nend\n\nclass Buoy\n  extend Launch\nend\n\nclass Beacon < Buoy\n  def lit = 1\nend\n",
        rbs: "module Launch\n  def new: #{TYPE}\nend\nclass Buoy\n  extend Launch\nend\nclass Beacon < Buoy\n  def lit: () -> ::Integer\nend\n")
      probe.accepts "Beacon.new(1)", as: "::Beacon"
      probe.accepts "Beacon.new.lit", as: "::Integer"
      probe.refuses "Beacon.new", as: "::String"
    end
  end
end
