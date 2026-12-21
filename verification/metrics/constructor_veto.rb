# frozen_string_literal: true

require_relative "../../lib/sigfactory/assigned"

# First transition only. An isolated file may resolve mixins differently.
class ConstructorVeto < Sigfactory::Assigned::Code
  attr_reader :first, :detail

  def reason
    @loud ? (@first || :unattributed) : :quiet
  end

  private

  def record_transition
    return unless @loud && !@first

    @first = @previous || :parse
    return unless @previous_node.is_a?(Prism::CallNode)

    node = @previous_node
    @detail = [node.name, node.receiver&.type, node.arguments&.arguments&.map(&:type)]
  end

  def opens(node, *args)
    record_transition
    saved = [@previous, @previous_node]
    @previous_node = node
    @previous = case node
                when Prism::CallNode
                  case node.name
                  when *MIXERS then :mixin
                  when *BY_NAME then :selector
                  when *LOUD then :loader_or_reflection
                  else :other_call
                  end
                when Prism::ConstantReadNode, Prism::ConstantPathNode then :constant
                when Prism::StringNode, Prism::SymbolNode then :literal
                else :other
                end
    super
  ensure
    record_transition
    @previous, @previous_node = saved
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    files = Dir.glob("{app,lib,config/initializers}/**/*.rb", base: root).sort.to_h do |path|
      [path, File.binread(File.join(root, path))]
    end
    abort "No inputs" if files.empty?
    probes = files.to_h { |path, text| [path, ConstructorVeto.new({ path => text })] }
    quiet = files.select { |path, _| probes.fetch(path).reason == :quiet }
    blocked = probes.reject { |_, probe| probe.reason == :quiet }
    reintroduced = blocked.keys.map do |path|
      ConstructorVeto.new(quiet.merge(path => files.fetch(path))).reason
    end
    restored = blocked.keys.zip(reintroduced).filter_map { |path, reason| path if reason == :quiet }
    base = quiet.merge(files.slice(*restored))
    retries = (blocked.keys - restored).map { |path| ConstructorVeto.new(base.merge(path => files.fetch(path))).reason }
    p [File.basename(root), base.size, ConstructorVeto.new(base).reason, retries.tally]
    p [File.basename(root), files.size, ConstructorVeto.new(files).reason,
       quiet.size, ConstructorVeto.new(quiet).reason, blocked.values.map(&:reason).tally,
       reintroduced.tally, blocked.values.map(&:detail).tally]
  end
end
