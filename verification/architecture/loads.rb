# frozen_string_literal: true

require "prism"

# ArchSpec checks constant references. A literal load can cross the
# same boundary before any constant is referenced.
module LoadBoundaries
  module_function

  def forbidden?(from, target)
    generated = "verification/semantics/derived"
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
  INDIRECT = %i[send __send__ public_send method public_method singleton_method instance_method
                public_instance_method alias_method module_function].freeze

  def loader_reference?(node)
    return false unless INDIRECT.include?(node.name)

    node.arguments&.arguments&.any? do |arg|
      name = arg.is_a?(Prism::SymbolNode) ? arg.unescaped : literal(arg)
      LOADERS.include?(name)
    end
  end

  def violation(path, source)
    tree = Prism.parse(source, filepath: path)
    raise "Cannot parse #{path}" unless tree.success?

    from = path.delete_suffix(".rb")
    tree.value.breadth_first_search do |node|
      if node.is_a?(Prism::AliasMethodNode)
        next LOADERS.include?(node.old_name.unescaped)
      end
      next false unless node.is_a?(Prism::CallNode)
      next true if loader_reference?(node)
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
    library.each { |source| abort "Missed library load" unless violation("lib/sigfactory/trees.rb", source) }
    examples.each { |source| abort "Missed literal load" unless violation(compiler, source) }
    abort "Unrelated library" if violation(compiler, 'require "json"')
    puts "Detected all #{controls.size + examples.size + library.size} forbidden literal loads."
  end
end
