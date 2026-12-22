# Runs each case of cases.rb through a real Grape API, and writes the project
# that the checker reads: the interface of each entity, by the rule under
# test (E1 to E6 below), the overloads of `present`, and the same calls.
#
#   ruby write.rb DIR     # DIR gets lib/, sig/, Steepfile, results.txt
#
# GRAPE_ENTITY names a version of grape-entity.
gem "grape-entity", ENV["GRAPE_ENTITY"] if ENV["GRAPE_ENTITY"]
require "active_support/all"
require "ostruct"
require "ipaddr"
require "pathname"
require "bigdecimal"
require "grape"
require "grape-entity"
require "rack/mock"
require "fileutils"
require "prism"
require_relative "cases"

DOCUMENTED = {
  "Integer" => "::Integer", "Float" => "::Numeric", "BigDecimal" => "::Numeric", "Numeric" => "::Numeric",
  "String" => "(::String | ::Symbol | ::Date | ::Time | ::BigDecimal | ::ActiveSupport::TimeWithZone)",
  "Date" => "(::Date | ::Time | ::String | ::ActiveSupport::TimeWithZone)", "Time" => "(::Date | ::Time | ::String | ::ActiveSupport::TimeWithZone)",
}.freeze
OWN = %i[presented serializable_hash delegate_attribute exec_with_object initialize root_exposures].freeze

def interface(entity) = "::#{entity.name.sub(/(\w+)\z/) { "_#{_1}" }}"

# FIXED=1 writes the rule with the conditions of README.md.
FIXED = ENV["FIXED"] == "1"

