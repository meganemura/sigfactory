# frozen_string_literal: true

# plan.rb APP_DIR OUT [HAND_DIR]: reads an app's Ruby and its signatures and
# writes every result, parameter and instance variable with the type written
# there, in a form watch.rb can hold values to with no gem at hand.
#
# The places are the ones TypeBreakdown counts, so the total here is the
# denominator of the typed share. It reads text alone and runs no code of the app.
require "json"
require "rbs"
require_relative "model_places"
require File.join(ENV.fetch("SIGFACTORY_ROOT") { File.expand_path("../../..", __dir__) }, "verification/targets/declaration_coverage")

module HeldTypes
  # A type as nested arrays. What a value cannot be asked (a type variable,
  # what a block gives) becomes "any", which the watcher counts as not looked at.
  class Shapes
    T = RBS::Types
    attr_reader :interfaces, :above

    def initialize(env)
      @env = env
      @builder = RBS::DefinitionBuilder.new(env: env)
      @interfaces = {}
      @above = {}
    end

    def of(type)
      case type
      when T::Bases::Void, T::Bases::Top then ["top"]
      when T::Bases::Nil then ["nil"]
      when T::Bases::Bool then ["bool"]
      when T::Bases::Bottom then ["bot"]
      when T::Bases::Self then ["self"]
      when T::Bases::Instance then ["instance"]
      when T::Optional then ["or", of(type.type).then { _1[0] == "or" ? _1[1] : [_1] } | [["nil"]]]
      when T::Union then ["or", type.types.flat_map { |t| of(t).then { _1[0] == "or" ? _1[1] : [_1] } }]
      when T::Intersection then ["and", type.types.map { of(_1) }]
      when T::Literal then ["literal", type.literal.class.name, type.literal.to_s]
      when T::Tuple then ["tuple", type.types.map { of(_1) }]
      when T::Record then ["record", type.all_fields.map { |key, (field, required)| [key.class.name, key.to_s, of(field), required] }]
      when T::Proc then ["proc"]
      when T::ClassSingleton then known(type.name); ["singleton", type.name.to_s]
      when T::ClassInstance then known(type.name); ["class", type.name.to_s, type.args.map { of(_1) }]
      when T::Alias then expanded(type)
      when T::Interface then methods_of(type); ["interface", type.name.to_s]
      else ["any"]
      end
    end

    private

    # The classes above one, for a class that is in RBS alone: a value there
    # is at least an object of the first of them that Ruby has.
    def known(name)
      @above[name.to_s] ||= @builder.ancestor_builder.instance_ancestors(name).ancestors.filter_map { _1.name.to_s if _1.respond_to?(:name) && _1.name.class? }.drop(1)
    rescue StandardError
      @above[name.to_s] = []
    end

    def expanded(type)
      @depth = @depth.to_i + 1
      @depth > 8 ? ["any"] : of(@builder.expand_alias2(type.name, type.args))
    rescue RBS::BaseError
      ["any"]
    ensure
      @depth -= 1
    end

    def methods_of(type)
      @interfaces[type.name.to_s] ||= @builder.build_interface(type.name).methods.keys.map(&:to_s)
    rescue RBS::BaseError
      @interfaces[type.name.to_s] = nil
    end
  end

  # The places of TypeBreakdown, each with the overloads written for it.
  class Places < Sigfactory::TypeBreakdown
    def list(environment, files, hand, models = [])
      shapes = Shapes.new(environment)
      written = { "derived" => empty, "hand" => empty }
      returns = Set.new
      needing = Set.new
      environment.each_rbs_source.each do |source|
        by = hand.call(source.buffer.name.to_s) or next
        Sigfactory::Stats.collect_typed(source.declarations, [], returns, needing)
        collect(source.declarations, "", *written.fetch(by))
      end
      names = names_in(files)
      @solid = files.each_value.with_object({}) { |text, found| solid(Prism.parse(text).value, nil, found) }
      rows = @methods.flat_map { |key, forms| method_rows(key, forms, written, returns, needing, names, shapes) }
      rows += @variables.map { |owner, name| variable_row(owner, name, written, shapes) }
      # What the signatures say of a def that TypeBreakdown does not count, as one
      # in a concern's `class_methods` block: no place of the total, held all the same.
      own = @methods.keys.to_set
      beside = written.values.flat_map { _1[0].keys }.uniq.reject { own.include?(_1) }.flat_map do |key|
        forms = written.values.flat_map { _1[0].fetch(key, []) }.map { parameter_types(_1).keys.to_set }.to_set
        method_rows(key, forms, written, returns, needing, names, shapes)
      end
      rows += beside.map { _1.merge("beside" => true) }
      sources = environment.each_rbs_source.filter_map { |source| (by = hand.call(source.buffer.name.to_s)) && [by, source.declarations] }
      made = ModelPlaces.new(models, own, shapes, method(:concrete?)).list(sources)
      { "places" => rows, "models" => made, "interfaces" => shapes.interfaces, "above" => shapes.above }
    end

    private

    LITERALS = [Prism::IntegerNode, Prism::FloatNode, Prism::StringNode, Prism::SymbolNode, Prism::TrueNode, Prism::FalseNode, Prism::ArrayNode, Prism::HashNode].freeze

    def empty = [Hash.new { |hash, key| hash[key] = [] }, {}]

    def names_in(files)
      files.values.flat_map { Sigfactory::Outline.of(_1, hooks: Sigfactory::Workspace::HOOKS) }.each_with_object({}) do |ns, names|
        ns.defined_methods.each do |method|
          key = ns.name.delete_prefix("::") + (method.singleton ? "." : "#") + method.name
          method.parameters.each_index do |at|
            slot = parameter_keys(method.parameters[0..at]).to_a.last or next
            # A required parameter behind a rest changes nothing of the ones before it.
            (names[key] ||= {})[slot] ||= method.parameters[at].name.to_s
          end
        end
      end
    end

    # By the names of a def and of its parameter, whether each default written
    # there is a literal: a nil that comes to such a parameter was passed.
    def solid(node, name = nil, found = {})
      name = node.name.to_s if node.is_a?(Prism::DefNode)
      if node.is_a?(Prism::OptionalParameterNode) || node.is_a?(Prism::OptionalKeywordParameterNode)
        key = [name, node.name.to_s]
        found[key] = found.fetch(key, true) && LITERALS.any? { _1 === node.value }
      end
      node.compact_child_nodes.each { solid(_1, name, found) }
      found
    end

    def method_rows(key, forms, written, returns, needing, names, shapes)
      by = written["hand"][0].key?(key) ? "hand" : "derived"
      functions = written.fetch(by)[0].fetch(key, [])
      mappings = functions.map { parameter_types(_1) }
      slots = slots(key, forms, mappings, functions)
      fit = forms.size == 1 && !mappings.empty? && mappings.all? { _1.keys.to_set == slots }
      results = functions.map(&:return_type)
      kind = returns.include?(key) ? (void?(functions) ? "void" : "typed") : (needing.include?(key) ? "interface" : "untyped")
      # An overload of a def is one row of types: which result may come hangs on the arguments.
      overloads = mappings.each_with_index.map do |mapping, at|
        { "result" => shapes.of(results[at]), "slots" => fit ? slots.map { [_1.join(":"), shapes.of(mapping.fetch(_1))] }.to_h : {} }
      end
      [{ "id" => "result #{key}", "kind" => kind, "by" => by, "type" => results.map(&:to_s).uniq.join(" || "), "overloads" => overloads,
         "solid" => slots.select { @solid[[key[/[^#.]+\z/], names.dig(key, _1).to_s]] }.map { _1.join(":") },
         "names" => slots.to_h { [_1.join(":"), names.dig(key, _1)] } }] +
        slots.map do |slot|
          types = fit ? mappings.map { _1.fetch(slot) } : []
          kind = if !fit || types.any? { !concrete?(_1) } then "untyped"
                 elsif types.any? { HeldTypes.interface?(_1) } then "interface"
                 else "typed" end
          { "id" => "parameter #{key} #{slot.join(":")}", "kind" => kind, "by" => by, "type" => types.map(&:to_s).uniq.join(" || "),
            "shape" => (shapes.of(types[0]) if types.size == 1) }
        end
    end

    def variable_row(owner, name, written, shapes)
      by = written["hand"][1].key?([owner, name]) ? "hand" : "derived"
      type = written.fetch(by)[1][[owner, name]]
      kind = type.nil? || !concrete?(type) ? "untyped" : (HeldTypes.interface?(type) ? "interface" : "typed")
      { "id" => "variable #{owner} #{name}", "kind" => kind, "by" => by, "type" => type.to_s, "shape" => type && shapes.of(type) }
    end
  end

  JUMPED = [Prism::BlockNode, Prism::RescueNode, Prism::RescueModifierNode, Prism::EnsureNode, Prism::ForNode].freeze

  # The defs, by file and line, that may come back by a `return` in a block, a
  # rescue, an ensure or a for of their own, or out of a begin with both. Where a method written in C made
  # the call, Ruby tells a trace that such a def gave nil, whatever it gave.
  def self.jumps(files, root)
    found = []
    walk = lambda do |node, path, line, around|
      case node
      when Prism::DefNode then line, around = node.location.start_line, []
      when Prism::LambdaNode then line = nil
      when *JUMPED then around |= [:jump]
      # A `return` that leaves both a rescue and an ensure is told so too, and one of the two alone is not.
      when Prism::BeginNode then around |= [(:rescue if node.rescue_clause), (:ensure if node.ensure_clause)].compact
      when Prism::ReturnNode then found << "#{path}:#{line}" if line && (around.include?(:jump) || (%i[rescue ensure] - around).empty?)
      end
      node.compact_child_nodes.each { walk.(_1, path, line, around) }
    end
    files.each { |path, text| walk.(Prism.parse(text).value, path.to_s.delete_prefix("#{root}/"), nil, []) }
    found.uniq
  end

  # The models of the booted app with their columns and associations.
  def self.models(root)
    path = File.join(root, Sigfactory::Workspace::FACTS)
    File.file?(path) ? JSON.parse(File.read(path)).fetch("models", []) : []
  end

  def self.interface?(type) = Sigfactory::InterfaceOnly.in?(type.to_s)

  def self.environment(root)
    loader = RBS::EnvironmentLoader.new
    path = File.join(root, Sigfactory::Workspace::FACTS)
    facts = File.file?(path) ? JSON.parse(File.read(path)) : {}
    (facts.dig("libraries", "loaded") || []).each { |name| loader.add(library: name, version: nil) if loader.has_library?(library: name, version: nil) }
    loader.add(path: Pathname(root) + "sig")
    RBS::Environment.from_loader(loader).resolve_type_names
  end
end

if $PROGRAM_NAME == __FILE__
  root, out, hand = ARGV
  root = File.realpath(root)
  hand = File.join(root, hand || "sig/hand", "")
  own = File.join(root, "sig", "")
  origin = ->(path) { path.start_with?(hand) ? "hand" : (path.start_with?(own) ? "derived" : nil) }
  files = DeclarationCoverage.sources(root)
  plan = HeldTypes::Places.new(files).list(HeldTypes.environment(root), files, origin, HeldTypes.models(root))
  # A check of the watcher itself: with every type a wrong one, each place that
  # the run reaches has to break.
  if ENV["HELD_SPOIL"]
    wrong = ["class", "::Encoding::Converter", []]
    plan["places"].each do |row|
      row["overloads"]&.each { |fit| fit["result"] = wrong; fit["slots"].transform_values! { wrong } }
      row["shape"] &&= wrong
    end
    plan["models"].each { |row| row["shapes"].map! { wrong } }
  end
  File.write(out, JSON.generate(plan.merge("root" => root, "jumps" => HeldTypes.jumps(files, root))))
  counted = plan["places"].reject { _1["beside"] }
  puts "#{counted.size} places: #{counted.map { _1.values_at("by", "kind").join(" ") }.tally.sort.to_h}"
  puts "#{plan["models"].size} types of columns and associations: #{plan["models"].map { _1.values_at("group", "kind").join(" ") }.tally.sort.to_h}"
end
