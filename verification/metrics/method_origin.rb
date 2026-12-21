# frozen_string_literal: true

require "prism"

# Static compiler correspondence only. Never load the input application.
module MethodOrigin
  Site = Data.define(:owner, :label, :line, :selector, :start, :shape)

  def self.sites(root)
    entries = []
    root.statements.body.each do |scope|
      next unless scope.is_a?(Prism::ClassNode) || scope.is_a?(Prism::ModuleNode)
      next unless scope.body.is_a?(Prism::StatementsNode)

      name = scope.constant_path.slice
      next unless name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)

      kind = scope.is_a?(Prism::ClassNode) ? "class" : "module"
      label = "<#{kind}:#{name.split('::').last}>"
      shape = name.include?("::") ? :"qualified_#{kind}" : kind.to_sym
      scope.body.body.grep(Prism::DefNode).each do |node|
        next if node.receiver
        entries << Site.new(name, label, scope.location.start_line, node.name, node.location.start_line, shape)
      end
    end
    entries
  end

  def self.children(root, site)
    result = []
    root.each_child do |scope|
      next unless scope.label == site.label && scope.first_lineno == site.line && scope.to_a[9] == :class
      scope.each_child do |body|
        next unless body.label == site.selector.to_s && body.first_lineno == site.start && body.to_a[9] == :method
        result << body
      end
    end
    result
  end

  def self.screen(file)
    parsed = Prism.parse_file(file)
    raise "parse failed" unless parsed.success?
    defs = []
    parsed.value.breadth_first_search do |n|
      defs << n if n.is_a?(Prism::DefNode)
      false
    end
    root = RubyVM::InstructionSequence.compile_file(file)
    sites = sites(parsed.value)
    counts = sites.group_by { |s| [s.owner, s.selector] }
    direct = sites.map do |s|
      next :duplicate unless counts.fetch([s.owner, s.selector]).one?
      children(root, s).one? ? s.shape : :unmatched
    end
    direct + [:explicit_receiver] * defs.count(&:receiver) +
      [:other_context] * (defs.size - sites.size - defs.count(&:receiver))
  end
end

if $PROGRAM_NAME == __FILE__
  abort "pass target roots" if ARGV.empty?
  ARGV.each do |root|
    files = Dir[File.join(root, "{app,lib,config/initializers}/**/*.rb")]
    abort "missing files" if files.empty?
    rows = files.flat_map { |f| MethodOrigin.screen(f) }
    p [File.basename(root), files.size, rows.size, rows.tally]
  end
end
