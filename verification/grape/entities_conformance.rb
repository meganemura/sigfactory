# frozen_string_literal: true

# Holds the names Sigfactory::Entities gives an entity to real requests: a
# finding on a name is right only when a request with an object that lacks
# that name alone fails. For each entity below and each name it could
# read, it presents such an object through a real Grape API.
#
#   ruby -Ilib verification/grape/entities_conformance.rb [GRAPE_VERSION [GRAPE_ENTITY_VERSION]]
#
# CI runs it on the versions of the Gemfile. Others run outside the bundle,
# once they are installed.
#
# A name that fails and that Entities leaves out is a miss, which is
# allowed, and counted. A name that works and that Entities gives is wrong.
require "logger"
gem "grape", ARGV[0] if ARGV[0]
gem "grape-entity", ARGV[1] if ARGV[1]
require "active_support/all"
require "grape"
require "grape-entity"
require "rack/mock"
require "sigfactory/booted/endpoints"
require "sigfactory/booted/entities"

NAMES = %w[id total note customer].freeze
# The value of a name, as an object that answers it gives it.
class Answers
  [*NAMES, "format"].each { |name| define_method(name) { 1 } }
end
def object_without(name) = Answers.new.tap { |object| object.singleton_class.undef_method(name) }

ENTITIES = {
  "Plain" => proc { expose :id, :total },
  "Renamed" => proc { expose :total, as: :sum },
  "Conditions" => proc { expose :id, if: ->(_, _) { false }; expose :total, unless: { x: 1 }; expose :note, if: :full },
  "Within" => proc { with_options(if: ->(_, _) { false }) { expose :id }; expose :total },
  "Safe" => proc { expose :id, safe: true; expose :total },
  "Block" => proc { expose(:id) { |_, _| 2 }; expose :total },
  "Formatted" => proc { expose(:id, format_with: ->(value) { value.to_s }) },
  "NilHidden" => proc { expose :id, expose_nil: false },
  "Default" => proc { expose :id, default: 3 },
  "Nested" => proc { expose(:a) { expose :id; expose(:b) { expose :total } } },
  "NestedOff" => proc { expose(:a, if: ->(_, _) { false }) { expose(:b) { expose :id } }; expose :total },
  "SameKey" => proc { expose :id, as: :a; expose :total, as: :a },
  "TextKey" => proc { expose :id, as: "a"; expose :total, as: :a },
  "NestedTwice" => proc { expose(:a) { expose :id }; expose(:a) { expose :total } },
  "NestedThenPlain" => proc { expose(:a) { expose :id }; expose(:a) { expose :total }; expose :note, as: :a },
  "ProcKey" => proc { expose(:x) { expose :total }; expose(:x) { expose :note }; expose :id, as: ->(_, *) { :x } },
  "Merged" => proc { expose :id; expose(:customer, merge: true) { |_, _| { z: 1 } } },
  "Own" => proc { expose :id; expose :total; define_method(:id) { 5 } },
  "OfKernel" => proc { expose :id; expose :format },
  "ToJson" => proc { expose :id; define_method(:to_json) { |*| "{}" }; define_method(:serializable_hash) { |*| {} } },
  "Options" => proc { expose :id; expose :total; define_method(:options) { Grape::Entity::Options.new(only: [:total]) } },
  "Collection" => proc { expose :id; present_collection true }
}.freeze
ENTITIES.each { |name, body| Object.const_set(name, Class.new(Grape::Entity, &body)) }
class Child < Plain
  expose :note
end
class Unexposed < Plain
  unexpose :id
end

SHOWN = [] # rubocop:disable Style/MutableConstant
class Api < Grape::API
  format :json
  get(":entity/:shape") do
    object = SHOWN.last
    present(params[:shape] == "many" ? [object] : object, with: Object.const_get(params[:entity]))
  end
end

def fails?(entity, shape, object)
  SHOWN << object
  Rack::MockRequest.new(Api).get("/#{entity}/#{shape}").status >= 500
rescue NoMethodError, NameError
  true
end

read = Sigfactory::Entities.read.to_h { [_1.fetch(:name), _1] }
held = missed = wrong = 0
(ENTITIES.keys + %w[Child Unexposed]).each do |entity|
  given = read.fetch(entity).fetch(:reads).map { _1.fetch(:name) }
  %w[one many].each do |shape|
    # Without this, an entity that fails for another reason would hold every name.
    abort "#{entity} #{shape}: a request with a whole object fails" if fails?(entity, shape, Answers.new)

    NAMES.each do |name|
      failed = fails?(entity, shape, object_without(name))
      if given.include?(name) then failed ? held += 1 : (wrong += 1) && puts("WRONG #{entity} #{shape}: a request works without #{name}")
      elsif failed then missed += 1
      end
    end
  end
end
puts "grape #{Grape::VERSION}, grape-entity #{Gem.loaded_specs["grape-entity"].version}: #{held} names held to a failing request, #{missed} left out, #{wrong} wrong"
exit(wrong.zero? && held.positive? ? 0 : 1)
