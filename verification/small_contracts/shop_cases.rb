# frozen_string_literal: true

# One booted shop per form (ONLY names it): ways past the contracts of a record's state, a request's
# verbs, `presence`, and `in?`. In the form of bin/probe. A name that starts with "right" is a
# control, which should have a type.
GEMS = "# frozen_string_literal: true\n\nsource \"https://rubygems.org\"\n\ngem \"rails\", \"8.1.4.1\"\ngem \"sqlite3\", \"2.10.2\"\ngem \"factory_bot\", \"6.7.0\", require: false\n\ngroup :test do\n  gem \"rspec-core\", \"3.13.7\"\n  gem \"rspec-expectations\", \"3.13.6\"\n  gem \"rspec-mocks\", \"3.13.9\"\n  gem \"rspec-rails\", \"8.1.0\"\n  gem \"rspec-support\", \"3.13.8\"\nend\n"
PLAIN = { "Gemfile" => GEMS, "app/services/overrides/error_summary_override.rb" => "module ErrorSummary\nend\n" }.freeze
ASKS = "def fresh = new_record?\n  def gone = destroyed?\n  def was = previously_persisted?\n  def shut = readonly?\n  "
record = lambda do |target, value, own = "", files = {}|
  { target: "Order##{target}", value: value, write: files, insert: [["app/models/order.rb", "belongs_to :customer", "#{own}#{"\n  " unless own.empty?}#{ASKS}"]] }
end
NOTE = "class Note < ApplicationRecord\n  self.table_name = \"orders\"\n%s\n  def fresh = new_record?\n  def gone = destroyed?\n  def was = previously_persisted?\n  def shut = readonly?\nend\n"
note = lambda do |target, value, own = "", files = {}|
  { target: "Note##{target}", value: value, write: { "app/models/note.rb" => format(NOTE, own.lines.map { "  #{_1}" }.join.chomp), **files } }
end
kept = ->(target, value, files) { { target: target, value: value, write: { **PLAIN, **files } } }
desk = ->(line, more = "") { { "app/models/desk.rb" => "class Desk\n  def held = #{line}\n#{more}end\n" } }
asks = ->(value, line, files = {}) { { target: "AsksController#asked", value: value, write: { "app/controllers/asks_controller.rb" => "class AsksController < ActionController::Base\n  private\n    def asked\n      #{line}\n      request.get?\n    end\nend\n", **files } } }
REQUEST = "AsksController.new.tap { |one| one.set_request!(ActionDispatch::TestRequest.create) }.send(:asked)"

