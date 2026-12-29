# frozen_string_literal: true

require_relative "incoming_link"
require_relative "signed_inputs"

module Chain
  class JointLinks < IncomingLink
    def self.read(root, project)
      load(root, project) do |scan, _, graph, missing, ids, mapping|
        calls, = scan.incoming(graph)
        updated = connect_calls(graph, calls)
        links = scan.links.select { |_, proposal| proposal && updated.rows.key?(proposal[1]) }
        updated = apply(updated, links, %i[formal transaction filter map])
        [updated, missing, ids, mapping]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  index = Chain::SignedInputs.load(ARGV.shift)
  pairs = ARGV.each_slice(2).to_a
  data = pairs.map { |root, project| index.classify(Chain::JointLinks.read(root, project), project) }
  Chain::SignedInputs.trial(data, pairs.map(&:last))
end
