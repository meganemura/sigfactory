# frozen_string_literal: true

# Runs record.rb with some guards of the rounds replaced by an assumption
# that ordinary Ruby code keeps, to see what the guards cost. ORDINARY
# names the assumptions, with a comma between two; ORDINARY=all takes
# each but the last four: `one` reads a call as its writer means it, and
# the three after it guess a type and do not only free one:
#
#   methods     No code replaces a method of the app at run time by a
#               computed name, a string of code, or a late mixin. A second
#               def that the text shows still counts.
#   variables   No code writes an instance variable of another object,
#               as instance_variable_set or a block run on another self does.
#   assigned    A method that reads an instance variable runs after the
#               variable was written, so the read gives no nil.
#   names       A symbol, a string, or a computed name that may name a
#               method of the app does not call it with an argument of
#               another type than the calls the text shows.
#   unknown     A call on a receiver of unknown type does not hand a method
#               of the app an argument of another type than the calls the
#               checker resolved.
#   public      No code outside the checked files calls a public method of
#               the app with an argument of another type.
#   overloads   An argument of unknown type picks the overload that the
#               checker chose, the first that takes it.
#   collections An array or a hash that several places fill holds the types
#               that the checker gave it.
#   gems        No gem of the bundle changes a method of Rails or Ruby that
#               a shipped contract types.
#   one         find with one argument of unknown type, as an id of the
#               request is, finds one record and no list.
#   named       A variable or a parameter named after a model holds a record
#               of it (evidence.rb says how often that is so).
#   used        A value on which the code calls names that one class of the
#               app alone answers holds an object of that class.
#   present     A value that named or used types is never nil.
#
# Boundary: it removes guards and proves nothing. No signature written
# under it is a result of sigfactory. Run it on a copy of an app. It leans
# on the names of the gem of the app's bundle, as record.rb does.
require "sigfactory"
require_relative "evidence"

module OrdinaryRuby
  ALL = %w[methods variables assigned names unknown public overloads collections gems one named used present].freeze
  TAKEN = (ENV["ORDINARY"].to_s.split(",").flat_map { _1 == "all" ? ALL - %w[one named used present] : [_1] }).freeze
  abort "ordinary.rb: no assumption is named #{(TAKEN - ALL).first}" unless (TAKEN - ALL).empty?

  SENDS = %w[send __send__ public_send method public_method instance_method try try! perform_action].freeze

  def self.take?(name) = TAKEN.include?(name)

  module Methods
    def replaceable_defs(texts, static: false) = super(texts, static: true).select { |_, why| why.end_with?("defines it again") }

    def may_define?(texts, name, definitions: Sigfactory::Redefined.definitions(texts))
      super(texts, name, definitions: definitions.reject { Sigfactory::Redefined.open?(_1) })
    end

    def late_mixins(_texts) = []
  end

  module Variables
    def set_writes(variables, _sets, _related = {}) = variables
    def mixed_writes(variables, _assignments, _mixins, _modules) = variables
  end

  module Assigned
    def variable(writes, in_module, _settled, later: []) = super(writes, in_module, true, later:)
  end

  module Calls
    def opening(method, by_name, calls, names, **options) = super(method, *OrdinaryRuby.shown(by_name, calls, names), **options)
    def public_opening(method, by_name, calls, names) = super(method, *OrdinaryRuby.shown(by_name, calls, names))
  end

  # The calls and names the text shows, without those the assumptions
  # take for ordinary.
  def self.shown(by_name, calls, names)
    if take?("names")
      names = []
      calls = calls.reject { SENDS.include?(_1.name) }
    end
    by_name = by_name.transform_values { |each| each.select { _1.kind == "typed" } } if take?("unknown")
    [by_name, calls, names]
  end

  module Overloads
    def exact(entry, type) = super(entry.except("chosen_by_untyped"), type)
  end

  module Collections
    def defs = Set.new
    def lines = Set.new
    def arguments(call) = call
  end

  # The checker types an unknown argument by the first overload that takes
  # it and marks the choice, unless one overload alone takes it.
  module One
    LISTS = /^\s+\| \((?:::Array\[::Integer\] ids|::Integer, ::Integer, \*::Integer)\) -> .*\n/

    def write_wanted(files) = super(files.transform_values { _1.gsub(LISTS, "") })
  end

  # The type a reader would give what the rounds left untyped. The tests of
  # the apps pass nil for a record that is not there, as a user who has not
  # signed in, so the type takes nil unless `present` is assumed.
  def self.guess(name, place)
    @evidence ||= OpportunityEvidence.new(Dir.pwd)
    given = (take?("named") && @evidence.named(name, place)) || (take?("used") && @evidence.used(place)) || nil
    given && !take?("present") ? "#{given} | nil" : given
  end

  module GuessedVariables
    def set_writes(variables, sets, related = {})
      super.map do |row|
        given = OrdinaryRuby.guess(row.name, [row.owner, row.name]) unless row.type
        given ? row.with(type: given, reason: nil) : row
      end
    end
  end

  module GuessedParameters
    def decide(...) = guessed(super)
    def decide_public(...) = guessed(super)

    def guessed(rows)
      rows.map do |row|
        given = OrdinaryRuby.guess(row.parameter, [row.owner, row.method, row.parameter]) unless row.type
        given ? row.with(type: given, reason: nil) : row
      end
    end
  end

  module Gems
    def broken(premise, answer)
      found = super
      found if found&.state == "withdrawn" || found&.state == "unanswered"
    end
  end
end

taken = OrdinaryRuby
Sigfactory::ClosedWorld.singleton_class.prepend taken::Methods if taken.take?("methods")
Sigfactory::Workspace.singleton_class.prepend taken::Variables if taken.take?("variables")
Sigfactory::Results.singleton_class.prepend taken::Assigned if taken.take?("assigned")
Sigfactory::Parameters.singleton_class.prepend taken::Calls
Sigfactory::ScarpProject.singleton_class.prepend taken::Overloads if taken.take?("overloads")
Sigfactory::CollectionFlow.prepend taken::Collections if taken.take?("collections")
Sigfactory::Workspace.prepend taken::One if taken.take?("one")
Sigfactory::Contracts.singleton_class.prepend taken::Gems if taken.take?("gems")
if taken.take?("named") || taken.take?("used")
  Sigfactory::Workspace.singleton_class.prepend taken::GuessedVariables
  Sigfactory::Parameters.singleton_class.prepend taken::GuessedParameters
end
ENV["SIGFACTORY_CLOSED_WORLD"] = "1" if taken.take?("public")
load File.join(__dir__, ENV["OPPORTUNITY_GRANT"] || ENV["OPPORTUNITY_TYPES"] ? "grant.rb" : "record.rb")
