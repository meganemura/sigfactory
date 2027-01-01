# frozen_string_literal: true
# rbs_inline: enabled

require_relative "parameters"
require_relative "results"
require_relative "trees"

module Sigfactory
  # An instance variable can have a different value in another method.
  # In `@item = build; display @item` the argument still holds what
  # build gave. There is no receiver or earlier argument to run between
  # the write and the read. Use only the writes the round still trusts.
  module NextArguments
    # By path, line and called name, the preceding write and enclosing def.
    #: (Hash[String, String]) -> Hash[[String, Integer, String], [Integer, String, String]]
    def self.of(texts)
      found = {} #: Hash[[String, Integer, String], [Integer, String, String]]
      texts.each do |path, text|
        next unless text.include?("@")

        nodes = Trees.nodes(Trees.of(text).value)
        calls = Hash.new(0) #: Hash[[Integer, Symbol], Integer]
        nodes.each { |node| calls[[node.location.start_line, node.name]] += 1 if node.is_a?(Prism::CallNode) }
        nodes.each do |node|
          next unless node.is_a?(Prism::DefNode) && !node.receiver
          body = node.body
          next unless body.is_a?(Prism::StatementsNode)

          body.body.each_cons(2) do |pair|
            write, call = pair
            next unless write.is_a?(Prism::InstanceVariableWriteNode) && write.value.is_a?(Prism::CallNode)
            next unless call.is_a?(Prism::CallNode) && !call.receiver && !call.block
            args = call.arguments&.arguments
            next unless args && args.size == 1
            read = args.first
            next unless read.is_a?(Prism::InstanceVariableReadNode) && write.name == read.name

            line = call.location.start_line
            next unless write.location.start_line == write.location.end_line && write.location.end_line < line
            next unless call.location.end_line == line && calls[[line, call.name]] == 1

            found[[path, line, call.name.to_s]] = [write.location.start_line, write.name.to_s, node.name.to_s]
          end
        end
      end
      found
    end

    #: (Array[Parameters::Call], Hash[[String, Integer, String], [Integer, String, String]], Array[Results::Assignment], Set[[String, Integer]]) -> Array[Parameters::Call]
    def self.apply(calls, places, assignments, held)
      return calls if places.empty?

      writes = assignments.group_by { [_1.path, _1.line, _1.name] }
      calls.map do |call|
        place = places[[call.path, call.line, call.name]] or next call
        next call unless call.arguments == [["ivar", "untyped"]] && call.receiver.nil? && call.kind == "typed"
        line, name, method = place
        next call if held.include?([call.path, line]) || held.include?([call.path, call.line])

        rows = writes[[call.path, line, name]]
        next call unless rows && rows.size == 1
        row = rows.fetch(0)
        next call if row.singleton || row.built || row.within != method
        next call unless row.type.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/) || row.type.match?(/\A\((::[A-Z]\w*(?:::[A-Z]\w*)*) & \1::_Unsaved\)\z/)

        call.with(arguments: [["ivar", row.type]])
      end
    end
  end
end
