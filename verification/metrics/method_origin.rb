# frozen_string_literal: true

require "prism"

# Static compiler correspondence only. Never load the input application.
module MethodOrigin
  Site = Data.define(:owner, :label, :line, :selector, :start, :shape, :side, :singleton_line)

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
        next if node.receiver && !node.receiver.is_a?(Prism::SelfNode)
        side = node.receiver ? :singleton : :instance
        entries << Site.new(name, label, scope.location.start_line, node.name, node.location.start_line, shape, side, nil)
      end
      scope.body.body.grep(Prism::SingletonClassNode).each do |group|
        next unless group.expression.is_a?(Prism::SelfNode) && group.body.is_a?(Prism::StatementsNode)
        group.body.body.grep(Prism::DefNode).each do |node|
          next if node.receiver
          entries << Site.new(name, label, scope.location.start_line, node.name, node.location.start_line,
                              :singleton_body, :singleton, group.location.start_line)
        end
      end
    end
    entries
  end

  def self.children(root, site)
    result = []
    root.each_child do |scope|
      next unless scope.label == site.label && scope.first_lineno == site.line && scope.to_a[9] == :class
      parents = [scope]
      if site.singleton_line
        parents = []
        scope.each_child do |child|
          next unless child.label == "singleton class" && child.first_lineno == site.singleton_line && child.to_a[9] == :class
          parents << child
        end
      end
      parents.each do |parent|
        parent.each_child do |body|
          next unless body.label == site.selector.to_s && body.first_lineno == site.start && body.to_a[9] == :method
          result << body
        end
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
    counts = sites.group_by { |s| [s.owner, s.selector, s.side] }
    direct = sites.map do |s|
      next :duplicate unless counts.fetch([s.owner, s.selector, s.side]).one?
      next :unmatched unless children(root, s).one?
      s.side == :singleton && !s.singleton_line ? :direct_self : s.shape
    end
    remaining = defs.count(&:receiver) - sites.count { |site| site.side == :singleton && !site.singleton_line }
    direct + [:explicit_receiver] * remaining + [:other_context] * (defs.size - sites.size - remaining)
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
