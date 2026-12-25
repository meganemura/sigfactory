# frozen_string_literal: true

# Takes the stand-ins out of a copy of an app's tests, so that a run shows what
# the types would be if no test put another method or object in a place of the
# app. For measuring only: the tests no longer do what they did.
#   ruby without_fakes.rb <a copy of an app>
require "prism"

module WithoutFakes
  DEFINERS = %i[define_singleton_method instance_variable_set].freeze
  STANDINS = %w[OpenStruct Minitest::Mock Struct].freeze

  # The nodes to write as nil, outermost first.
  def self.in(node, found = [])
    return found if node.nil?
    return found << node if standin?(node)

    if node.is_a?(Prism::CallNode) && node.name == :stub && node.block && node.arguments&.arguments&.size.to_i > 1
      # The method is replaced for the time of the block, which is the test.
      found << node.arguments.arguments.last
      return self.in(node.block, found)
    end
    node.compact_child_nodes.each { |child| self.in(child, found) }
    found
  end

  def self.standin?(node)
    case node
    when Prism::DefNode then node.receiver && !node.receiver.is_a?(Prism::SelfNode)
    when Prism::CallNode
      return true if DEFINERS.include?(node.name) && node.receiver && !node.receiver.is_a?(Prism::SelfNode)
      return true if node.name == :method && node.receiver && node.arguments
      return false unless node.name == :new

      receiver = node.receiver
      receiver = receiver.receiver if receiver.is_a?(Prism::CallNode) && receiver.name == :new
      receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode) ? STANDINS.include?(receiver.slice) : false
    end
  end

  def self.write(text)
    bytes = text.b
    self.in(Prism.parse(text).value).sort_by { |node| -node.location.start_offset }.each do |node|
      from, length = node.location.start_offset, node.location.length
      bytes[from, length] = "nil" + ("\n" * bytes[from, length].count("\n"))
    end
    bytes.force_encoding(text.encoding)
  end
end

Dir.glob(File.join(ARGV.fetch(0), "{test,spec}/**/*.rb")).sort.each do |path|
  text = File.read(path)
  changed = WithoutFakes.write(text)
  next if changed == text
  abort "#{path} no longer parses" unless Prism.parse(changed).success?

  File.write(path, changed)
  text.lines.zip(changed.lines).each_with_index { |(was, now), line| puts "#{path}:#{line + 1}: #{was.strip}" if was != now }
end