def object(entity)
  one = "#{interface(entity)} | ::Hash[untyped, untyped] | ::OpenStruct | nil"
  "(#{one} | ::_Many[#{FIXED ? "(#{one})" : interface(entity)}])"
end

# A key made by a proc is the proc itself: the page does not speak of it.
def key(exposure) = exposure.instance_variable_get(:@key)

# E1 to E5. E6 is left to the cases, whose private name is no public one.
def names(entity, exposures = entity.root_exposures.to_a)
  exposures.each_with_index.flat_map do |exposure, index|
    next [] if exposure.conditions.any? { !_1.is_a?(Grape::Entity::Condition::BlockCondition) } || exposure.conditional?
    next [] if exposures.drop(index + 1).any? { key(_1) == key(exposure) || (FIXED && key(_1).respond_to?(:call)) }
    next names(entity, exposure.nested_exposures.to_a) if exposure.nesting?
    next [] if exposure.is_safe || entity.new(nil).respond_to?(exposure.attribute, true)

    inner = exposure.is_a?(Grape::Entity::Exposure::RepresentExposure) ? exposure.subexposure : exposure
    next [] if inner.is_a?(Grape::Entity::Exposure::BlockExposure)
    next [[exposure.attribute, object(exposure.using_class)]] unless inner.equal?(exposure)

    type = exposure.is_a?(Grape::Entity::Exposure::DelegatorExposure) && DOCUMENTED[exposure.documentation&.dig(:type).to_s]
    [[exposure.attribute, type ? "(#{type} | nil)" : "untyped"]]
  end.uniq(&:first)
end

# C1, as far as the page names the methods.
def read?(entity)
  if FIXED
    # Every name that Grape::Entity answers itself is answered by the gem.
    gem = Gem.loaded_specs["grape-entity"].full_gem_path
    own = ->(method) { method.owner == Grape::Entity || method.owner == Grape::Entity.singleton_class || method.source_location&.first.to_s.start_with?(gem) }
    return (Grape::Entity.instance_methods(false) + Grape::Entity.private_instance_methods(false)).all? { own.(entity.instance_method(_1)) } &&
        Grape::Entity.singleton_methods(false).all? { own.(entity.method(_1)) }
  end

  OWN.all? { entity.instance_method(_1).owner == Grape::Entity } && entity.method(:represent).owner == Grape::Entity.singleton_class
end

# The call names the entity in its own text and holds no splat.
def named?(call, space)
  calls = [Prism.parse(call).value]
  while (node = calls.shift)
    calls.concat(node.compact_child_nodes)
    next unless node.is_a?(Prism::CallNode) && node.name == :present

    arguments = node.arguments&.arguments.to_a
    return false if arguments.any? { _1.is_a?(Prism::SplatNode) }

    pairs = arguments.grep(Prism::KeywordHashNode).flat_map(&:elements)
    return false if pairs.any? { _1.is_a?(Prism::AssocSplatNode) }

    with = pairs.find { _1.key.is_a?(Prism::SymbolNode) && _1.key.unescaped == "with" }&.value
    return with.is_a?(Prism::ConstantReadNode) && space.const_get(with.name) < Grape::Entity
  end
  false
end

dir = ARGV.fetch(0)
FileUtils.mkdir_p(["#{dir}/lib", "#{dir}/sig"])
results = []
CASES.each_with_index do |(name, ruby, sig, call, other), index|
  mod = "C#{index}"
  ruby = ruby.gsub("MOD", mod)
  call = call.gsub("MOD", mod)
  Object.class_eval("module #{mod}\n#{ruby}\nend", name)
  space = Object.const_get(mod)
  app = space.module_eval("Class.new(Grape::API) do\n  format :json\n  #{other&.fetch(:head)}\n  get('/x') { #{call} }\nend", name)
  answer = begin
    response = Rack::MockRequest.new(app).get("/x")
    response.status < 300 ? "works   #{response.body[0, 60]}" : "fails   #{response.status} #{response.body[0, 60]}"
  rescue Exception => e # rubocop:disable Lint/RescueException
    "fails   #{e.class}: #{e.message.lines.first.to_s.strip[0, 60]}"
  end
  entities = space.constants.sort.map { space.const_get(_1) }.grep(Class).select { _1 < Grape::Entity }
  overloads = ["(*untyped, only: untyped, **untyped) -> untyped", "(*untyped, except: untyped, **untyped) -> untyped"]
  text = +"module #{mod}\n#{sig}\n"
  (space.constants.map { space.const_get(_1) }.grep(Class) - entities).each { text << "class #{_1.name.split("::").last}\nend\n" unless sig.include?("class #{_1.name.split("::").last}") }
  entities.each do |entity|
    short = entity.name.split("::").last
    parent = entity.superclass == Grape::Entity ? "::Grape::Entity" : entity.superclass.name
    text << "class #{short} < #{parent}\nend\n"
    held = read?(entity) ? object(entity) : "untyped"
    text << "interface _#{short}\n#{names(entity).map { |n, t| "  def #{n}: () -> #{t}\n" }.join}end\n"
    overloads << "(#{held}, with: singleton(#{short}), **untyped) -> untyped" << "(untyped, #{held}, with: singleton(#{short}), **untyped) -> untyped"
  end
  overloads << "(untyped) -> untyped" << "(::Symbol, untyped) -> untyped"
  text << "class Endpoint\n  def params: () -> untyped\n  def body: (untyped) -> untyped\n  def go: () -> void\n  def present: #{overloads.join("\n             | ")}\nend\nend\n"
  File.write("#{dir}/sig/#{mod}.rbs", text)
  File.write("#{dir}/lib/#{mod}.rb", "module #{mod}\n  class Endpoint\n    def go\n      #{call}\n    end\n  end\nend\n")
  results << [mod, name, answer, !FIXED || named?(call, space)].join("\t")
end
File.write("#{dir}/sig/base.rbs", <<~RBS)
  interface _Many[T]
    def to_ary: () -> Array[T]
  end
  class OpenStruct
    def initialize: (?untyped, **untyped) -> void
    def method_missing: (*untyped) -> untyped
  end
  module Grape
    class Entity
    end
  end
  module ActiveSupport
    class TimeWithZone
    end
    class Duration
    end
  end
RBS
File.write("#{dir}/Steepfile", "target :lib do\n  check \"lib\"\n  signature \"sig\"\n  library \"delegate\", \"uri\", \"pathname\", \"ipaddr\", \"bigdecimal\", \"date\", \"time\", \"monitor\", \"socket\"\nend\n")
File.write("#{dir}/results.txt", "#{results.join("\n")}\n")
puts "grape #{Gem.loaded_specs["grape"].version}, grape-entity #{Gem.loaded_specs["grape-entity"].version}, #{CASES.size} cases"
