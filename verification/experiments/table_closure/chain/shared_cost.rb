# frozen_string_literal: true

require_relative "local_cost"

module Chain
  class SharedCost < LocalCost
    def self.targets(id, edges)
      methods = Set.new
      edges.each do |e|
        next unless e.requires.include?(:dispatch)
        if id.start_with?("p:")
          method = id.sub(/\([^()]+\)\z/, "").sub(/\Ap:/, "m:").sub("#self.", ".")
          raise "Invalid parameter" unless method != id && id.end_with?(")")
          methods << method
        end
        methods << e.source if e.source&.start_with?("m:")
        raise "Unknown dispatch target" unless id.start_with?("p:") || e.source&.start_with?("m:")
      end
      methods.to_a.sort
    end

    def self.gates(id, edges)
      targets(id, edges).map { gate(_1) }
    end
  end
end

module Chain
  # Control for nested calls: charge each equation-target pair once.
  class SeparateCost < SharedCost
    def self.gates(id, edges)
      targets(id, edges).map { |method| gate([id, method].to_json) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  mode = ARGV.first == "--separate" ? Chain::SeparateCost : Chain::SharedCost
  ARGV.shift if mode == Chain::SeparateCost
  mode.new(ARGV.each_slice(2).map { Chain::Supports.load(*_1) }).report
end
