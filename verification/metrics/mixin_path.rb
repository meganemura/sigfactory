# frozen_string_literal: true

require "prism"

# Declaration candidates only. A missing declaration is not runtime absence.
class MixinPath
  def initialize
    @decls = Hash.new { |hash, key| hash[key] = [] }
    @sites = []
  end

  def add(source)
    parsed = Prism.parse(source)
    raise unless parsed.success?

    visit(parsed.value, [""])
  end

  def visit(node, scopes)
    case node
    when Prism::ModuleNode, Prism::ClassNode
      path = node.constant_path.slice
      owner = if path.start_with?("::")
                path.delete_prefix("::")
              elsif scopes && (scopes == [""] || !path.include?("::"))
                scopes.first + path
              end
      owner = nil unless owner&.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      @decls[owner] << node.type if owner
      node.compact_child_nodes.each do |child|
        nested = child.equal?(node.body) ? (owner && scopes && ["#{owner}::", *scopes]) : scopes
        visit(child, nested)
      end
      return
    when Prism::SingletonClassNode
      scopes = nil
    when Prism::CallNode
      if %i[include prepend extend].include?(node.name)
        node.arguments&.arguments&.each do |arg|
          next unless arg.is_a?(Prism::ConstantReadNode) || arg.is_a?(Prism::ConstantPathNode)

          @sites << [scopes, arg.slice]
        end
      end
    end
    node.compact_child_nodes.each { |child| visit(child, scopes) }
  end

  def classify(scopes, path)
    return :dynamic unless path.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)

    scopes = [""] if path.start_with?("::")
    return :scope_unknown unless scopes

    head, *rest = path.delete_prefix("::").split("::")
    key = scopes.map { |s| s + head }.find { |s| @decls.key?(s) }
    return :head_missing unless key

    rest.each do |name|
      key = "#{key}::#{name}"
      return :child_missing unless @decls.key?(key)
    end
    yield key if block_given? && @decls.fetch(key) == [:module_node]
    return :multiple unless @decls.fetch(key).one?

    @decls.fetch(key).first == :module_node ? :module_candidate : :class_candidate
  end

  def counts
    @sites.map { |scope, path| classify(scope, path) }.tally
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    index = MixinPath.new
    files = Dir.glob("#{root}/{app,lib,config/initializers}/**/*.rb")
    abort "No inputs" if files.empty?
    files.each { |file| index.add(File.binread(file)) }
    p [File.basename(root), files.size, index.counts]
  end
end
