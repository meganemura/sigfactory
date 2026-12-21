# frozen_string_literal: true

require "prism"

module SuperForms
  module_function

  # Syntactic context only. Count within the nearest method boundary.
  def counts(source)
    parsed = Prism.parse(source)
    raise ArgumentError, "invalid source" unless parsed.success?
    totals = Hash.new(0)
    stack = [[parsed.value, nil]]
    until stack.empty?
      node, context = stack.pop
      if node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)
        totals[context || :other] += 1
      end
      node.compact_child_nodes.each do |child|
        tag = case node
              when Prism::DefNode then nil
              when Prism::OrNode then node.left.equal?(child) ? :or_left : :or_right
              when Prism::AndNode then node.left.equal?(child) ? :and_left : :and_right
              when Prism::IfNode, Prism::UnlessNode
                node.predicate.equal?(child) ? :predicate : :arm
              else context
              end
        stack << [child, tag]
      end
    end
    totals
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    files = Dir[File.join(root, "{app,lib,config/initializers}/**/*.rb")]
    abort "no Ruby input" if files.empty?
    totals = Hash.new(0)
    files.each do |file|
      SuperForms.counts(File.read(file)).each { |key, value| totals[key] += value }
    end
    puts "#{File.basename(root)} #{files.size} files #{totals.inspect}"
  end
end
