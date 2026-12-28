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

  def violation(path, source)
    tree = Prism.parse(source, filepath: path)
    raise "Cannot parse #{path}" unless tree.success?

    from = path.delete_suffix(".rb")
    tree.value.breadth_first_search do |node|
      next false unless node.is_a?(Prism::CallNode) && %i[require require_relative load].include?(node.name)
      value = node.arguments&.arguments&.first
      next false unless value.is_a?(Prism::StringNode)

      name = value.unescaped.delete_suffix(".rb")
      base = node.name == :require_relative ? File.dirname(path) : "."
      target = File.expand_path(name, "/#{base}").delete_prefix("/")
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
    puts "Detected all #{controls.size} forbidden literal loads."
  end
end
