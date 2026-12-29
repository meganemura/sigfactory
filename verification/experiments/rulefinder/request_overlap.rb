# frozen_string_literal: true

require_relative "joint_rank"
require_relative "../../../lib/sigfactory/request_conversions"

class RequestOverlap
  LOOKUP = [:params, :[], :receiver].freeze
  FIND = [:[], :find, 0].freeze

  def classify(rhs)
    return rhs.type unless rhs.is_a?(Prism::CallNode)
    return :find if rhs.name == :find
    return :raw if lookup?(rhs)
    return :other unless lookup?(rhs.receiver) && Sigfactory::RequestConversions::GIVES.key?(rhs.name)
    return :other if rhs.safe_navigation? || rhs.block || !args(rhs).empty?
    :conversion
  end

  def lookup?(n)
    n.is_a?(Prism::CallNode) && n.name == :[] && !n.safe_navigation? &&
      n.receiver.is_a?(Prism::CallNode) && n.receiver.name == :params &&
      !n.receiver.receiver && args(n.receiver).empty? && args(n).one? &&
      !n.block && !n.receiver.block
  end

  def measure(argv)
    totals = Hash.new(0)
    joint_rank(argv) do |graph, pool, rows, writes, _|
      unless rows
        a = graph.expanded[LOOKUP.take(2)] & pool
        b = graph.nested[FIND] & pool
        totals[:source_overlap] += (a & b).size
        totals[:source_union] += (a | b).size
        next
      end
      pool.each do |id|
        reasons = rows.fetch(id)
        next unless id.first == :f && reasons.all? { diagnostic(_1) == :first_write }
        root = nil
        _, keys = writes.locate(id.last, reasons) { |rhs, _, _| root = rhs }
        next unless keys.include?(LOOKUP) || keys.include?(FIND)
        if classify(root) == :conversion
          shapes = graph.single.fetch(id).map do |value|
            next :integer if value.is_a?(Prism::IntegerNode)
            found = Sigfactory::RequestConversions.of(value.slice)
            found.one? && found.first.from.zero? && classify(value) == :conversion ? found.first.name : :unknown
          end
          totals[[:writes, shapes.sort]] += 1
        end
        totals[[keys.include?(LOOKUP), keys.include?(FIND), classify(root), graph.single.fetch(id).one?]] += 1
      end
    end
    totals
  end
end

p RequestOverlap.new.measure(ARGV) if __FILE__ == $PROGRAM_NAME
