# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # What the methods of Ruby and of libraries do with a value that they are
  # handed. A parameter that a body only hands to one of them needs what
  # that method needs, and where the method asks nothing, neither does the
  # body. It is pure: the rows in, the row of a method's place out. It knows
  # no checker, no file, and no Prism.
  #
  # A row is a claim about the library's own code, so each stands on
  # something that was checked: one for a gem on a shipped contract with
  # the bodies it was read from (Contracts.places), one for Ruby's own
  # methods, whose code is C, on a test that hands the method an object with
  # nothing but an object's own methods, on each Ruby that CI runs.
  class LibraryPlaces
    # What a method, as the checker names it ("::Hash#key?"), does with the
    # value at a place. asks holds the methods that every call which comes
    # back has called on it, and the class ("::User") that it raises
    # without. passes says which of nil and false it takes beside those.
    # any says that no way through the method asks the value for a method
    # that some object lacks, keeps it, gives it back, or hands it to code
    # that may do one of these. asks then holds methods that every object
    # answers and that some way calls on it, as to_s. calls names the methods
    # that the way runs on an object of the app's own, such as a view: the
    # row says nothing where the app may answer one of them.
    #
    # A method that ends in #* is every method of the class that no row names
    # and that the caller found the class to answer (Interfaces.elements), and
    # the place ** is each value of its keyword rest, one at a key with no row
    # of its own among them.
    Place = Data.define(
      :method, #: String
      :place, #: Integer | String
      :asks, #: Array[String]
      :passes, #: Array[String]
      :any, #: bool
      :calls #: Array[String]
    )

    # A key is only hashed and compared with `eql?`, which every object
    # answers. `Hash#[]` is no such row: a default block takes the key.
    RUBY = %w[key? has_key? include? member?].map do |name|
      Place.new(method: "::Hash##{name}", place: 0, asks: [], passes: [], any: true, calls: [])
    end.freeze #: Array[Place]

    # @rbs @places: Hash[[String, Integer | String], Place]

    # @rbs places: Array[Place]
    #: (?Array[Place]) -> void
    def initialize(places = RUBY)
      @places = places.to_h { [[_1.method, _1.place], _1] }
    end

    # @rbs method: String
    # @rbs place: Integer | String
    #: (String, Integer | String) -> Place?
    def at(method, place)
      every = "#{method[/\A.*#/]}*"
      @places[[method, place]] || @places[[every, place]] || (@places[[every, KEYS]] if place.is_a?(String))
    end

    KEYS = "**" #: String
    private_constant :KEYS
  end
end
