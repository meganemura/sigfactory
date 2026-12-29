# frozen_string_literal: true

require_relative "incoming_limits"
require_relative "../input"

module Chain
  class AbsentLimits
    # These are leads only. Neither a literal name nor a conventional
    # framework entry point establishes an argument type.
    def self.group(node, ids)
      parts = ResponseRoute.nodes(node)
      names = parts.grep(Prism::CallNode).map { _1.name.to_s }.to_set
      refs = parts.grep(Prism::SymbolNode).map(&:unescaped).to_set
      ids.to_h do |id|
        name = id.split("#", 2).last.delete_prefix("self.").split("(", 2).first
        group = if name == "initialize"
                  :constructor
                elsif names.include?(name)
                  :outside_body
                elsif refs.include?(name)
                  :symbol
                elsif name == "perform"
                  :job_name
                elsif name.end_with?("=")
                  :assignment_name
                else
                  :no_reference
                end
        [id, group]
      end
    end

    def self.split(data, roots)
      data.zip(roots).map do |row, root|
        ids = row.last.select { |_,v| v == :absent }.keys
        [*row.take(5), group(Prism.parse(Input.read(root)).value, ids)]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data = Chain::PaidLimits.prepare(pairs.map { Chain::PathPrice.gather(*_1) })
  incoming = Chain::IncomingLimits.split(data, pairs.map { Chain::IncomingLimits.reasons(*_1) })
  split = Chain::AbsentLimits.split(incoming, pairs.map(&:first))
  p split.flat_map { _1.last.values }.tally
  Chain::PaidLimits.report(split, Chain::PaidLimits.trials(split), pairs.map(&:last))
end
