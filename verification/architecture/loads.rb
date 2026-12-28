# frozen_string_literal: true

require "prism"

# ArchSpec checks constant references. A literal load can cross the
# same boundary before any constant is referenced.
module LoadBoundaries
  module_function

  GENERATED = "verification/semantics/derived"

  def forbidden?(from, target)
    generated = GENERATED
    entry = "verification/semantics/plan_reader"
    return true if from == generated
    return true if target == generated && from != entry
    return true if from.start_with?("lib/") && target.start_with?("lean_to_ruby/")
    return true if from.start_with?("lean_to_ruby/") && target.match?(%r{\Alib/sigfactory(?:/|\z)})
    return true if from.start_with?("lib/sigfactory/booted/") && target.match?(%r{\A(?:steep|rbs)(?:/|\z)})

    shapes = %r{\Alib/sigfactory/data_shapes(?:/|\z)}
    from.match?(shapes) && target.match?(%r{\Alib/sigfactory(?:/|\z)}) && !target.match?(shapes)
  end

  ROOT = File.expand_path("../..", __dir__)

  def literal(node)
    case node
    when Prism::StringNode then node.unescaped
    when Prism::ParenthesesNode then literal(node.body)
    when Prism::StatementsNode then literal(node.body.first) if node.body.size == 1
    when Prism::EmbeddedStatementsNode then literal(node.statements)
    when Prism::BeginNode
      literal(node.statements) unless node.rescue_clause || node.else_clause || node.ensure_clause
    when Prism::CallNode
      if node.name == :+ && node.arguments&.arguments&.size == 1
        left = literal(node.receiver)
        right = literal(node.arguments.arguments.first)
        left + right if left && right
      end
    when Prism::InterpolatedStringNode
      parts = node.parts.map { literal(_1) }
      parts.join if parts.all?
    end
  end

  # Current application boot paths and non-Kernel readers. New dynamic
  # loads need review even when no constant reference is visible.
  def known_dynamic?(path, node)
    case [path, node.name, node.receiver&.slice, node.arguments&.slice]
    in ["lib/sigfactory/booted/schema_file.rb", :load, nil, "@path"]
      true
    in ["lib/sigfactory/reflect.rb", :load, nil, "config"] |
       ["lib/sigfactory/reflect.rb", :require, nil, "feature" | "queries"] |
       ["lib/sigfactory/rails_command.rb", :require, nil, 'File.expand_path("config/boot")']
      true
    in [_, :load, "Marshal" | "Facts" | "Classes" | "asked", _]
      true
    else false
    end
  end

  LOADERS = %w[require require_relative load autoload].freeze
  SEND = %w[send __send__ public_send].freeze
  METHOD = %w[method public_method singleton_method instance_method public_instance_method].freeze

  def unwrap(node)
    case node
    when Prism::ParenthesesNode then unwrap(node.body)
    when Prism::StatementsNode then unwrap(node.body.first) if node.body.size == 1
    when Prism::BeginNode
      unwrap(node.statements) unless node.rescue_clause || node.else_clause || node.ensure_clause
    else node
    end
  end

  def selector(arg)
    arg = unwrap(arg)
    case arg
    when Prism::SymbolNode then arg.unescaped
    when Prism::InterpolatedSymbolNode
      parts = arg.parts.map { literal(_1) }
      parts.join if parts.all?
    when Prism::CallNode
      if %i[freeze dup clone +@ -@ to_sym intern to_s name id2name].include?(arg.name) && !arg.arguments
        selector(arg.receiver)
      else
        literal(arg)
      end
    else literal(arg)
    end
  end

  def expand(args)
    args.flat_map do |node|
      value = unwrap(node.expression) if node.is_a?(Prism::SplatNode)
      value.is_a?(Prism::ArrayNode) ? expand(value.elements) : [value || node]
    end
  end

  ENUM = %w[enum_for to_enum].freeze
  FOLD = %w[inject reduce].freeze
  DISPATCH = SEND + METHOD + ENUM + FOLD + %w[alias_method module_function]

  # Only the method selector is executable. Later arguments might
  # contain data such as a hash key named :load.
  def loader_reference?(node, generated)
    name = node.name.to_s
    return LOADERS.include?(selector(node.receiver)) if name == "to_proc"
    return false unless DISPATCH.include?(name)

    args = expand(node.arguments&.arguments || [])
    while SEND.include?(name) || ENUM.include?(name)
      name = selector(args.shift)
      return true if LOADERS.include?(name)
    end
    if METHOD.include?(name)
      target = selector(args.first)
      return LOADERS.include?(target) || (generated && DISPATCH.include?(target))
    end
    if FOLD.include?(name)
      return false if node.block.is_a?(Prism::BlockNode) && args.size == 1
      return (1..2).cover?(args.size) && LOADERS.include?(selector(args.last))
    end
    return LOADERS.include?(selector(args[1])) if name == "alias_method"
    return args.any? { LOADERS.include?(selector(_1)) } if name == "module_function"

    false
  end

  # Treat literal paths across the boundary as references independently
  # of how Ruby passes them to a loader. Check both load roots.
  def protected_path?(from, name)
    return false unless name && name.valid_encoding?
    return false if name.include?("\0")
    return false unless name.include?("/") || %w[prism steep rbs sigfactory derived].include?(name.delete_suffix(".rb"))

    [ROOT, File.join(ROOT, File.dirname(from))].any? do |base|
      target = File.absolute_path(name, base).delete_prefix("#{ROOT}/").delete_suffix(".rb")
      target = "lib/#{target}" if target.match?(%r{\Asigfactory(?:/|\z)})
      if from == GENERATED
        target.match?(%r{\A(?:lib/sigfactory|lean_to_ruby|prism|steep|rbs)(?:/|\z)})
      else
        forbidden?(from, target)
      end
    end
  end

  # The emitter has a closed set of primitives. No generated expression
  # needs runtime method discovery, aliasing or a computed selector.
  PRIMITIVES = %i[define == new + lambda string_eq call size raise first drop value reverse
                  pair is_a? empty? ! fetch - zero? max div []].freeze

  def outside_emitter?(node, definitions)
    return true if node.is_a?(Prism::AliasMethodNode) || node.is_a?(Prism::AliasGlobalVariableNode)
    if node.is_a?(Prism::BlockArgumentNode)
      return selector(node.expression) != "to_s"
    end
    return false unless node.is_a?(Prism::CallNode)
    return false if PRIMITIVES.include?(node.name) || node.name.to_s.start_with?("field_")
    return false if node.receiver.is_a?(Prism::SelfNode) && definitions.include?(node.name)

    # Keep inert collection operations distinct from loader references.
    args = node.arguments&.arguments || []
    if SEND.include?(node.name.to_s)
      return !%w[fetch []].include?(selector(args.first))
    end
    if FOLD.include?(node.name.to_s)
      return false if node.block.is_a?(Prism::BlockNode) && args.size <= 1
      return selector(args.last) != "first"
    end
    node.name != :each
  end

  def violation(path, source)
    tree = Prism.parse(source, filepath: path)
    raise "Cannot parse #{path}" unless tree.success?

    from = path.delete_suffix(".rb")
    definitions = []
    if from == GENERATED
      tree.value.breadth_first_search do |node|
        definitions << node.name if node.is_a?(Prism::DefNode) && node.receiver.is_a?(Prism::SelfNode)
        false
      end
    end
    tree.value.breadth_first_search do |node|
      next true if from == GENERATED && outside_emitter?(node, definitions)
      case node
      when Prism::StringNode, Prism::InterpolatedStringNode
        next protected_path?(from, literal(node))
      when Prism::CallNode
        next true if node.name == :+ && protected_path?(from, literal(node))
      end
      if node.is_a?(Prism::BlockArgumentNode)
        next LOADERS.include?(selector(node.expression))
      end
      if node.is_a?(Prism::AliasMethodNode)
        next LOADERS.include?(node.old_name.unescaped)
      end
      next false unless node.is_a?(Prism::CallNode)
      next true if loader_reference?(node, from == GENERATED)
      next false unless LOADERS.include?(node.name.to_s)
      next false unless node.arguments
      name = literal(node.arguments.arguments[node.name == :autoload ? 1 : 0])
      if from.start_with?("lean_to_ruby/")
        allowed = { require: %w[json open3 tmpdir inventory], require_relative: %w[graph signatures generate] }
        next !allowed.fetch(node.name, []).include?(name)
      end
      next !known_dynamic?(path, node) unless name

      base = node.name == :require_relative ? File.dirname(path) : "."
      absolute = File.absolute_path(name, File.join(ROOT, base))
      target = absolute.delete_prefix("#{ROOT}/").delete_suffix(".rb")
      target = "lib/#{target}" if target.match?(%r{\Asigfactory(?:/|\z)})
      forbidden?(from, target)
    end
  end

  def check(root)
    paths = Dir.glob("{lib,lean_to_ruby}/**/*.rb", base: root)
    paths.concat %w[verification/semantics/derived.rb verification/semantics/plan_reader.rb]
    paths.each do |path|
      hit = violation(path, File.binread(File.join(root, path)))
      abort "#{path}:#{hit.location.start_line}: forbidden load" if hit
    end
    controls = {
      "lib/sigfactory/data_shapes/shape.rb" => 'require_relative "../workspace"',
      "lib/sigfactory/booted/forms.rb" => 'require "steep"',
      "lib/sigfactory/booted/entities.rb" => 'require "rbs/parser"',
      "lean_to_ruby/generate.rb" => 'require "sigfactory"',
      "lib/sigfactory/trees.rb" => 'require_relative "../../lean_to_ruby/graph"',
      "verification/semantics/derived.rb" => 'require "prism"',
      "lib/sigfactory/project.rb" => 'require_relative "../../verification/semantics/derived"'
    }
    controls.each do |path, source|
      abort "Missed forbidden load in #{path}" unless violation(path, source)
    end
    compiler = "lean_to_ruby/test.rb"
    examples = ['require "sig" "factory"', "require #{File.join(root, 'lib/sigfactory.rb').dump}"]
    examples.concat ['require((("sigfactory/version")))', 'require ("sig" + "factory")',
                     'require "sig#{"factory"}"', 'require(begin "sigfactory" end)']
    examples.concat [%q{require(*["sigfactory/version"])}, %q{require(+"sigfactory")},
                     %q{require(-"sigfactory")}, %q{require("sigfactory".freeze)}]
    examples << 'autoload :Sigfactory, "sigfactory/version"'
    library = ['autoload :LeanToRuby, "lean_to_ruby/graph"', 'require(*["lean_to_ruby/graph"])',
               'require(+"lean_to_ruby/graph")', 'require(-"lean_to_ruby/graph")',
               'require("lean_to_ruby/graph".freeze)']
    library.concat ['send(:require, "lean_to_ruby/graph")', '__send__("require", "lean_to_ruby/graph")',
                    'Kernel.public_send(:require, "lean_to_ruby/graph")', 'method(:require).call("lean_to_ruby/graph")',
                    '["lean_to_ruby/graph"].each(&method(:require))', 'Kernel.method(:require)["lean_to_ruby/graph"]',
                    'alias fetch_file require']
    library.concat ['send(*[:require, "lean_to_ruby/graph"])', 'send("require".freeze, "lean_to_ruby/graph")',
                    'method(*[:require]).call("lean_to_ruby/graph")', ':require.to_proc.call(Kernel, "lean_to_ruby/graph")',
                    'send(:send, :require, "lean_to_ruby/graph")']
    ['{load: 7}.public_send(:fetch, :load)', '{require: 7}.send(:[], :require)'].each do |source|
      abort "Hash key treated as loader" if violation("lib/sigfactory/trees.rb", source)
    end
    forms = ['Kernel.enum_for(:require,P).to_a', 'Kernel.to_enum(:require,P).to_a',
             '[Kernel,P].reduce(:require)', '[P].inject(Kernel,:require)',
             'Kernel.method(:send).call(:require,P)', 'Kernel.public_method(:public_send)[:require,P]',
             'Kernel.send(:to_enum,:require,P).to_a', 'send(:"req#{"uire"}",P)',
             'send(begin :require end,P)', 'send(*([:require,P]))']
    library.concat forms.map { _1.sub("P", '"lean_to_ruby/graph"') }
    library << 'Kernel.enum_for(:require,"verification/./semantics/derived").to_a'
    forms.concat ['send(*:require,P)', 'send(*"require",P)', ':send.to_proc.call(Kernel,:require,P)',
                  ':public_send.to_proc[Kernel,:require,P]', '[[Kernel,:require,P]].each { |a| :__send__.to_proc.call(*a) }',
                  '[Kernel,P].reduce(:require,&nil)', '[Kernel,P].inject(:require,&nil)',
                  'alias dispatch send; dispatch(:require,P)', 'send(:require.name,P)', 'send(:require.id2name,P)']
    ['{require: 7}.send(:fetch, :require)', '[1,2].inject(:require) { |a,b| b }'].each do |source|
      abort "Ordinary collection operation" if violation("#{GENERATED}.rb", source)
    end
    forms.each do |form|
      abort "Missed generated load" unless violation("#{GENERATED}.rb", form.sub("P", '"json"'))
    end
    library.each { |source| abort "Missed library load" unless violation("lib/sigfactory/trees.rb", source) }
    examples.each { |source| abort "Missed literal load" unless violation(compiler, source) }
    abort "Unrelated library" if violation(compiler, 'require "json"')
    puts "Detected all #{controls.size + examples.size + library.size + forms.size} forbidden literal loads."
  end
end
