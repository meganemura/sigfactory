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
    # that may do one of these. asks then holds methods that every object
    # answers and that some way calls on it, as to_s. calls names the methods
    # that the way runs on an object of the app's own, such as a view: the
    # row says nothing where the app may answer one of them. shapes says which
    # calls it is about, by the number of arguments and whether a block comes
    # with them ("2&"); nil is any call.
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
      :calls, #: Array[String]
      :shapes #: Array[String]?
    )

    # What Ruby's own methods ask, from calls of the methods themselves on
    # each Ruby that sigfactory supports: verification/library_places/ makes
    # the values and writes this file. No line of it is written by hand.
    SEEN = JSON.parse(File.read(File.join(__dir__ || ".", "ruby_places.json"))) #: Hash[String, untyped]
    private_constant :SEEN

    # The Rubies those calls ran on, as "4.0". Another one may take a value
    # that these refuse, as `sleep(nil)` runs since 3.3, so it gets no row.
    RUBIES = SEEN.fetch("rubies").map { |version| version[/\A\d+\.\d+/] }.freeze #: Array[String]

    RUBY = SEEN.fetch("places").map do |row|
      Place.new(method: row.fetch("method"), place: row.fetch("place"), asks: row.fetch("asks"), passes: row.fetch("passes"), any: row.fetch("any"), calls: [], shapes: row.fetch("shapes"))
    end.freeze #: Array[Place]

    # The methods those rows speak of, which the booted app is asked about,
    # and the digest that says which ones its answer is for.
    METHODS = RUBY.map(&:method).uniq.freeze #: Array[String]
    ASKED = Digest::SHA256.hexdigest(METHODS.join("\n")) #: String

    # The rows of Ruby's own methods that hold in an app: a value typed as a
    # String may be of a class of a gem that writes `+` again, so the row of
    # a method that something wrote again goes. Nothing is known where no
    # app was booted, or on a Ruby that the rows were not seen on.
    # @rbs core: Facts::CorePlaces?
    # @rbs ruby: String -- Facts#ruby
    #: (Facts::CorePlaces?, String) -> Array[Place]
    def self.standing(core, ruby) = core && core.asked == ASKED && RUBIES.include?(ruby) ? RUBY.reject { core.replaced.key?(_1.method) } : []

    # The one method of Rails that every helper of a named route runs. The
    # app's routes name the helpers, so a contract can only speak of this
    # method, and its row holds for each argument of each of them.
    ROUTE = "::ActionDispatch::Routing::RouteSet::NamedRouteCollection::UrlHelper#call" #: String

    # @rbs @places: Hash[[String, Integer | String], Array[Place]]
    # @rbs @routes: Set[String]

    # @rbs places: Array[Place]
    # @rbs routes: Array[String] -- the helpers of named routes, as the checker names their methods
    #: (?Array[Place], ?routes: Array[String]) -> void
    def initialize(places = RUBY, routes: [])
      @places = places.group_by { [_1.method, _1.place] }
      @routes = routes.to_set
    end

    # The row that holds for a call, whatever shape of those given it has.
    # @rbs method: String
    # @rbs place: Integer | String
    # @rbs shapes: Array[String]? -- the shapes the call may have, nil where its text does not show them
    #: (String, Integer | String, Array[String]?) -> Place?
    def at(method, place, shapes)
      # The anchor is the one option that the row speaks of.
      method, place = ROUTE, place == "anchor" ? place : 0 if @routes.include?(method) && (place.is_a?(Integer) || place == "anchor")
      every = "#{method[/\A.*#/]}*"
      rows = @places[[method, place]] || @places[[every, place]] || (@places[[every, KEYS]] if place.is_a?(String))
      rows&.find { |row| row.shapes.nil? || (shapes && (shapes - row.shapes).empty?) }
    end

    KEYS = "**" #: String
    private_constant :KEYS
  end
end
