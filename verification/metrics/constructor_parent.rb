# frozen_string_literal: true

require_relative "super_order"

module ConstructorParent
  def self.walk(list)
    nodes = list.dup
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes
  end

  def self.count(sources, dispatch: nil)
    roots = sources.map do |text|
      parsed = Prism.parse(text)
      raise "parse failed" unless parsed.success?
      parsed.value
    end
    nodes = walk(roots)
    classes = nodes.grep(Prism::ClassNode).group_by(&:name)
    enclosing = {}
    classes.values.flatten.each do |klass|
      next unless klass.body.is_a?(Prism::StatementsNode)
      klass.body.body.grep(Prism::DefNode).each { enclosing[_1] = klass }
    end
    nodes.grep(Prism::DefNode).filter_map do |method|
      next unless SuperOrder.reason(method).to_s.include?("_init_ivar_")
      base = enclosing[method]&.superclass
      next :other_base unless base.is_a?(Prism::ConstantReadNode) || base.is_a?(Prism::ConstantPathNode)
      matches = classes.fetch(base.name, [])
      next :no_header if matches.empty?
      next :ambiguous unless matches.one?
      parent = matches.first
      defs = enclosing.filter_map { |m,c| m if c.equal?(parent) && !m.receiver && m.name == :initialize }
      next :no_unique_body unless defs.one?
      tracked = method.body.body.grep(Prism::InstanceVariableWriteNode).map(&:name)
      next dispatch.reason(enclosing[method], parent, defs.first, tracked) if dispatch
      body = walk([defs.first])
      hints = []
      hints << :field if body.any? { |n| n.type.to_s.start_with?("instance_variable_") && n.respond_to?(:name) && tracked.include?(n.name) }
      hints << :freeze if body.grep(Prism::CallNode).any? { _1.name == :freeze }
      hints << :call if body.any? { %i[call_node super_node forwarding_super_node yield_node].include?(_1.type) }
      hints.empty? ? :no_hint : hints.join("+").to_sym
    end.tally
  end
end

def ConstructorParent.run(roots, dispatch: nil)
  roots.each do |root|
    git = lambda do |*args|
      out, status = Open3.capture2("git", "-C", root, *args)
      raise unless status.success?
      out
    end
    revision = git.call("rev-parse", "HEAD").strip
    paths = git.call("ls-files", "-z", "--", "app", "lib").split("\0").grep(/\.rb\z/)
    raise "missing target" if paths.empty?
    git.call("diff", "--quiet", "HEAD", "--", "app", "lib")
    sources = paths.map { File.read(File.join(root, _1)) }
    reasons = block_given? ? yield(sources) : ConstructorParent.count(sources, dispatch: dispatch)
    puts JSON.generate(revision:, files: paths.size, reasons:)
  end
end
ConstructorParent.run(ARGV) if $PROGRAM_NAME == __FILE__
