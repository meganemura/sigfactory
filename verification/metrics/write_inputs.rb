# frozen_string_literal: true

require_relative "super_write"

module WriteInputs
  def self.count(sources)
    rows = []
    SuperWrite.count(sources) do |statements, at|
      statements.each_with_index do |node, i|
        next unless node.is_a?(Prism::InstanceVariableWriteNode)
        value = node.value
        if value.is_a?(Prism::CallNode)
          args = value.arguments&.arguments || []
          rows << [i < at ? :before : :after, value.receiver&.type || :implicit,
                   args.size, args.grep(Prism::CallNode).size].join("/")
        else
          rows << value.type
        end
      end
    end
    rows.tally
  end
end

ConstructorParent.run(ARGV) { WriteInputs.count(_1) } if $PROGRAM_NAME == __FILE__
