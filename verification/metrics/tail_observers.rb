# frozen_string_literal: true

# Pass a trusted implementation path. Evaluate only synthetic fixtures.
require "prism"
require File.expand_path(ARGV.shift)

module TailObservers
  REFLECTION = %i[send public_send __send__ try try! method public_method singleton_method
                  instance_method public_instance_method instance_eval class_eval module_eval
                  local_variables binding eval].freeze

  def self.flags(node)
    stack = [node]
    flags = []
    until stack.empty?
      current = stack.pop
      stack.concat(current.compact_child_nodes)
      case current
      when Prism::CallNode
        flags << :reflect if REFLECTION.include?(current.name)
        flags << :closure if %i[proc lambda].include?(current.name) ||
          (current.name == :new && current.receiver&.slice == "Proc")
      when Prism::SymbolNode
        flags << :symbol if %w[binding eval local_variables].include?(current.value)
      when Prism::LambdaNode
        flags << :closure
      end
    end
    flags.empty? ? :unflagged : flags.uniq.sort.join("+").to_sym
  end

  def self.evaluate(text)
    obj = Object.new
    obj.singleton_class.class_eval(text)
    obj.get
  end

  def self.pair(expression)
    text = "def get\n  #{expression}\nend"
    rewrite = Sigfactory::GenericTails.rewrite(text)
    raise unless rewrite.defs == [1]
    [text, rewrite.text].map { |src| evaluate(src) }
  end
end

raise unless TailObservers.pair('[1].map { send("local_" + "variables") }') == [[[]], [[:v]]]
original, changed = TailObservers.pair("proc { 1 }")
raise unless original.call == changed.call && !original.binding.local_variable_defined?(:v)
raise unless changed.binding.local_variable_get(:v).equal?(changed)
raise unless TailObservers.pair("[1].map { |x| x + 1 }") == [[2], [2]]

ARGV.each do |root|
  files = Dir[File.join(root, "{app,lib}/**/*.rb")]
  raise "missing target" if files.empty?
  rows = files.flat_map do |file|
    source = File.read(file)
    lines = Sigfactory::GenericTails.rewrite(source).defs
    next [] if lines.empty?
    matches = []
    Prism.parse(source).value.breadth_first_search do |node|
      matches << node if node.is_a?(Prism::DefNode) && lines.include?(node.location.start_line)
      false
    end
    raise "ambiguous" unless matches.map { |n| n.location.start_line }.sort == lines && lines.uniq == lines
    matches.map { |node| TailObservers.flags(node) }
  end
  p [File.basename(root), files.size, rows.size, rows.tally]
end