FORMS = {
  "right, a state" => note.("fresh", "Note.new.fresh"),
  "right, a verb" => asks.(REQUEST, "1"),
  "right, a presence" => kept.("Desk#held", "Desk.new.held", desk.("[1, 2].join(\",\").presence")),
  "right, a place in a list" => kept.("Desk#held", "Desk.new.held", desk.("[1, 2].join(\",\").in?(%w[a b])")),
  # A record's state.
  "asked before super in initialize" => note.("fresh", "Note.new.early.first", "attr_reader :early\n\ndef initialize(...)\n  early = fresh\n  super\n  @early = [early]\nend"),
  "an initialize without super" => note.("fresh", "Note.new.fresh", "def initialize(*)\n  @one = 1\nend"),
  "a subclass whose initialize has no super" => note.("fresh", "Low.new.fresh", "", "app/models/low.rb" => "class Low < Note\n  def initialize(*) = @one = 1\nend\n"),
  "a destroyed? of its own, then previously_persisted?" => note.("was", "Note.instantiate({ \"id\" => 1, \"customer_id\" => 3 }).was", "def destroyed? = 7"),
  "a destroyed? of a class below" => note.("was", "Low.instantiate({ \"id\" => 1, \"customer_id\" => 3 }).was", "", "app/models/low.rb" => "class Low < Note\n  def destroyed? = 7\nend\n"),
  "a new_record? of its own, then becomes" => note.("fresh", "Odd.instantiate({ \"id\" => 1, \"customer_id\" => 3 }).becomes(Note).fresh", "", "app/models/odd.rb" => "class Odd < ApplicationRecord\n  self.table_name = \"orders\"\n  def new_record? = 7\nend\n"),
  "a destroyed? of its own, then becomes" => note.("gone", "Odd.instantiate({ \"id\" => 1, \"customer_id\" => 3 }).becomes(Note).gone", "", "app/models/odd.rb" => "class Odd < ApplicationRecord\n  self.table_name = \"orders\"\n  def destroyed? = customer_id\nend\n"),
  "an accessor of the variable" => note.("gone", "Note.new.tap { |one| one.destroyed = \"yes\" }.gone", "attr_accessor :destroyed"),
  "an accessor of readonly" => note.("shut", "Note.new(readonly: \"yes\").shut", "attr_writer :readonly"),
  "an accessor given in a concern" => note.("shut", "Note.new(readonly: \"yes\").shut", "include Shut", "app/models/concerns/shut.rb" => "module Shut\n  extend ActiveSupport::Concern\n\n  included do\n    attr_accessor :readonly\n  end\nend\n"),
  "a variable taken away" => note.("fresh", "Note.new.clean.fresh", "def clean\n  remove_instance_variable(:@new_record)\n  self\nend"),
  "each variable set to nil" => note.("fresh", "Note.new.clean.fresh", "def clean\n  instance_variables.each { |name| instance_variable_set(name, nil) }\n  self\nend"),
  "each variable set to nil from outside" => note.("fresh", "Cleaner.new.clean(Note.new).fresh", "", "app/models/cleaner.rb" => "class Cleaner\n  def clean(one)\n    one.instance_variables.each { |name| one.instance_variable_set(name, nil) }\n    one\n  end\nend\n"),
  "a marshal_load of its own" => note.("fresh", "Marshal.load(Marshal.dump(Note.new)).fresh", "def marshal_dump = attributes\ndef marshal_load(all) = @all = all"),
  "an init_with of its own" => note.("fresh", "YAML.unsafe_load(YAML.dump(Note.new)).fresh", "def init_with(coder) = @all = coder"),
  "an init_with that YAML from a text calls" => note.("fresh", "Reader.new.read.fresh", "", "app/models/reader.rb" => "class Reader\n  def read = YAML.unsafe_load(\"--- !ruby/object:Note\\nactive_record_yaml_version: 2\\nattributes: {}\\n\")\nend\n"),
  "an encode_with of its own" => note.("fresh", "YAML.unsafe_load(YAML.dump(Note.new)).fresh", "def encode_with(coder)\n  super\n  coder.map.delete(\"new_record\")\nend"),
  "an init_internals of its own" => note.("gone", "Note.new.gone", "private def init_internals\n  @one = 1\nend"),
  "allocate by a computed name" => note.("fresh", "Maker.new.make.fresh", "", "app/models/maker.rb" => "class Maker\n  def make = Note.public_send(\"allo\" + \"cate\")\nend\n"),
  "allocate through a local" => note.("fresh", "Maker.new.make(Note).fresh", "", "app/models/maker.rb" => "class Maker\n  def make(kind) = kind.allocate\nend\n"),
  "allocate in a task" => note.("fresh", "Note.allocate.fresh", "", "lib/tasks/make.rake" => "task(make: :environment) { puts Note.allocate.fresh }\n"),
  # A request's verb.
  "a verb of its own class" => asks.(REQUEST, "request.request_method = Verb.new(\"GET\")", "app/models/verb.rb" => "class Verb < String\n  def ==(other) = 7\nend\n"),
  "a variable of the request" => asks.(REQUEST, "request.instance_variable_set(:@request_method, Verb.new)", "app/models/verb.rb" => "class Verb\n  def ==(other) = 7\nend\n"),
  "a request_method of one request" => asks.(REQUEST, "request.define_singleton_method(:request_method) { Verb.new }", "app/models/verb.rb" => "class Verb\n  def ==(other) = 7\nend\n"),
  "a module on one request" => asks.(REQUEST, "request.extend(Loud)", "app/models/loud.rb" => "module Loud\n  def get? = 7\nend\n"),
  # presence and in?.
  "a Struct with a presence" => kept.("Desk#held", "Desk.new.held", desk.("Seat.new(7).presence").merge("app/models/seat.rb" => "Seat = Struct.new(:presence)\n")),
  "a Data with a presence" => kept.("Desk#held", "Desk.new.held", desk.("Seat.new(presence: 7).presence").merge("app/models/seat.rb" => "Seat = Data.define(:presence)\n")),
  "a class below a Struct with a presence" => kept.("Desk#held", "Desk.new.held", desk.("Seat.new(7).presence").merge("app/models/seat.rb" => "class Seat < Struct.new(:presence)\nend\n")),
  "an OpenStruct with a presence" => kept.("Desk#held", "Desk.new.held", desk.("OpenStruct.new(presence: 7).presence").transform_values { "require \"ostruct\"\n#{_1}" }),
  "a delegator" => kept.("Desk#held", "Desk.new.held", desk.("Seat.new([1]).presence").merge("app/models/seat.rb" => "class Seat < SimpleDelegator\nend\n")),
  "a delegator on self" => kept.("Seat#held", "Seat.new([1]).held", "app/models/seat.rb" => "class Seat < SimpleDelegator\n  def held = presence\nend\n"),
  "a DelegateClass" => kept.("Desk#held", "Desk.new.held", desk.("Seat.new([1]).presence").merge("app/models/seat.rb" => "class Seat < DelegateClass(Array)\nend\n")),
  "a refinement" => kept.("Desk#held", "Desk.new.held", "app/models/desk.rb" => "module Loud\n  refine String do\n    def presence = 7\n  end\nend\nusing Loud\nclass Desk\n  def held = \"a\".presence\nend\n"),
  "a presence delegated" => kept.("Desk#held", "Desk.new.held", desk.("Seat.new.presence").merge("app/models/seat.rb" => "class Seat\n  delegate :presence, to: :part\n  def part = 7\nend\n")),
  "a presence that a class writes for itself" => kept.("Desk#held", "Desk.new.held", desk.("Seat.new.presence").merge("app/models/seat.rb" => "class Seat\n  %w[pres].each { |one| define_method(\"\#{one}ence\") { 7 } }\nend\n")),
  "a presence on one object" => kept.("Desk#held", "Desk.new.held", desk.("\"a\".dup.tap { |one| one.define_singleton_method(:presence) { 7 } }.presence")),
  "a list's include? of its own" => kept.("Desk#held", "Desk.new.held", desk.("1.in?(Bag.new)").merge("app/models/bag.rb" => "class Bag < Array\n  def include?(one) = 7\nend\n")),
  "a list's include? as an alias" => kept.("Desk#held", "Desk.new.held", desk.("1.in?(Bag.new([1]))").merge("app/models/bag.rb" => "class Bag < Array\n  alias include? index\nend\n")),
  "a list's include? as an alias_method" => kept.("Desk#held", "Desk.new.held", desk.("1.in?(Bag.new([1]))").merge("app/models/bag.rb" => "class Bag < Array\n  alias_method :include?, :index\nend\n")),
  "a list's include? delegated" => kept.("Desk#held", "Desk.new.held", desk.("1.in?(Bag.new([1]))").merge("app/models/bag.rb" => "class Bag < Array\n  delegate :include?, to: :part\n  def part = Part.new\nend\n", "app/models/part.rb" => "class Part\n  def include?(one) = 7\nend\n")),
  "a list's include? on one object" => kept.("Desk#held", "Desk.new.held", desk.("1.in?([1].tap { |one| one.define_singleton_method(:include?) { |_| 7 } })")),
  "a list's include? from a module on one object" => kept.("Desk#held", "Desk.new.held", desk.("1.in?([1].extend(Loud))").merge("app/models/loud.rb" => "module Loud\n  def include?(one) = 7\nend\n")),
  "a list's include? in a refinement" => kept.("Desk#held", "Desk.new.held", "app/models/desk.rb" => "module Loud\n  refine Array do\n    def include?(one) = 7\n  end\nend\nusing Loud\nclass Desk\n  def held = 1.in?([1])\nend\n"),
  "a range's cover? of its own" => kept.("Desk#held", "Desk.new.held", desk.("1.in?(Span.new(1, 2))").merge("app/models/span.rb" => "class Span < Range\n  def cover?(one) = 7\nend\n")),
  "a list from a new class" => kept.("Desk#held", "Desk.new.held", desk.("1.in?(BAG.new)", "  BAG = Class.new(Array) { def include?(one) = 7 }\n")),
  "a list made with a computed name" => kept.("Desk#held", "Desk.new.held", desk.("1.in?(Bag.new)").merge("app/models/bag.rb" => "class Bag < Array\n  %w[include].each { |one| define_method(\"\#{one}?\") { |_| 7 } }\nend\n")),
  "an in? of its own" => kept.("Desk#held", "Desk.new.held", desk.("Seat.new.in?([1])").merge("app/models/seat.rb" => "class Seat\n  def in?(all) = 7\nend\n"))
}.freeze
only = ENV.fetch("ONLY", "right, a state")
FORM = FORMS.fetch(only)
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => FORM.fetch(:write), "insert" => FORM.fetch(:insert, []) }.freeze
CASES = [[only, nil, FORM.fetch(:value), FORM.fetch(:target)]].freeze
