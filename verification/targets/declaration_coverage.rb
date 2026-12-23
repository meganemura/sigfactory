# frozen_string_literal: true

# Compare two generated signature directories against a single inventory
# of application Ruby. This reads the target statically, including when
# default init has no results.json. It neither executes the target nor
# estimates which calls or contracts have been verified.
require_relative "../../lib/sigfactory"
require "json"

class DeclarationCoverage
  # The Ruby files that init has the checker read, with their text: app/,
  # lib/, and the folders the booted app autoloads from beside them.
  # pages_sample.rb asks stats for the same folders, since a sample that
  # counts over others cannot be compared with it. A folder with no facts has app/ and lib/ alone.
  def self.sources(root)
    Dir.glob(folders(root).map { "#{_1}/**/*.rb" }, base: root).uniq.sort.to_h { [_1, File.read(File.join(root, _1))] }
  end

  # Those folders, as far as the app has them. What a setting adds, such as
  # db/ in a Rails app, is not among them, so the counts of two releases
  # with other defaults stay comparable.
  def self.folders(root)
    facts = File.join(root, Sigfactory::Workspace::FACTS)
    patterns = File.file?(facts) ? JSON.parse(File.read(facts)).dig("inputs", "patterns") : []
    (Sigfactory::Init::CHECKED + Sigfactory::Init.autoloaded(patterns || [])).select { File.directory?(File.join(root, _1)) }
  end

  def initialize(files)
    @methods = Hash.new { |hash, key| hash[key] = Set.new }
    @delegates = Set.new
    files.each do |path, text|
      raise ArgumentError, "invalid Ruby in #{path}" unless Prism.parse(text).success?

      Sigfactory::Outline.delegations(text, hooks: Sigfactory::Workspace::HOOKS).each { |owner, name, *| @delegates << "#{owner.delete_prefix("::")}##{name}" }

      Sigfactory::Outline.of(text, hooks: Sigfactory::Workspace::HOOKS).each do |ns|
        ns.defined_methods.each do |method|
          name = ns.name.delete_prefix("::") + (method.singleton ? "." : "#") + method.name
          @methods[name] << parameter_keys(method.parameters)
        end
      end
    end
    @blockless = Sigfactory::Needs.new(files, ->(_, _) { [] }).methods.filter_map do |key, defs|
      key.delete_prefix("::") if defs.none? { Sigfactory::Interfaces.takes_block?(_1.node) }
    end.to_set
    @variables = Set.new
    code = Sigfactory::Assigned::Code.new(files)
    [code.classes, code.modules].each do |bodies|
      bodies.each do |owner, body|
        body.defs.each_value do |definition|
          Sigfactory::Assigned::Code.writes(definition.node).each do |variable|
            @variables << [owner.delete_prefix("::"), variable]
          end
        end
      end
    end
  end

  def measure(signatures)
    return unavailable("no generated RBS") if signatures.empty?

    methods = Hash.new { |hash, key| hash[key] = [] }
    variables = {}
    returns = Set.new
    needing = Set.new
    signatures.each do |text|
      _, _, declarations = RBS::Parser.parse_signature(text)
      Sigfactory::Stats.collect_typed(declarations, [], returns, needing)
      collect(declarations, "", methods, variables)
    end

    parameters = typed = needed = 0
    @methods.each do |key, shapes|
      # Count each binding position once. A reopening with another shape
      # or an incompatible overload supplies no reliable correspondence.
      mappings = methods[key].map { |function| parameter_types(function) }
      slots = slots(key, shapes, mappings)
      parameters += slots.size
      next unless shapes.size == 1 && !mappings.empty?

      next unless mappings.all? { |mapping| mapping.keys.to_set == slots }

      given = slots.map { |slot| mappings.map { |mapping| mapping.fetch(slot) } }.select { |types| types.all? { concrete?(_1) } }
      asked = given.count { |types| types.any? { Sigfactory::InterfaceOnly.in?(_1.to_s) } }
      needed += asked
      typed += given.size - asked
    end
    results = (@methods.keys.to_set & returns).size
    answered = (@methods.keys.to_set & (needing - returns)).size
    # `void` says that no caller reads the result: neither a class nor untyped.
    nothing = (@methods.keys.to_set & returns).count { |key| void?(methods[key]) }
    held = variables.slice(*@variables).values
    kept = held.count { Sigfactory::InterfaceOnly.in?(_1.to_s) }
    ivars = held.size - kept
    {
      results: ratio(results, @methods.size, answered).merge(void: nothing),
      parameters: ratio(typed, parameters, needed),
      ivars: ratio(ivars, @variables.size, kept),
      total: ratio(results + typed + ivars, @methods.size + parameters + @variables.size, answered + needed + kept).merge(void: nothing)
    }
  rescue RBS::ParsingError => e
    unavailable("invalid generated RBS: #{e.message.lines.first.strip}")
  end

  private

  def unavailable(reason)
    { results: nil, parameters: nil, ivars: nil, total: nil, reason: reason }
  end

  # The parameters of a method. A delegate has the ones of the method it
  # calls where its signature gives them: `(...)` is what the line spells, and
  # for a reader there is then nothing to type.
  def slots(key, shapes, mappings)
    return shapes.reduce(:|) unless @delegates.include?(key) && shapes.size == 1 && !mappings.empty?

    mappings.map { _1.keys.to_set }.reduce(:|)
  end

  # A slot whose type is only the methods it needs is counted under
  # "interface" and never under "typed", so no sum of the two is made here.
  def ratio(typed, total, interface = 0)
    return { typed: 0, interface: 0, total: 0, percentage: nil, reason: "no slots in scope" } if total.zero?

    { typed: typed, interface: interface, total: total, percentage: (100.0 * typed / total).round(2) }
  end

  # Whether every overload that gives a result gives `void`. Such a result
  # is in "typed" too, as stats counts it.
  def void?(functions)
    given = functions.map(&:return_type).select { concrete?(_1) }
    given.any? && given.all?(RBS::Types::Bases::Void)
  end

  def concrete?(type)
    !type.is_a?(RBS::Types::Bases::Any)
  end

  # The overloads that a caller may fit. One of a method that takes no block
  # may be there for its body alone, with a block that never returns
  # (Interfaces::ALONE): its untyped parameters hold no caller to anything,
  # and no caller fits it.
  def functions(key, decl)
    types = decl.overloads.map(&:method_type)
    types = types.reject { |type| type.block && type.block.type.return_type.to_s.end_with?("::#{Sigfactory::Interfaces::ALONE}") } if @blockless.include?(key)
    types.map(&:type)
  end

  # An overload may ask for a parameter that the def gives a default, so a
  # slot is told by its place or its name, and not by whether a call may
  # leave it out.
  def parameter_keys(parameters)
    counts = Hash.new(0)
    trailing = false
    parameters.each_with_object(Set.new) do |param, keys|
      kind = param.kind
      next if %w[block nokey].include?(kind)

      trailing = true if %w[opt rest].include?(kind)
      kind = "post" if trailing && kind == "req"
      if %w[key keyreq].include?(kind)
        keys << ["key", param.name]
      else
        kind = "place" if %w[req opt].include?(kind)
        keys << [kind, counts[kind]]
        counts[kind] += 1
      end
    end
  end

  def parameter_types(function)
    return {} unless function.is_a?(RBS::Types::Function)

    types = {}
    { "place" => function.required_positionals + function.optional_positionals, "post" => function.trailing_positionals }.each do |kind, params|
      params.each_with_index { |param, index| types[[kind, index]] = param.type }
    end
    types[["rest", 0]] = function.rest_positionals.type if function.rest_positionals
    types[["keyrest", 0]] = function.rest_keywords.type if function.rest_keywords
    function.required_keywords.merge(function.optional_keywords).each { |name, param| types[["key", name.to_s]] = param.type }
    types
  end

  def collect(declarations, owner, methods, variables)
    declarations.each do |decl|
      case decl
      when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
        name = decl.name.to_s.delete_prefix("::")
        name = "#{owner}::#{name}" unless owner.empty? || decl.name.absolute?
        collect(decl.members, name, methods, variables)
      when RBS::AST::Members::MethodDefinition
        methods["#{owner}##{decl.name}"].concat(functions("#{owner}##{decl.name}", decl)) if decl.instance?
        methods["#{owner}.#{decl.name}"].concat(functions("#{owner}.#{decl.name}", decl)) if decl.singleton?
      when RBS::AST::Members::InstanceVariable
        variables[[owner, decl.name]] = decl.type if concrete?(decl.type)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby #{$PROGRAM_NAME} TARGET DEFAULT_SIG FULL_SIG" unless ARGV.size == 3
  root, *folders = ARGV
  files = DeclarationCoverage.sources(root)
  abort "no Ruby sources in #{root}" if files.empty?
  inventory = DeclarationCoverage.new(files)
  reports = %w[default full].zip(folders).to_h do |setting, folder|
    signatures = Dir.glob(File.join(folder, "**/*.rbs")).sort.map { File.read(_1) }
    [setting, inventory.measure(signatures)]
  end
  puts JSON.pretty_generate({ files: files.size }.merge(reports))
end
