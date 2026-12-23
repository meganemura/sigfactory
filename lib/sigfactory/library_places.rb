# frozen_string_literal: true
# rbs_inline: enabled

require "digest"
require "json"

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
  # methods, whose code is C, on calls that hand each method some sixty
  # values on each Ruby (verification/library_places/).
  class LibraryPlaces
    # What a method, as the checker names it ("::Hash#key?"), does with the
    # value at a place. asks holds the methods that every call which comes
    # back has called on it, and the class ("::User") that it raises
    # without. passes says which of nil and false it takes beside those.
    # any says that no way through the method asks the value for a method
    # that some object lacks, keeps it, gives it back, or hands it to code
    # that may do one of these.
    Place = Data.define(
      :method, #: String
      :place, #: Integer | String
      :asks, #: Array[String]
      :passes, #: Array[String]
      :any #: bool
    )

    # What Ruby's own methods ask, from calls of the methods themselves on
    # each Ruby that sigfactory supports: verification/library_places/ makes
    # the values and writes this file. No line of it is written by hand.
    RUBY = JSON.parse(File.read(File.join(__dir__ || ".", "ruby_places.json"))).fetch("places").map do |row|
      Place.new(method: row.fetch("method"), place: row.fetch("place"), asks: row.fetch("asks"), passes: row.fetch("passes"), any: row.fetch("any"))
    end.freeze #: Array[Place]

    # The methods those rows speak of, which the booted app is asked about,
    # and the digest that says which ones its answer is for.
    METHODS = RUBY.map(&:method).uniq.freeze #: Array[String]
    ASKED = Digest::SHA256.hexdigest(METHODS.join("\n")) #: String

    # The rows of Ruby's own methods that hold in an app: a value typed as a
    # String may be of a class of a gem that writes `+` again, so the row of
    # a method that something wrote again goes. Nothing is known where no
    # app was booted.
    # @rbs core: Facts::CorePlaces?
    #: (Facts::CorePlaces?) -> Array[Place]
    def self.standing(core) = core && core.asked == ASKED ? RUBY.reject { core.replaced.key?(_1.method) } : []

    # @rbs @places: Hash[[String, Integer | String], Place]

    # @rbs places: Array[Place]
    #: (?Array[Place]) -> void
    def initialize(places = RUBY)
      @places = places.to_h { [[_1.method, _1.place], _1] }
    end

    # @rbs method: String
    # @rbs place: Integer | String
    #: (String, Integer | String) -> Place?
    def at(method, place) = @places[[method, place]]
  end
end
